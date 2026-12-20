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
  /// Le délai au bout duquel une sortie ferme la copie.
  ///
  /// ⚠ LA MÊME VALEUR EST ÉCRITE DANS LA BASE (`qcm_commencer`, migration
  /// du 12/12/2026). Les deux chemins doivent dire la même chose : celui-ci
  /// ferme tout de suite quand le téléphone est encore en vie, l'autre
  /// constate la sortie à l'ouverture suivante quand il ne l'est plus. Si
  /// vous changez l'une, changez l'autre.
  ///
  /// Dix secondes absorbent une notification ou une fausse manœuvre sans
  /// rien céder : on ne consulte pas un cours en dix secondes.
  static const _grace = Duration(seconds: 10);

  /// Le silence au bout duquel les cases cochées montent au serveur.
  ///
  /// Ni à chaque clic — ce serait un appel réseau par case —, ni jamais :
  /// sans sauvegarde, une fermeture sur sortie n'aurait rien à fermer.
  static const _delaiSauvegarde = Duration(seconds: 3);

  List<QuestionSujet>? _questions;
  final Set<String> _cochees = {};

  Timer? _horloge;
  int? _restant;

  Timer? _minuteurGrace;
  Timer? _minuteurSauvegarde;
  bool _fermeeSurSortie = false;

  bool _chargement = true;
  bool _remise = false;
  bool _remis = false;
  String? _erreur;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // L'écran reste allumé : sans cela, la mise en veille du téléphone
    // produirait exactement le signal d'une sortie, et la copie de l'élève
    // qui réfléchit partirait toute seule.
    EcranComposition.garderAllume(true);
    _ouvrir();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    EcranComposition.garderAllume(false);
    _horloge?.cancel();
    _minuteurGrace?.cancel();
    _minuteurSauvegarde?.cancel();
    super.dispose();
  }

  /// Vrai tant que l'élève compose vraiment : sujet servi, copie ouverte.
  /// En dehors, sortir de l'application ne doit rien déclencher.
  bool get _compose => _questions != null && !_remis && !_remise;

  // --------------------------------------------------------------------
  // La sortie de l'application
  // --------------------------------------------------------------------

  @override
  void didChangeAppLifecycleState(AppLifecycleState etat) {
    if (!_compose) return;
    // ⚠ `paused` ET RIEN D'AUTRE. `inactive` et `hidden` se déclenchent
    // pour un volet de notifications entrouvert, une boîte système, un
    // changement d'orientation — des gestes qui ne font pas sortir de
    // l'épreuve. Les traiter comme des sorties fermerait des copies pour
    // rien.
    if (etat == AppLifecycleState.paused) {
      _surSortie();
    } else if (etat == AppLifecycleState.resumed) {
      _surRetour();
    }
  }

  void _surSortie() {
    _minuteurSauvegarde?.cancel();
    // L'ordre compte : on fait d'abord savoir au serveur que l'élève est
    // sorti, AVEC ses réponses. Si le téléphone meurt dans la seconde, la
    // copie est complète et l'ouverture suivante constatera la sortie.
    _enregistrer(sortie: true);
    _minuteurGrace?.cancel();
    _minuteurGrace = Timer(_grace, _fermerSurSortie);
  }

  void _surRetour() {
    // Revenu dans le délai : rien ne se ferme, et la sauvegarde suivante
    // efface l'horodatage côté serveur. L'effacement est porté par la
    // sauvegarde ordinaire, ce qui le rend auto-réparant : si cet envoi-ci
    // se perd faute de réseau, le suivant le rattrape.
    if (_minuteurGrace?.isActive ?? false) {
      _minuteurGrace?.cancel();
      _enregistrer();
      return;
    }
    // Le minuteur a déjà tiré, ou n'a pas pu : on ferme.
    _minuteurGrace?.cancel();
    _fermerSurSortie();
  }

  Future<void> _fermerSurSortie() async {
    if (_remis || _remise) return;
    try {
      await ref
          .read(espaceEleveRepositoryProvider)
          .fermerSurSortie(widget.devoir.id);
    } catch (_) {
      // Sans réseau, le serveur fermera la copie à l'ouverture suivante :
      // il a l'horodatage de la sortie. Insister ici n'apporterait rien, et
      // laisser l'élève croire qu'il compose encore serait pire.
    }
    _horloge?.cancel();
    ref.invalidate(mesCompositionsProvider);
    if (!mounted) return;
    setState(() {
      _remis = true;
      _fermeeSurSortie = true;
    });
  }

  // --------------------------------------------------------------------
  // La sauvegarde au fil de l'eau
  // --------------------------------------------------------------------

  void _planifierSauvegarde() {
    _minuteurSauvegarde?.cancel();
    _minuteurSauvegarde = Timer(_delaiSauvegarde, _enregistrer);
  }

  /// Monte les cases cochées au serveur. **Ne clôt rien.**
  ///
  /// Silencieuse en cas d'échec : une sauvegarde manquée ne doit pas
  /// interrompre une composition, et la suivante reprend tout — on envoie
  /// l'état entier, pas une différence.
  Future<void> _enregistrer({bool sortie = false}) async {
    try {
      await ref
          .read(espaceEleveRepositoryProvider)
          .enregistrer(widget.devoir.id, _cochees, sortie: sortie);
    } catch (_) {
      // Sans bruit : voir ci-dessus.
    }
  }

  Future<void> _ouvrir() async {
    final depot = ref.read(espaceEleveRepositoryProvider);
    try {
      // L'ordre compte : on arme le chronomètre AVANT de servir le sujet. Un
      // élève qui lirait les questions pendant que la minuterie n'a pas
      // démarré gagnerait le temps du chargement.
      final ouverture = await depot.commencer(widget.devoir.id);
      final questions = await depot.sujet(widget.devoir.id);
      if (!mounted) return;
      setState(() {
        _questions = questions;
        _restant = ouverture.secondesRestantes;
        _chargement = false;
      });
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
        // Le temps est écoulé : on remet ce qui est coché plutôt que de
        // laisser l'élève devant un écran mort.
        _remettre(automatique: true);
        return;
      }
      setState(() => _restant = restant - 1);
    });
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

  Future<void> _remettre({bool automatique = false}) async {
    if (_remise || _remis) return;
    setState(() {
      _remise = true;
      _erreur = null;
    });
    try {
      await ref
          .read(espaceEleveRepositoryProvider)
          .remettre(widget.devoir.id, _cochees);
      _horloge?.cancel();
      ref.invalidate(mesCompositionsProvider);
      if (!mounted) return;
      setState(() {
        _remis = true;
        _remise = false;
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
    // ⚠ CET ÉCRAN EST UNE ROUTE DE PLEIN ÉCRAN, pas un onglet : il porte
    // donc lui-même son `Scaffold`, sa `SafeArea` et ses marges. Sans eux —
    // c'était le cas jusqu'au 09/12/2026 — le bandeau du haut passait sous
    // la barre d'état et la rangée du bas sous la barre de navigation
    // gestuelle : l'élève voyait son chronomètre et son bouton « Remettre »
    // amputés par le système.
    return Scaffold(
      backgroundColor: AppColors.canvas,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: _contenu(context),
        ),
      ),
    );
  }

  Widget _contenu(BuildContext context) {
    if (_remis) {
      return _CopieRemise(
        titre: widget.devoir.titre,
        surSortie: _fermeeSurSortie,
      );
    }
    if (_chargement) {
      return const Center(child: CircularProgressIndicator());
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
          surQuitter: _remise ? null : () => context.pop(),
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
              surBascule: (id) => setState(() {
                _planifierSauvegarde();
                _cochees.contains(id) ? _cochees.remove(id) : _cochees.add(id);
              }),
            ),
          ),
        ),
        if (_erreur != null) ...[
          const SizedBox(height: 8),
          Text(_erreur!, style: const TextStyle(color: AppColors.danger)),
        ],
        const SizedBox(height: 12),
        // Sur un téléphone, l'avertissement et le bouton ne tiennent pas
        // côte à côte : la phrase se débitait en quatre lignes étroites et le
        // bouton était comprimé. L'un AU-DESSUS de l'autre, et le bouton
        // prend toute la largeur — c'est le geste le plus important de
        // l'écran, il doit se presser sans viser.
        Text(
          'Une seule composition par devoir : une fois remise, la copie ne '
          'se reprend pas.',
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
              // `minimumSize` et non une hauteur fixe : le bouton ne peut
              // pas être plus petit que la cible tactile, mais il grandit si
              // l'élève a choisi une grande police dans Android.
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
  const _CopieRemise({required this.titre, this.surSortie = false});

  final String titre;

  /// La copie s'est fermée parce que l'élève a quitté l'épreuve.
  ///
  /// ⚠ IL DOIT L'APPRENDRE ICI, ET TOUT DE SUITE. Un élève qui revient et
  /// trouve « copie remise » sans explication croira à une panne, puis le
  /// dira à son instructeur comme telle. Le dire évite une injustice
  /// ressentie, et surtout évite qu'un vrai défaut se cache un jour
  /// derrière cette même surprise.
  final bool surSortie;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              surSortie
                  ? Icons.exit_to_app_rounded
                  : Icons.check_circle_outline,
              size: 56,
              color: surSortie ? AppColors.warning : AppColors.success,
            ),
            const SizedBox(height: 16),
            Text(
              surSortie ? 'Copie fermée' : 'Copie remise',
              style: const TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w800,
                color: AppColors.ink,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              surSortie
                  ? 'Vous avez quitté l\'épreuve : « $titre » a été fermé '
                        'avec les réponses cochées à ce moment-là. Si vous '
                        'avez été interrompu malgré vous, signalez-le à votre '
                        'instructeur.'
                  : '« $titre » est remis. Votre instructeur en fait la '
                        'correction.',
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppColors.inkMuted),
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
