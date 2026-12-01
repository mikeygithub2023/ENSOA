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

class _ComposerDevoirScreenState extends ConsumerState<ComposerDevoirScreen> {
  List<QuestionSujet>? _questions;
  final Set<String> _cochees = {};

  Timer? _horloge;
  int? _restant;

  bool _chargement = true;
  bool _remise = false;
  bool _remis = false;
  String? _erreur;

  @override
  void initState() {
    super.initState();
    _ouvrir();
  }

  @override
  void dispose() {
    _horloge?.cancel();
    super.dispose();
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
    if (_remis) return _CopieRemise(titre: widget.devoir.titre);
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
                _cochees.contains(id)
                    ? _cochees.remove(id)
                    : _cochees.add(id);
              }),
            ),
          ),
        ),
        if (_erreur != null) ...[
          const SizedBox(height: 8),
          Text(
            _erreur!,
            style: const TextStyle(color: AppColors.danger),
          ),
        ],
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: Text(
                'Une seule composition par devoir : une fois remise, la copie '
                'ne se reprend pas.',
                style: TextStyle(fontSize: 12, color: AppColors.inkMuted),
              ),
            ),
            const SizedBox(width: 12),
            FilledButton.icon(
              onPressed: _remise ? null : _confirmerPuisRemettre,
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
          ],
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
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        IconButton(
          tooltip: 'Revenir à mon espace',
          onPressed: surQuitter,
          icon: const Icon(Icons.arrow_back_rounded),
        ),
        const SizedBox(width: 4),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                titre,
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: AppColors.ink,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                '$repondues question(s) sur $total avec une réponse',
                style: TextStyle(fontSize: 12, color: AppColors.inkMuted),
              ),
            ],
          ),
        ),
        if (restant != null)
          Container(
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
          ),
      ],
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
  const _CopieRemise({required this.titre});

  final String titre;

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
              '« $titre » est remis. Votre instructeur en fait la correction.',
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
