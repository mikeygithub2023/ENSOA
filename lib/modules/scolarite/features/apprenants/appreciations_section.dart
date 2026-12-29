// Les appréciations d'un élève, semaine après semaine, sur sa fiche.
//
// C'est ici qu'on voit une évolution plutôt qu'un verdict : la suite des
// semaines, et sous chacune le nom du cadre qui l'a portée. Deux cadres
// peuvent avoir apprécié la même semaine — c'est voulu, et les deux
// paraissent côte à côte plutôt que l'un à la place de l'autre.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:sig_ensoa/core/erreurs.dart';
import 'package:sig_ensoa/core/theme.dart' hide AlertLevel, AlertLevelColor;
import 'package:sig_ensoa/modules/scolarite/compat.dart';
import '../../shared/widgets/common.dart';
import '../../models/apprenant.dart';
import '../../models/appreciation.dart';
import 'appreciation_dialog.dart';
import 'providers/appreciations_providers.dart';

class AppreciationsSection extends ConsumerWidget {
  const AppreciationsSection({
    super.key,
    required this.apprenant,
    required this.peutEcrire,
  });

  final Apprenant apprenant;
  final bool peutEcrire;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final listeAsync = ref.watch(appreciationsApprenantProvider(apprenant.id));
    final rubriquesAsync = ref.watch(rubriquesAppreciationProvider);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        listeAsync.when(
          data: (liste) => liste.isEmpty
              ? const EmptyState(
                  message: 'Aucune appréciation portée.',
                  icon: Icons.star_outline_rounded,
                )
              : Column(
                  children: [
                    _Evolution(apprenantId: apprenant.id),
                    const SizedBox(height: 12),
                    for (final a in liste)
                      CarteAppreciation(
                        appreciation: a,
                        apprenant: apprenant,
                        peutEcrire: peutEcrire,
                        rubriques:
                            rubriquesAsync.value ??
                            const <RubriqueAppreciation>[],
                      ),
                  ],
                ),
          loading: () => const Center(
            child: Padding(
              padding: EdgeInsets.all(12),
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
          ),
          error: (e, _) => EmptyState(
            message: 'Erreur de chargement : ${messageErreur(e)}',
            icon: Icons.error_outline,
          ),
        ),
        if (peutEcrire) ...[
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: () =>
                showAppreciationDialog(context, apprenant: apprenant),
            icon: const Icon(Icons.star_rounded, size: 18),
            label: const Text('Porter une appréciation'),
          ),
        ],
      ],
    );
  }
}

/// La suite des moyennes hebdomadaires, la plus ancienne à gauche.
///
/// Un chiffre seul ne dit rien ; c'est la succession qui parle. La dernière
/// semaine porte sa tendance, pour qu'un décrochage se voie sans compter.
class _Evolution extends ConsumerWidget {
  const _Evolution({required this.apprenantId});

  final String apprenantId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final moyennes = ref.watch(moyennesEleveProvider(apprenantId)).value;
    if (moyennes == null || moyennes.isEmpty) return const SizedBox.shrink();

    // Le dépôt les rend de la plus récente à la plus ancienne ; on lit une
    // évolution de gauche à droite.
    final suite = moyennes.reversed.toList();
    final derniere = suite.last;
    final avant = suite.length > 1 ? suite[suite.length - 2] : null;
    final ecart = avant == null ? null : derniere.moyenne - avant.moyenne;

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.blueMist,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Moyenne de la semaine du ${libelleSemaine(derniere.semaine)}',
                  style: TextStyle(fontSize: 13, color: AppColors.inkMuted),
                ),
              ),
              Text(
                derniere.moyenne.toStringAsFixed(2),
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w600,
                ),
              ),
              if (ecart != null) ...[
                const SizedBox(width: 8),
                _Tendance(ecart: ecart),
              ],
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              for (final m in suite)
                Text(
                  '${libelleSemaineCourte(m.semaine)} '
                  '${m.moyenne.toStringAsFixed(2)}',
                  style: TextStyle(fontSize: 12, color: AppColors.inkMuted),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Tendance extends StatelessWidget {
  const _Tendance({required this.ecart});

  final double ecart;

  @override
  Widget build(BuildContext context) {
    // Un dixième d'étoile n'est pas une tendance : c'est du bruit.
    final (texte, icone, couleur) = switch (ecart) {
      > 0.1 => ('en hausse', Icons.trending_up_rounded, AppColors.success),
      < -0.1 => ('en baisse', Icons.trending_down_rounded, AppColors.warning),
      _ => ('stable', Icons.trending_flat_rounded, AppColors.inkMuted),
    };
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icone, size: 16, color: couleur),
        const SizedBox(width: 4),
        Text(texte, style: TextStyle(fontSize: 12, color: couleur)),
      ],
    );
  }
}

/// Une appréciation : sa semaine, ses étoiles, son observation, et son
/// auteur nommé en dessous.
///
/// Elle sert à la fiche de l'élève et au détail de l'onglet Appréciations.
class CarteAppreciation extends ConsumerWidget {
  const CarteAppreciation({
    super.key,
    required this.appreciation,
    required this.apprenant,
    required this.peutEcrire,
    required this.rubriques,
  });

  final Appreciation appreciation;
  final Apprenant apprenant;
  final bool peutEcrire;
  final List<RubriqueAppreciation> rubriques;

  Future<void> _supprimer(BuildContext context, WidgetRef ref) async {
    final auteur = appreciation.auteurNom.isEmpty
        ? ''
        : ' de ${appreciation.auteurNom}';
    final oui = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Supprimer cette appréciation ?'),
        content: Text(
          "L'appréciation$auteur sur ${apprenant.nom} ${apprenant.prenom}, "
          'semaine du ${libelleSemaine(appreciation.semaine)}, sera '
          'définitivement retirée, étoiles et observation comprises.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Annuler'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.danger),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Supprimer'),
          ),
        ],
      ),
    );
    if (oui != true || !context.mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref
          .read(appreciationsRepositoryProvider)
          .supprimer(appreciation.id);
      ref.invalidate(appreciationsApprenantProvider(apprenant.id));
      ref.invalidate(moyennesEleveProvider(apprenant.id));
      ref.invalidate(appreciationsSemaineProvider(appreciation.semaine));
      ref.invalidate(appreciationsDivisionProvider(apprenant.divisionId));
      messenger.showSnackBar(
        const SnackBar(
          content: Text('Appréciation supprimée.'),
          backgroundColor: AppColors.success,
        ),
      );
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(
          content: Text(messageErreur(e)),
          backgroundColor: AppColors.danger,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final moyenne = appreciation.moyenne;
    // L'auteur corrige ou retire la sienne tant que la semaine est ouverte ;
    // l'administrateur, toute appréciation, en tout temps. Ce sont les
    // règles de la base (`appreciations_update`, `appreciations_delete`) :
    // l'écran évite de proposer un geste qui serait refusé.
    final moi = ref.watch(currentProfileProvider).value;
    final corrigeable =
        peutEcrire &&
        (moi?.role == AppRole.admin ||
            (moi != null &&
                appreciation.auteurId == moi.id &&
                semaineOuverte(appreciation.semaine)));

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        border: Border.all(color: AppColors.border),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Semaine du ${libelleSemaine(appreciation.semaine)}',
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
              if (moyenne != null)
                Text(
                  moyenne.toStringAsFixed(2),
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              if (corrigeable)
                IconButton(
                  visualDensity: VisualDensity.compact,
                  tooltip: 'Corriger',
                  icon: const Icon(Icons.edit_outlined, size: 18),
                  onPressed: () => showAppreciationDialog(
                    context,
                    apprenant: apprenant,
                    existante: appreciation,
                  ),
                ),
              if (corrigeable)
                IconButton(
                  visualDensity: VisualDensity.compact,
                  tooltip: 'Supprimer',
                  icon: const Icon(
                    Icons.delete_outline,
                    size: 18,
                    color: AppColors.danger,
                  ),
                  onPressed: () => _supprimer(context, ref),
                ),
            ],
          ),
          const SizedBox(height: 8),
          for (final r in rubriques)
            if (appreciation.etoiles[r.id] case final n?)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Row(
                  children: [
                    Expanded(child: Text(r.libelle)),
                    for (var i = 1; i <= 5; i++)
                      Icon(
                        i <= n
                            ? Icons.star_rounded
                            : Icons.star_outline_rounded,
                        size: 16,
                        color: i <= n ? AppColors.warning : AppColors.inkMuted,
                      ),
                  ],
                ),
              ),
          if ((appreciation.observation ?? '').trim().isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(appreciation.observation!.trim()),
          ],
          const SizedBox(height: 8),
          // L'auteur sous l'appréciation : on sait qui a vu quoi.
          Row(
            children: [
              Icon(Icons.person_outline, size: 14, color: AppColors.inkMuted),
              const SizedBox(width: 4),
              Text(
                appreciation.auteurNom.isEmpty
                    ? 'Auteur inconnu'
                    : appreciation.auteurNom,
                style: TextStyle(fontSize: 12, color: AppColors.inkMuted),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
