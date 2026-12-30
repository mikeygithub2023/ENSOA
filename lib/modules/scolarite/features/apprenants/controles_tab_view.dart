import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:sig_ensoa/core/erreurs.dart';
import 'package:sig_ensoa/core/theme.dart' hide AlertLevel, AlertLevelColor;
import '../../models/classe.dart';
import '../../models/controle.dart';
import '../../models/division.dart';
import 'package:sig_ensoa/modules/scolarite/compat.dart';
import '../../shared/widgets/common.dart';
import '../matieres/providers/matieres_providers.dart';
import 'avancement_notes.dart';
import 'providers/apprenants_providers.dart';
import 'providers/controles_providers.dart';
import 'register_controle_dialog.dart';
import 'sport_section.dart';

class ControlesTabView extends ConsumerWidget {
  const ControlesTabView({
    super.key,
    required this.division,
    required this.classe,
  });

  final Division division;
  final Classe? classe;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final classe = this.classe;
    if (classe == null) {
      return const Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SectionHeader(title: 'Évaluations'),
          SizedBox(height: 12),
          Expanded(
            child: EmptyState(
              message:
                  'Sélectionnez une classe ou un stage pour gérer les contrôles.',
              icon: Icons.grading_outlined,
            ),
          ),
        ],
      );
    }

    final controlesAsync = ref.watch(controlesByClasseProvider(classe.id));
    // Les modules interarmes et les stages ne concernent que les phases
    // (élèves) ; un stage de la Formation Continue se note au contrôle
    // continu et à l'examen final.
    final types = [
      if (classe.type == ClasseType.phase) ...[
        ControleType.module,
        ControleType.stage,
      ],
      ControleType.continu,
      ControleType.examen,
    ];

    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Les activités sportives : le module Sport existe d'office dans
          // chaque phase (migration 056), et ses notes viennent des séances
          // et du barème de chaque activité.
          if (classe.type == ClasseType.phase)
            controlesAsync.when(
              data: (controles) {
                final moduleSport = controles
                    .where((c) => c.type == ControleType.sport)
                    .firstOrNull;
                if (moduleSport == null) return const SizedBox.shrink();
                return Padding(
                  padding: const EdgeInsets.only(bottom: 24),
                  child: SportSection(classe: classe, moduleSport: moduleSport),
                );
              },
              loading: () => const SizedBox.shrink(),
              error: (_, _) => const SizedBox.shrink(),
            ),
          for (final type in types) ...[
            controlesAsync.when(
              data: (controles) => _ControleSection(
                division: division,
                classe: classe,
                type: type,
                controles: controles.where((c) => c.type == type).toList(),
              ),
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (error, _) => EmptyState(
                message: 'Erreur de chargement : ${messageErreur(error)}',
                icon: Icons.error_outline,
              ),
            ),
            const SizedBox(height: 24),
          ],
        ],
      ),
    );
  }
}

class _ControleSection extends ConsumerWidget {
  const _ControleSection({
    required this.division,
    required this.classe,
    required this.type,
    required this.controles,
  });

  final Division division;
  final Classe classe;
  final ControleType type;
  final List<Controle> controles;

  Future<void> _confirmDelete(
    BuildContext context,
    WidgetRef ref,
    Controle controle,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true,
        title: const Text('Supprimer l\'évaluation'),
        content: Text(
          'Voulez-vous vraiment supprimer « ${controle.libelle} » ? Les notes associées seront également supprimées.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Annuler'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Supprimer'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await ref.read(controlesRepositoryProvider).deleteControle(controle.id);
      ref.invalidate(controlesByClasseProvider(controle.classeId));
      messenger.showSnackBar(
        const SnackBar(
          content: Text('Évaluation supprimée.'),
          backgroundColor: AppColors.success,
        ),
      );
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(
          content: Text('Erreur : ${messageErreur(e)}'),
          backgroundColor: AppColors.danger,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final role = ref.watch(currentProfileProvider).value?.role;

    // Créer une évaluation revient à ceux qui tiennent le programme. Le Commandant de Brigade en est exclu : il ne
    // gère que le sport, qui a sa propre section juste au-dessus.
    final peutCreer = role != AppRole.commandantBrigade;

    // Le corriger ou le supprimer, en revanche, reste à l'administrateur :
    // changer un coefficient ou effacer un contrôle avec toutes ses notes
    // touche au barème d'une promotion entière.
    final peutCorriger = role == AppRole.admin;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: SectionHeader(title: type.sectionLabel(classe.type)),
            ),
            // Le bouton reste actif même sans item au catalogue : la
            // fenêtre explique alors ce qui manque. Désactivé, il laissait
            // l'utilisateur devant un bouton gris sans lui dire pourquoi.
            if (peutCreer)
              FilledButton.icon(
                onPressed: () => showRegisterControleDialog(
                  context,
                  division: division,
                  classe: classe,
                  type: type,
                ),
                icon: const Icon(Icons.add, size: 18),
                label: Text('Enregistrer un ${type.noun(classe.type)}'),
              ),
          ],
        ),
        const SizedBox(height: 12),
        if (controles.isEmpty)
          EmptyState(
            message: 'Aucun ${type.noun(classe.type)} enregistré.',
            icon: Icons.grading_outlined,
          )
        else
          Column(
            children: [
              for (final controle in controles) ...[
                _ControleTile(
                  controle: controle,
                  peutCorriger: peutCorriger,
                  onVoirDetail: () => context.push(
                    '/scolarite/apprenants/controles/${controle.id}',
                  ),
                  onEdit: () => showEditControleDialog(
                    context,
                    division: division,
                    classe: classe,
                    existing: controle,
                  ),
                  onDelete: () => _confirmDelete(context, ref, controle),
                ),
                const SizedBox(height: 8),
              ],
            ],
          ),
      ],
    );
  }
}

class _ControleTile extends ConsumerWidget {
  const _ControleTile({
    required this.controle,
    required this.peutCorriger,
    required this.onVoirDetail,
    required this.onEdit,
    required this.onDelete,
  });

  final Controle controle;

  /// Seul l'administrateur corrige ou supprime un contrôle. Les autres le
  /// lisent, et peuvent en créer si leur poste l'autorise.
  final bool peutCorriger;
  final VoidCallback onVoirDetail;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Les notes de CE contrôle : la page de saisie les recharge à chaque
    // note enregistrée, et le compte suit sans attendre.
    final notes = ref.watch(notesByControleProvider(controle.id)).value;
    final apprenants = ref
        .watch(apprenantsByClasseProvider(controle.classeId))
        .value;
    final matieres = ref.watch(controleMatieresProvider).value;
    final avancement = notes == null || apprenants == null || matieres == null
        ? null
        : avancementDesNotes(
            controle: controle,
            notes: notes,
            apprenants: {for (final a in apprenants) a.id},
            matieresDuControle: matieres,
          );

    return Material(
      color: AppColors.blueMist,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadii.card),
        side: const BorderSide(color: AppColors.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          children: [
            Expanded(
              child: Text(
                controle.libelle,
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
            const SizedBox(width: 16),
            AvancementChip(avancement: avancement),
            const SizedBox(width: 8),
            StatusChip(
              label: 'Coefficient ${controle.coefficient}',
              level: AlertLevel.info,
            ),
            const SizedBox(width: 8),
            OutlinedButton(
              onPressed: onVoirDetail,
              child: const Text('Détail'),
            ),
            if (peutCorriger) ...[
              const SizedBox(width: 8),
              IconButton(
                icon: const Icon(Icons.edit_outlined, size: 20),
                onPressed: onEdit,
                tooltip: 'Modifier',
              ),
              IconButton(
                icon: const Icon(
                  Icons.delete_outline,
                  size: 20,
                  color: AppColors.danger,
                ),
                onPressed: onDelete,
                tooltip: 'Supprimer',
              ),
            ],
          ],
        ),
      ),
    );
  }
}
