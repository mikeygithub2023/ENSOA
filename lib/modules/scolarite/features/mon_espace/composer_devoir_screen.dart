// Composer un devoir.
//
// L'écran où un élève passe son QCM. Ce qu'il doit tenir, et pourquoi :
//
//  - **Le chronomètre ne lui appartient pas.** Le temps restant vient du
//    serveur à l'ouverture ; ici il ne fait que s'égrener. Reculer l'horloge
//    du téléphone ne rend pas une minute, et quitter l'écran ne l'arrête pas.
//    À zéro, la copie part d'elle-même : mieux vaut remettre ce qui est coché
//    que de tout perdre.
//
//  - **On ne compose qu'une fois.** Le serveur le garantit ; l'écran le dit
//    avant la remise, pas après.
//
//  - **Aucune note ne s'affiche, jamais.** Décision de l'école : l'élève voit
//    qu'il a remis, pas ce qu'il vaut. La couche de données ne fait même pas
//    remonter le chiffre jusqu'ici.
//
//  - **L'ordre est le sien.** Questions et propositions lui arrivent dans un
//    ordre tiré de son propre identifiant : son voisin n'a pas le même. On ne
//    retrie donc rien.

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:sig_ensoa/core/ecran_composition.dart';
import 'package:sig_ensoa/core/erreurs.dart';
import 'package:sig_ensoa/core/theme.dart' hide AlertLevel, AlertLevelColor;
import '../../models/cours.dart';
import 'adresses.dart';
import 'data/espace_eleve_repository.dart';
import 'regles.dart';
import 'providers/espace_eleve_providers.dart';

class ComposerDevoirScreen extends ConsumerStatefulWidget {
  const ComposerDevoirScreen({super.key, required this.devoir});

  final Cours devoir;

  @override
  ConsumerState<ComposerDevoirScreen> createState() =>
      _ComposerDevoirScreenState();
}

class _ComposerDevoirScreenState extends ConsumerState<ComposerDevoirScreen>
    with WidgetsBindingObserver {
  List<QuestionSujet>? _questions;
  final Set<String> _cochees = {};

  Timer? _horloge;
  int? _restant;

  /// Les cases cochées partent au serveur un instant après le dernier
  /// geste : une rafale de cases fait un seul envoi.
  Timer? _sauvegarde;

  /// Pendant un appel, on guette sa fin : l'élève qui raccroche puis va
  /// ailleurs au lieu de revenir est sorti.
  Timer? _guetAppel;
  bool _enAppel = false;
  bool _sortieEnCours = false;

  bool _chargement = true;
  bool _remise = false;
  bool _remis = false;

  /// Pourquoi la copie est close quand ce n'est pas l'élève qui l'a remise.
  String? _fermeture;

  /// Ce qui empêche de composer : pas encore ouvert, délai passé…
  ({String titre, String texte})? _impasse;
  String? _erreur;

  late final EcranComposition _ecran;

  bool get _compose =>
      _questions != null && !_remis && !_remise && _impasse == null;

  @override
  void initState() {
    super.initState();
    _ecran = ref.read(ecranCompositionProvider);
    if (kIsWeb) {
      // La règle d'une copie qui se ferme à la sortie ne tient que dans
      // l'APK : le navigateur ne distingue pas un appel d'un changement
      // d'onglet, et laisse capturer l'écran.
      _chargement = false;
      _impasse = (
        titre: 'Devoir à composer dans l\'application',
        texte:
            'Les devoirs se composent dans l\'application Espace Élève '
            'installée sur votre téléphone, qui protège votre copie. '
            'Ouvrez-la pour composer.',
      );
      return;
    }
    WidgetsBinding.instance.addObserver(this);
    _ouvrir();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _horloge?.cancel();
    _sauvegarde?.cancel();
    _guetAppel?.cancel();
    _ecran.ecranAllume(false);
    super.dispose();
  }

  Future<void> _ouvrir() async {
    final depot = ref.read(espaceEleveRepositoryProvider);
    try {
      final ouverture = await depot.ouvrir(widget.devoir.id);
      if (ouverture.etat != EtatOuverture.ouvert) {
        if (!mounted) return;
        ref.invalidate(mesCompositionsProvider);
        setState(() {
          _chargement = false;
          _impasse = impasseDeLOuverture(ouverture);
        });
        return;
      }
      final questions = await depot.sujet(widget.devoir.id);
      if (!mounted) return;
      setState(() {
        _questions = questions;
        _restant = ouverture.secondesRestantes;
        _chargement = false;
      });
      unawaited(_ecran.ecranAllume(true));
      if (ouverture.chronometre) _demarrerHorloge();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _chargement = false;
        _erreur = messageErreur(e);
      });
    }
  }

  void _demarrerHorloge() {
    _horloge?.cancel();
    _horloge = Timer.periodic(const Duration(seconds: 1), (_) {
      final restant = _restant;
      if (restant == null) return;
      if (restant <= 1) {
        _horloge?.cancel();
        setState(() => _restant = 0);
        _remettre(automatique: true);
        return;
      }
      setState(() => _restant = restant - 1);
    });
  }

  // --- La sortie de l'application -------------------------------------------

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!_compose) return;
    switch (state) {
      case AppLifecycleState.hidden:
      case AppLifecycleState.paused:
        if (!_sortieEnCours && !_enAppel) _surSortie();
      case AppLifecycleState.resumed:
        // Retour après un appel : on reprend où l'on était, le temps a
        // couru pendant l'appel.
        _guetAppel?.cancel();
        _enAppel = false;
      case AppLifecycleState.inactive:
      case AppLifecycleState.detached:
        // `inactive` : volet des notifications, boîte système. Rien n'est
        // quitté.
        break;
    }
  }

  bool get _auPremierPlan =>
      WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;

  Future<void> _surSortie() async {
    _sortieEnCours = true;
    // Le temps que la sonnerie s'installe : l'appel entrant met
    // l'application en arrière-plan à l'instant où il sonne.
    await Future<void>.delayed(delaiAvantJugementDeSortie);
    if (!mounted || !_compose) return;
    if (_auPremierPlan) {
      _sortieEnCours = false;
      return;
    }
    if (await _ecran.enAppel()) {
      _enAppel = true;
      _sortieEnCours = false;
      unawaited(
        ref
            .read(espaceEleveRepositoryProvider)
            .signalerAppel(widget.devoir.id)
            .catchError((_) {}),
      );
      var sansAppel = 0;
      _guetAppel?.cancel();
      _guetAppel = Timer.periodic(const Duration(seconds: 2), (t) async {
        if (!mounted || _auPremierPlan || !_compose) {
          t.cancel();
          return;
        }
        if (await _ecran.enAppel()) {
          sansAppel = 0;
          return;
        }
        // L'appel est fini et l'élève n'est pas revenu : il est sorti.
        if (++sansAppel >= toursSansAppelAvantSortie) {
          t.cancel();
          _enAppel = false;
          _quitter();
        }
      });
      return;
    }
    _quitter();
  }

  /// La copie part avec ce qu'elle porte. Si le réseau manque, le serveur la
  /// fermera à la prochaine ouverture : elle ne se rouvre pas.
  Future<void> _quitter() async {
    _horloge?.cancel();
    _sauvegarde?.cancel();
    setState(() {
      _remise = true;
      _fermeture =
          'Vous avez quitté l\'application pendant la composition : votre '
          'copie a été remise d\'office, avec les réponses que vous aviez '
          'cochées. Un devoir ne se reprend pas.';
    });
    try {
      await ref
          .read(espaceEleveRepositoryProvider)
          .quitter(widget.devoir.id, _cochees);
    } catch (_) {
      // Pas de réseau : le serveur fermera la copie quand elle sera
      // rouverte. L'élève n'y peut rien et n'a rien à faire.
    }
    unawaited(_ecran.ecranAllume(false));
    ref.invalidate(mesCompositionsProvider);
    if (!mounted) return;
    setState(() {
      _remis = true;
      _remise = false;
    });
  }

  // --- L'enregistrement au fil de l'eau -------------------------------------

  void _basculer(String id) {
    setState(() {
      _cochees.contains(id) ? _cochees.remove(id) : _cochees.add(id);
    });
    _sauvegarde?.cancel();
    _sauvegarde = Timer(const Duration(milliseconds: 400), _enregistrer);
  }

  Future<void> _enregistrer() async {
    if (!_compose) return;
    try {
      final ouverte = await ref
          .read(espaceEleveRepositoryProvider)
          .enregistrer(widget.devoir.id, _cochees);
      if (ouverte || !mounted || !_compose) return;
      // Le serveur a clos la copie : la limite est passée.
      _horloge?.cancel();
      unawaited(_ecran.ecranAllume(false));
      ref.invalidate(mesCompositionsProvider);
      setState(() {
        _remis = true;
        _fermeture =
            'Le temps est écoulé : votre copie a été remise avec les '
            'réponses déjà enregistrées.';
      });
    } catch (_) {
      // Un envoi perdu se rattrape au suivant, et à la remise.
    }
  }

  int get _repondues {
    final questions = _questions;
    if (questions == null) return 0;
    return questions
        .where((q) => q.propositions.any((p) => _cochees.contains(p.id)))
        .length;
  }

  Future<void> _confirmerPuisRemettre() async {
    final questions = _questions ?? const <QuestionSujet>[];
    final restantes = questions.length - _repondues;

    final confirme = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true,
        title: const Text('Remettre la copie'),
        content: Text(
          restantes == 0
              ? 'Vous avez répondu aux ${questions.length} questions. '
                    'Une fois remise, la copie ne se reprend pas.'
              : '$restantes question(s) sur ${questions.length} sont encore '
                    'sans réponse. Une fois remise, la copie ne se reprend '
                    'pas.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Continuer à composer'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Remettre'),
          ),
        ],
      ),
    );
    if (confirme == true) await _remettre();
  }

  /// Quitter l'écran, c'est remettre : on le dit avant.
  Future<void> _confirmerPuisQuitter() async {
    final confirme = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true,
        title: const Text('Quitter le devoir'),
        content: const Text(
          'Quitter le devoir remet votre copie, avec les réponses cochées. '
          'Un devoir ne se reprend pas.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Continuer à composer'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Remettre et quitter'),
          ),
        ],
      ),
    );
    if (confirme == true) await _remettre();
  }

  Future<void> _remettre({bool automatique = false}) async {
    if (_remise || _remis) return;
    _sauvegarde?.cancel();
    setState(() {
      _remise = true;
      _erreur = null;
    });
    try {
      await ref
          .read(espaceEleveRepositoryProvider)
          .remettre(widget.devoir.id, _cochees);
      _horloge?.cancel();
      unawaited(_ecran.ecranAllume(false));
      ref.invalidate(mesCompositionsProvider);
      if (!mounted) return;
      setState(() {
        _remis = true;
        _remise = false;
        if (automatique) {
          _fermeture =
              'Le temps est écoulé : votre copie est partie d\'elle-même, '
              'avec les réponses cochées.';
        }
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _remise = false;
        _erreur = automatique
            ? 'Le temps est écoulé et la copie n\'a pas pu partir : '
                  '${messageErreur(e)}. Prévenez votre instructeur.'
            : messageErreur(e);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      // Le retour du téléphone ne fait pas sortir en silence : il demande.
      canPop: !_compose,
      onPopInvokedWithResult: (aQuitte, _) {
        if (!aQuitte && _compose) _confirmerPuisQuitter();
      },
      child: Scaffold(
        backgroundColor: AppColors.canvas,
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
            child: _contenu(context),
          ),
        ),
      ),
    );
  }

  Widget _contenu(BuildContext context) {
    if (_remis) {
      return _CopieRemise(titre: widget.devoir.titre, fermeture: _fermeture);
    }
    if (_chargement) {
      return const Center(child: CircularProgressIndicator());
    }
    final impasse = _impasse;
    if (impasse != null) {
      return _Impasse(titre: impasse.titre, texte: impasse.texte);
    }

    final questions = _questions;
    if (questions == null || questions.isEmpty) {
      return _Impasse(
        titre: _erreur == null ? 'Devoir vide' : 'Devoir indisponible',
        texte:
            _erreur ??
            'Ce devoir ne porte aucune question. Prévenez votre instructeur.',
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _Entete(
          titre: widget.devoir.titre,
          repondues: _repondues,
          total: questions.length,
          restant: _restant,
          surQuitter: _remise ? null : _confirmerPuisQuitter,
        ),
        const SizedBox(height: 12),
        Expanded(
          child: ListView.separated(
            padding: const EdgeInsets.only(bottom: 12),
            itemCount: questions.length,
            separatorBuilder: (_, _) => const SizedBox(height: 12),
            itemBuilder: (context, i) => _CarteQuestion(
              numero: i + 1,
              question: questions[i],
              cochees: _cochees,
              verrouille: _remise,
              surBascule: _basculer,
            ),
          ),
        ),
        if (_erreur != null) ...[
          const SizedBox(height: 8),
          Text(_erreur!, style: const TextStyle(color: AppColors.danger)),
        ],
        const SizedBox(height: 12),
        Text(
          'Restez dans l\'application jusqu\'à la remise : la quitter remet '
          'votre copie. Un appel reçu ne la ferme pas.',
          style: TextStyle(
            fontSize: 12,
            height: 1.4,
            color: AppColors.inkMuted,
          ),
        ),
        const SizedBox(height: 10),
        SizedBox(
          width: double.infinity,
          child: FilledButton.icon(
            onPressed: _remise ? null : _confirmerPuisRemettre,
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(48),
            ),
            icon: _remise
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Icon(Icons.send_rounded, size: 18),
            label: Text(_remise ? 'Envoi…' : 'Remettre la copie'),
          ),
        ),
      ],
    );
  }
}

/// Le bandeau : où l'on en est, et combien de temps il reste.
class _Entete extends StatelessWidget {
  const _Entete({
    required this.titre,
    required this.repondues,
    required this.total,
    required this.restant,
    required this.surQuitter,
  });

  final String titre;
  final int repondues;
  final int total;
  final int? restant;
  final VoidCallback? surQuitter;

  /// Sous une minute, le compte à rebours devient rouge : c'est le moment où
  /// l'élève doit décider de remettre. Les seuils sont dans `regles.dart`.
  Color get _couleur => switch (urgenceDuTemps(restant ?? 0)) {
    UrgenceTemps.imminent => AppColors.danger,
    UrgenceTemps.bientot => AppColors.warning,
    UrgenceTemps.large => AppColors.navy,
  };

  String get _horloge => compteARebours(restant ?? 0);

  @override
  Widget build(BuildContext context) {
    // DEUX RANGÉES, et non une seule. Sur un téléphone, le titre coincé
    // entre la flèche de retour et la pastille du chronomètre ne disposait
    // que d'un tiers de la largeur : un intitulé de devoir s'y débitait en
    // quatre lignes, et l'avancement en trois. Le titre et le chronomètre
    // gardent la première rangée ; l'avancement prend la seconde, sur toute
    // la largeur.
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            IconButton(
              tooltip: 'Revenir à mon espace',
              onPressed: surQuitter,
              icon: const Icon(Icons.arrow_back_rounded),
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints.tightFor(width: 44, height: 44),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                titre,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 17,
                  // 1.3 et non la valeur par défaut : voir la note sur Plus
                  // Jakarta Sans dans `vues_ressources.dart`.
                  height: 1.3,
                  leadingDistribution: TextLeadingDistribution.even,
                  fontWeight: FontWeight.w800,
                  color: AppColors.ink,
                ),
              ),
            ),
            const SizedBox(width: 10),
            _pastille(),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          '$repondues question(s) sur $total avec une réponse',
          style: TextStyle(
            fontSize: 12.5,
            height: 1.35,
            color: AppColors.inkMuted,
          ),
        ),
      ],
    );
  }

  Widget _pastille() {
    if (restant == null) return const SizedBox.shrink();
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color: _couleur.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(AppRadii.pill),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.timer_outlined, size: 16, color: _couleur),
          const SizedBox(width: 6),
          Text(
            _horloge,
            style: TextStyle(
              fontWeight: FontWeight.w800,
              color: _couleur,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}

class _CarteQuestion extends StatelessWidget {
  const _CarteQuestion({
    required this.numero,
    required this.question,
    required this.cochees,
    required this.verrouille,
    required this.surBascule,
  });

  final int numero;
  final QuestionSujet question;
  final Set<String> cochees;
  final bool verrouille;
  final void Function(String propositionId) surBascule;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Question $numero',
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w800,
                color: AppColors.blueDeep,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              question.enonce,
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: AppColors.ink,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Cochez toutes les bonnes réponses.',
              style: TextStyle(fontSize: 12, color: AppColors.inkMuted),
            ),
            const SizedBox(height: 10),
            for (final proposition in question.propositions)
              CheckboxListTile(
                value: cochees.contains(proposition.id),
                onChanged: verrouille
                    ? null
                    : (_) => surBascule(proposition.id),
                controlAffinity: ListTileControlAffinity.leading,
                contentPadding: EdgeInsets.zero,
                dense: true,
                title: Text(proposition.texte),
              ),
          ],
        ),
      ),
    );
  }
}

/// Après la remise. Pas de note : l'élève voit qu'il a remis, et c'est tout.
class _CopieRemise extends StatelessWidget {
  const _CopieRemise({required this.titre, this.fermeture});

  final String titre;

  /// Pourquoi la copie est partie sans que l'élève la remette ; nul quand il
  /// l'a remise lui-même.
  final String? fermeture;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.check_circle_outline,
              size: 56,
              color: AppColors.success,
            ),
            const SizedBox(height: 16),
            const Text(
              'Copie remise',
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w800,
                color: AppColors.ink,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              fermeture ??
                  '« $titre » est remis. Votre instructeur en fait la '
                      'correction.',
              textAlign: TextAlign.center,
              style: TextStyle(color: AppColors.inkMuted),
            ),
            const SizedBox(height: 24),
            FilledButton(
              onPressed: () => context.go(AdressesEspaceEleve.espace),
              child: const Text('Revenir à mon espace'),
            ),
          ],
        ),
      ),
    );
  }
}

class _Impasse extends StatelessWidget {
  const _Impasse({required this.titre, required this.texte});

  final String titre;
  final String texte;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.block_outlined,
              size: 48,
              color: AppColors.inkMuted,
            ),
            const SizedBox(height: 16),
            Text(
              titre,
              style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: AppColors.ink,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              texte,
              textAlign: TextAlign.center,
              style: TextStyle(color: AppColors.inkMuted),
            ),
            const SizedBox(height: 24),
            FilledButton(
              onPressed: () => context.go(AdressesEspaceEleve.espace),
              child: const Text('Revenir à mon espace'),
            ),
          ],
        ),
      ),
    );
  }
}
