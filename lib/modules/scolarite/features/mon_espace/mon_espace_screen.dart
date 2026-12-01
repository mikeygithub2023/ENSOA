// L'espace de l'élève — ce qu'il vient y chercher, et rien d'autre.
//
// Trois rubriques, dans l'ordre où il s'en sert :
//
//  - **Mes cours** : les leçons de sa phase et les exercices d'application
//    qui les suivent, avec leur document à télécharger. C'est ce qu'il ouvre
//    le plus souvent, donc c'est la première.
//  - **Mes devoirs** : ce qu'il a à rendre, ce qu'il a remis. C'est d'ici
//    qu'il compose.
//  - **Ma situation** : son avancement, son assiduité, et sa fiche.
//
// **Aucune note ne paraît ici, nulle part.** Ni moyenne, ni rang, ni note de
// devoir, ni détail de contrôle. C'est une décision de l'école, et non une
// pièce manquante : la section « Statistiques personnelles » de la fiche, qui
// porte la moyenne et le rang, est retirée de cette vue comme la section
// « Notes ». Ce que l'élève voit de lui-même, ce sont des faits — des cours
// disponibles, des copies remises, des absences —, pas un jugement.
//
// Ce que cela ne remplace pas : la RLS. Un élève qui atteindrait une autre
// adresse n'obtiendrait rien de plus ; les politiques le bornent à sa propre
// fiche et aux cours de sa phase.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import 'package:sig_ensoa/core/erreurs.dart';
import 'package:sig_ensoa/core/theme.dart' hide AlertLevel, AlertLevelColor;
import 'package:sig_ensoa/modules/scolarite/compat.dart';
import '../../models/cours.dart';
import '../../shared/widgets/common.dart';
import 'ma_situation_vue.dart';
import '../apprenants/providers/apprenants_providers.dart';
import '../cours/providers/cours_providers.dart';
import 'adresses.dart';
import 'data/espace_eleve_repository.dart';
import 'providers/espace_eleve_providers.dart';
import 'regles.dart';

final _dateFmt = DateFormat('dd/MM/yyyy');

enum _Rubrique { cours, devoirs, situation }

class MonEspaceScreen extends ConsumerStatefulWidget {
  const MonEspaceScreen({super.key});

  @override
  ConsumerState<MonEspaceScreen> createState() => _MonEspaceScreenState();
}

class _MonEspaceScreenState extends ConsumerState<MonEspaceScreen> {
  _Rubrique _rubrique = _Rubrique.cours;

  @override
  Widget build(BuildContext context) {
    final profil = ref.watch(currentProfileProvider).value;
    if (profil == null) {
      return const Center(child: CircularProgressIndicator());
    }

    final apprenantAsync = ref.watch(monApprenantProvider(profil.id));

    return apprenantAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => EmptyState(
        message: 'Espace illisible : ${messageErreur(e)}',
        icon: Icons.error_outline,
      ),
      data: (apprenant) {
        if (apprenant == null) {
          return const EmptyState(
            message:
                "Aucune fiche n'est rattachée à votre compte. "
                "Signalez-le au bureau de la scolarité.",
            icon: Icons.person_off_outlined,
          );
        }
        // Sans phase, il n'y a ni cours ni devoir à lui montrer : sa fiche
        // seule a du sens, et on évite trois onglets vides.
        if (apprenant.classeId == null) {
          return MaSituationVue(apprenant: apprenant);
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SegmentedButton<_Rubrique>(
              segments: const [
                ButtonSegment(
                  value: _Rubrique.cours,
                  label: Text('Mes cours'),
                  icon: Icon(Icons.menu_book_rounded, size: 18),
                ),
                ButtonSegment(
                  value: _Rubrique.devoirs,
                  label: Text('Mes devoirs'),
                  icon: Icon(Icons.assignment_outlined, size: 18),
                ),
                ButtonSegment(
                  value: _Rubrique.situation,
                  label: Text('Ma situation'),
                  icon: Icon(Icons.insights_rounded, size: 18),
                ),
              ],
              selected: {_rubrique},
              showSelectedIcon: false,
              onSelectionChanged: (choix) =>
                  setState(() => _rubrique = choix.first),
            ),
            const SizedBox(height: 16),
            Expanded(
              child: switch (_rubrique) {
                _Rubrique.cours => _MesCours(classeId: apprenant.classeId!),
                _Rubrique.devoirs => _MesDevoirs(
                  classeId: apprenant.classeId!,
                ),
                _Rubrique.situation => MaSituationVue(apprenant: apprenant),
              },
            ),
          ],
        );
      },
    );
  }
}

// ---------------------------------------------------------------------------
// Mes cours
// ---------------------------------------------------------------------------

class _MesCours extends ConsumerWidget {
  const _MesCours({required this.classeId});

  final String classeId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ressources = ref.watch(coursByClasseProvider(classeId));

    return ressources.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => EmptyState(
        message: 'Cours illisibles : ${messageErreur(e)}',
        icon: Icons.error_outline,
      ),
      data: (toutes) {
        final cours = toutes
            .where((r) => r.type == TypeRessource.cours)
            .toList();
        final exercices = toutes
            .where((r) => r.type == TypeRessource.exercice)
            .toList();

        if (cours.isEmpty && exercices.isEmpty) {
          return const EmptyState(
            message:
                "Aucun cours n'est encore déposé pour votre phase. "
                "Ils paraîtront ici dès que vos instructeurs les publieront.",
            icon: Icons.menu_book_outlined,
          );
        }

        return ListView(
          children: [
            if (cours.isNotEmpty) ...[
              const SectionHeader(title: 'Cours'),
              const SizedBox(height: 4),
              Text(
                'Les leçons dispensées à votre phase.',
                style: TextStyle(fontSize: 13, color: AppColors.inkMuted),
              ),
              const SizedBox(height: 12),
              for (final ressource in cours) ...[
                _CarteRessource(ressource: ressource),
                const SizedBox(height: 10),
              ],
              const SizedBox(height: 12),
            ],
            if (exercices.isNotEmpty) ...[
              const SectionHeader(title: "Exercices d'application"),
              const SizedBox(height: 4),
              Text(
                "Les applications proposées à la suite d'un cours.",
                style: TextStyle(fontSize: 13, color: AppColors.inkMuted),
              ),
              const SizedBox(height: 12),
              for (final ressource in exercices) ...[
                _CarteRessource(
                  ressource: ressource,
                  // Rattacher l'exercice à sa leçon évite de chercher
                  // laquelle il applique.
                  parent: toutes
                      .where((c) => c.id == ressource.coursId)
                      .map((c) => c.titre)
                      .firstOrNull,
                ),
                const SizedBox(height: 10),
              ],
            ],
          ],
        );
      },
    );
  }
}

class _CarteRessource extends ConsumerStatefulWidget {
  const _CarteRessource({required this.ressource, this.parent});

  final Cours ressource;
  final String? parent;

  @override
  ConsumerState<_CarteRessource> createState() => _CarteRessourceState();
}

class _CarteRessourceState extends ConsumerState<_CarteRessource> {
  bool _telechargement = false;

  Future<void> _telecharger() async {
    final chemin = widget.ressource.fichierPath;
    if (chemin == null) return;
    final messager = ScaffoldMessenger.of(context);
    setState(() => _telechargement = true);
    try {
      await ref.read(coursRepositoryProvider).telechargerDocument(chemin);
    } catch (e) {
      messager.showSnackBar(
        SnackBar(
          content: Text(messageErreur(e)),
          backgroundColor: AppColors.danger,
        ),
      );
    } finally {
      if (mounted) setState(() => _telechargement = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ressource = widget.ressource;
    final seance = ressource.dateSeance;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    ressource.titre,
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      color: AppColors.ink,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    [
                      if (widget.parent != null) 'Suite de « ${widget.parent} »',
                      if (seance != null) 'Séance du ${_dateFmt.format(seance)}',
                    ].join(' · '),
                    style: TextStyle(fontSize: 12, color: AppColors.inkMuted),
                  ),
                  if (ressource.description != null &&
                      ressource.description!.trim().isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Text(
                      ressource.description!.trim(),
                      style: const TextStyle(fontSize: 13),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 12),
            if (ressource.aUnDocument)
              OutlinedButton.icon(
                onPressed: _telechargement ? null : _telecharger,
                icon: const Icon(Icons.download_outlined, size: 18),
                label: Text(_telechargement ? '…' : 'Document'),
              )
            else
              Text(
                'Sans document',
                style: TextStyle(fontSize: 12, color: AppColors.inkMuted),
              ),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Mes devoirs
// ---------------------------------------------------------------------------

class _MesDevoirs extends ConsumerWidget {
  const _MesDevoirs({required this.classeId});

  final String classeId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ressources = ref.watch(coursByClasseProvider(classeId));
    final compositions = ref.watch(mesCompositionsProvider);

    if (ressources.isLoading || compositions.isLoading) {
      return const Center(child: CircularProgressIndicator());
    }
    final erreur = ressources.error ?? compositions.error;
    if (erreur != null) {
      return EmptyState(
        message: 'Devoirs illisibles : ${messageErreur(erreur)}',
        icon: Icons.error_outline,
      );
    }

    final devoirs = (ressources.value ?? const <Cours>[])
        .where((r) => r.type == TypeRessource.devoir)
        .toList();
    final parDevoir = {
      for (final c in compositions.value ?? const <MaComposition>[])
        c.devoirId: c,
    };

    if (devoirs.isEmpty) {
      return const EmptyState(
        message:
            "Aucun devoir ne vous est demandé pour l'instant. "
            "Vous serez prévenu dès qu'un instructeur en dépose un.",
        icon: Icons.assignment_outlined,
      );
    }

    final piles = repartirDevoirs(
      devoirs,
      compositions.value ?? const <MaComposition>[],
      identifiant: (d) => d.id,
    );
    final aRendre = piles.aRendre;
    final remis = piles.remis;

    return ListView(
      children: [
        if (aRendre.isNotEmpty) ...[
          const SectionHeader(title: 'À rendre'),
          const SizedBox(height: 12),
          for (final devoir in aRendre) ...[
            _CarteDevoir(
              devoir: devoir,
              composition: parDevoir[devoir.id],
            ),
            const SizedBox(height: 10),
          ],
          const SizedBox(height: 12),
        ],
        if (remis.isNotEmpty) ...[
          const SectionHeader(title: 'Remis'),
          const SizedBox(height: 4),
          Text(
            'Votre instructeur en fait la correction.',
            style: TextStyle(fontSize: 13, color: AppColors.inkMuted),
          ),
          const SizedBox(height: 12),
          for (final devoir in remis) ...[
            _CarteDevoir(
              devoir: devoir,
              composition: parDevoir[devoir.id],
            ),
            const SizedBox(height: 10),
          ],
        ],
      ],
    );
  }
}

class _CarteDevoir extends StatelessWidget {
  const _CarteDevoir({required this.devoir, required this.composition});

  final Cours devoir;
  final MaComposition? composition;

  @override
  Widget build(BuildContext context) {
    final remis = composition?.remise ?? false;
    final commence = composition != null && !remis;
    final remise = devoir.dateRemise;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    devoir.titre,
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      color: AppColors.ink,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    [
                      if (remise != null)
                        'À rendre le ${_dateFmt.format(remise)}',
                      if (devoir.dureeLabel != null)
                        'Temps imparti : ${devoir.dureeLabel}',
                      if (remis && composition?.remisLe != null)
                        'Remis le ${_dateFmt.format(composition!.remisLe!)}',
                    ].join(' · '),
                    style: TextStyle(fontSize: 12, color: AppColors.inkMuted),
                  ),
                  if (commence) ...[
                    const SizedBox(height: 8),
                    Text(
                      'Composition commencée : le temps court déjà.',
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppColors.warning,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 12),
            if (remis)
              const StatusChip(label: 'Remis', level: AlertLevel.success)
            else
              FilledButton.icon(
                onPressed: () =>
                    context.push(AdressesEspaceEleve.devoir, extra: devoir),
                icon: const Icon(Icons.edit_note_rounded, size: 18),
                label: Text(commence ? 'Reprendre' : 'Composer'),
              ),
          ],
        ),
      ),
    );
  }
}
