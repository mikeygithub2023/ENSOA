// L'onglet « Appréciations » : la semaine, élève par élève.
//
// La fiche montre l'évolution d'un homme ; cet écran montre l'état d'une
// troupe. On y voit d'un coup qui a été apprécié cette semaine et qui ne
// l'a pas été, et surtout qui décroche — avant que le décrochage ne
// devienne un résultat.
//
// La moyenne générale en tête est celle de **l'effectif affiché** : une
// section si l'on a filtré sur une section, une promotion si l'on est sur
// la promotion. Elle se calcule sur les étoiles elles-mêmes, jamais sur des
// moyennes d'élèves — sans quoi un élève jugé sur une seule rubrique
// pèserait autant qu'un élève jugé sur sept.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:sig_ensoa/core/erreurs.dart';
import 'package:sig_ensoa/core/theme.dart' hide AlertLevel, AlertLevelColor;
import 'package:sig_ensoa/modules/scolarite/compat.dart';
import '../../models/apprenant.dart';
import '../../models/appreciation.dart';
import '../../models/classe.dart';
import '../../models/division.dart';
import '../../shared/widgets/common.dart';
import 'appreciation_dialog.dart';
import 'catalogues_rh_dialog.dart';
import 'portee_promotion.dart';
import 'providers/apprenants_providers.dart';
import 'providers/appreciations_providers.dart';

class AppreciationsTabView extends ConsumerStatefulWidget {
  const AppreciationsTabView({
    super.key,
    required this.division,
    required this.classe,
    this.classesRetenues,
    this.apprenantsRetenus,
  });

  final Division? division;
  final Classe? classe;
  final Set<String>? classesRetenues;
  final Set<String>? apprenantsRetenus;

  @override
  ConsumerState<AppreciationsTabView> createState() =>
      _AppreciationsTabViewState();
}

class _AppreciationsTabViewState extends ConsumerState<AppreciationsTabView> {
  late DateTime _semaine = lundiDe(DateTime.now());

  @override
  Widget build(BuildContext context) {
    final classe = widget.classe;
    final portee = classe == null ? widget.classesRetenues : null;
    final division = widget.division;

    final apprenantsAsync =
        (classe != null
                ? ref.watch(apprenantsByClasseProvider(classe.id))
                : division != null
                ? ref.watch(apprenantsByDivisionProvider(division.id))
                : ref.watch(apprenantsListProvider))
            .dansLesClasses(portee, (a) => a.classeId)
            .pourLesApprenants(widget.apprenantsRetenus, (a) => a.id);

    final semaineAsync = ref.watch(appreciationsSemaineProvider(_semaine));
    final precedenteAsync = ref.watch(
      appreciationsSemaineProvider(
        _semaine.subtract(const Duration(days: 7)),
      ),
    );

    final role = ref.watch(currentProfileProvider).value?.role;
    final peutEcrire =
        role == AppRole.admin ||
        role == AppRole.chefDivision ||
        role == AppRole.commandantPromotion ||
        role == AppRole.commandantBrigade;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: _ChoixDeSemaine(
                semaine: _semaine,
                onChange: (s) => setState(() => _semaine = s),
              ),
            ),
            // Le catalogue est commun à l'école : seul l'administrateur
            // l'amende, et la base le tient pour dit.
            if (role == AppRole.admin)
              TextButton.icon(
                onPressed: () => showRubriquesAppreciationDialog(context),
                icon: const Icon(Icons.tune, size: 18),
                label: const Text('Rubriques'),
              ),
          ],
        ),
        const SizedBox(height: 12),
        Expanded(
          child: apprenantsAsync.when(
            data: (apprenants) {
              // Le personnel n'a pas d'appréciation de scolarité ; sous
              // « Toutes », il ne doit pas gonfler le dénominateur.
              final eleves = apprenants
                  .where((a) => a.type != ApprenantType.personnel)
                  .toList();
              if (eleves.isEmpty) {
                return const EmptyState(
                  message: 'Aucun élève dans cette portée.',
                  icon: Icons.school_outlined,
                );
              }
              return semaineAsync.when(
                data: (semaine) => _Liste(
                  eleves: eleves,
                  semaine: _semaine,
                  duJour: semaine,
                  precedente: precedenteAsync.value ?? const [],
                  peutEcrire: peutEcrire,
                ),
                loading: () => const Center(
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
                error: (e, _) => EmptyState(
                  message: 'Erreur de chargement : ${messageErreur(e)}',
                  icon: Icons.error_outline,
                ),
              );
            },
            loading: () =>
                const Center(child: CircularProgressIndicator(strokeWidth: 2)),
            error: (e, _) => EmptyState(
              message: 'Erreur de chargement : ${messageErreur(e)}',
              icon: Icons.error_outline,
            ),
          ),
        ),
      ],
    );
  }
}

/// Les semaines qu'on peut consulter : les huit dernières, ce qui couvre
/// deux mois — de quoi juger d'une évolution sans noyer la barre.
class _ChoixDeSemaine extends StatelessWidget {
  const _ChoixDeSemaine({required this.semaine, required this.onChange});

  final DateTime semaine;
  final ValueChanged<DateTime> onChange;

  @override
  Widget build(BuildContext context) {
    final courante = lundiDe(DateTime.now());
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (var i = 0; i < 8; i++)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Builder(
                builder: (context) {
                  final s = courante.subtract(Duration(days: 7 * i));
                  return ChoiceChip(
                    label: Text(
                      i == 0
                          ? 'Cette semaine'
                          : 'Sem. du ${libelleSemaineCourte(s)}',
                    ),
                    selected: s == semaine,
                    onSelected: (_) => onChange(s),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }
}

class _Liste extends StatelessWidget {
  const _Liste({
    required this.eleves,
    required this.semaine,
    required this.duJour,
    required this.precedente,
    required this.peutEcrire,
  });

  final List<Apprenant> eleves;
  final DateTime semaine;
  final List<Appreciation> duJour;
  final List<Appreciation> precedente;
  final bool peutEcrire;

  /// Toutes les étoiles portées sur cet effectif, cette semaine-là.
  List<int> _etoilesDe(List<Appreciation> source) => [
    for (final a in source)
      if (eleves.any((e) => e.id == a.apprenantId)) ...a.etoiles.values,
  ];

  double? _moyenne(List<int> etoiles) => etoiles.isEmpty
      ? null
      : etoiles.reduce((a, b) => a + b) / etoiles.length;

  @override
  Widget build(BuildContext context) {
    final etoiles = _etoilesDe(duJour);
    final generale = _moyenne(etoiles);
    final avant = _moyenne(_etoilesDe(precedente));
    final apprecies = duJour
        .where((a) => eleves.any((e) => e.id == a.apprenantId))
        .map((a) => a.apprenantId)
        .toSet();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _Bandeau(
          generale: generale,
          avant: avant,
          valeurs: etoiles.length,
          apprecies: apprecies.length,
          effectif: eleves.length,
        ),
        const SizedBox(height: 12),
        Expanded(
          child: ListView.separated(
            itemCount: eleves.length,
            separatorBuilder: (_, _) => const Divider(height: 1),
            itemBuilder: (context, i) {
              final e = eleves[i];
              final siennes = duJour
                  .where((a) => a.apprenantId == e.id)
                  .toList();
              final valeurs = [
                for (final a in siennes) ...a.etoiles.values,
              ];
              final moyenne = _moyenne(valeurs);
              return ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text('${e.nom} ${e.prenom}'),
                subtitle: Text(
                  siennes.isEmpty
                      ? 'Pas encore appréciée cette semaine'
                      : siennes.map((a) => a.auteurNom).join(' · '),
                  style: TextStyle(
                    color: AppColors.inkMuted,
                    fontStyle: siennes.isEmpty
                        ? FontStyle.italic
                        : FontStyle.normal,
                  ),
                ),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (moyenne != null) ...[
                      for (var n = 1; n <= 5; n++)
                        Icon(
                          n <= moyenne.round()
                              ? Icons.star_rounded
                              : Icons.star_outline_rounded,
                          size: 16,
                          color: n <= moyenne.round()
                              ? AppColors.warning
                              : AppColors.inkMuted,
                        ),
                      const SizedBox(width: 8),
                      Text(
                        moyenne.toStringAsFixed(2),
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ],
                    if (peutEcrire && semaineOuverte(semaine))
                      IconButton(
                        tooltip: 'Porter une appréciation',
                        icon: const Icon(Icons.star_rounded, size: 18),
                        onPressed: () =>
                            showAppreciationDialog(context, apprenant: e),
                      ),
                  ],
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

/// L'appréciation générale de l'effectif affiché.
class _Bandeau extends StatelessWidget {
  const _Bandeau({
    required this.generale,
    required this.avant,
    required this.valeurs,
    required this.apprecies,
    required this.effectif,
  });

  final double? generale;
  final double? avant;
  final int valeurs;
  final int apprecies;
  final int effectif;

  @override
  Widget build(BuildContext context) {
    final ecart = (generale != null && avant != null)
        ? generale! - avant!
        : null;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.blueMist,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Appréciation générale',
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 2),
                Text(
                  generale == null
                      ? 'Aucune appréciation portée cette semaine.'
                      : '$apprecies élève(s) sur $effectif appréciés · '
                            '$valeurs valeur(s) retenue(s)',
                  style: TextStyle(fontSize: 13, color: AppColors.inkMuted),
                ),
              ],
            ),
          ),
          if (generale != null)
            Text(
              generale!.toStringAsFixed(2),
              style: const TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w600,
              ),
            ),
          if (ecart != null) ...[
            const SizedBox(width: 10),
            // Un dixième d'étoile n'est pas une tendance : c'est du bruit.
            Builder(
              builder: (context) {
                final (icone, couleur) = switch (ecart) {
                  > 0.1 => (Icons.trending_up_rounded, AppColors.success),
                  < -0.1 => (Icons.trending_down_rounded, AppColors.warning),
                  _ => (Icons.trending_flat_rounded, AppColors.inkMuted),
                };
                return Icon(icone, color: couleur);
              },
            ),
          ],
        ],
      ),
    );
  }
}
