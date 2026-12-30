// Les appréciations vues de l'Administration (demande de l'école, 29/12/2026).
//
// L'administrateur y parcourt les élèves et les stagiaires division par
// division, ouvre l'un d'eux, et lit ce qui lui a été porté : l'évolution en
// graphe, les appréciations en détail, et les observations des cadres l'une
// sous l'autre — avec, sur demande, une synthèse de ces observations par
// l'IA. Le catalogue des rubriques est au second onglet.

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:sig_ensoa/core/erreurs.dart';
import 'package:sig_ensoa/core/theme.dart' hide AlertLevel, AlertLevelColor;
import '../../models/apprenant.dart';
import '../../models/appreciation.dart';
import '../../models/classe.dart';
import '../../models/division.dart';
import '../../shared/widgets/common.dart';
import '../../shared/widgets/filtres_scolarite.dart';
import '../apprenants/appreciation_dialog.dart';
import '../apprenants/appreciations_section.dart';
import '../apprenants/bureaux.dart';
import '../apprenants/catalogues_rh_dialog.dart';
import '../apprenants/data/appreciations_repository.dart';
import '../apprenants/providers/apprenants_providers.dart';
import '../apprenants/providers/appreciations_providers.dart';
import '../matieres/providers/matieres_providers.dart';

class AppreciationsAdminScreen extends StatelessWidget {
  const AppreciationsAdminScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const DefaultTabController(
      length: 2,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TabBar(
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            labelColor: AppColors.navy,
            unselectedLabelColor: AppColors.inkMuted,
            indicatorColor: AppColors.navy,
            tabs: [
              Tab(text: 'Élèves et stagiaires'),
              Tab(text: 'Rubriques'),
            ],
          ),
          SizedBox(height: 16),
          Expanded(
            child: TabBarView(
              physics: NeverScrollableScrollPhysics(),
              children: [_ParDivision(), RubriquesAppreciationPage()],
            ),
          ),
        ],
      ),
    );
  }
}

/// La moyenne des étoiles d'un ensemble d'appréciations.
double? _moyenne(Iterable<Appreciation> source) {
  final valeurs = [for (final a in source) ...a.etoiles.values];
  if (valeurs.isEmpty) return null;
  return valeurs.reduce((a, b) => a + b) / valeurs.length;
}

class _ParDivision extends ConsumerStatefulWidget {
  const _ParDivision();

  @override
  ConsumerState<_ParDivision> createState() => _ParDivisionState();
}

class _ParDivisionState extends ConsumerState<_ParDivision> {
  String? _divisionId;
  ChoixScolarite _choix = const ChoixScolarite.tout();
  String _recherche = '';
  String? _eleveId;

  @override
  Widget build(BuildContext context) {
    // Les divisions qui forment : le Commandement ne tient que du personnel,
    // qu'on n'apprécie pas.
    final divisions = divisionsDuBureau(
      ref.watch(divisionsProvider).value ?? const <Division>[],
      Bureau.scolarite,
    );
    final divisionId = _divisionId ?? divisions.firstOrNull?.id;
    if (divisionId == null) {
      return const EmptyState(
        message: 'Aucune division à afficher.',
        icon: Icons.school_outlined,
      );
    }

    final promotions = ref.watch(promotionsParDivisionProvider(divisionId));
    final stages = (ref.watch(classesListProvider).value ?? const <Classe>[])
        .where((c) => c.divisionId == divisionId && c.type == ClasseType.stage)
        .toList();
    final elevesAsync = ref.watch(apprenantsByDivisionProvider(divisionId));
    final appreciations =
        ref.watch(appreciationsDivisionProvider(divisionId)).value ??
        const <Appreciation>[];
    final parEleve = <String, List<Appreciation>>{};
    for (final a in appreciations) {
      parEleve.putIfAbsent(a.apprenantId, () => []).add(a);
    }

    final cle = _recherche.trim().toLowerCase();
    final eleves = (elevesAsync.value ?? const <Apprenant>[]).where((e) {
      if (_choix.promotionId != null && e.promotionId != _choix.promotionId) {
        return false;
      }
      if (_choix.stageId != null && e.classeId != _choix.stageId) return false;
      if (cle.isEmpty) return true;
      return '${e.nom} ${e.prenom} ${e.matricule ?? ''}'.toLowerCase().contains(
        cle,
      );
    }).toList();
    final choisi = eleves.where((e) => e.id == _eleveId).firstOrNull;

    // Les filtres tiennent toute la largeur, au-dessus de la liste et du
    // dossier : serrés dans la colonne de gauche, les trois divisions
    // passaient sur trois lignes.
    final filtres = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final d in divisions)
              FilterChipPill(
                label: d.nom,
                selected: d.id == divisionId,
                onTap: () => setState(() {
                  _divisionId = d.id;
                  _choix = const ChoixScolarite.tout();
                  _eleveId = null;
                }),
              ),
          ],
        ),
        const SizedBox(height: 12),
        PromotionsEtStagesFilters(
          promotions: promotions,
          stages: stages,
          choix: _choix,
          onChoix: (c) => setState(() {
            _choix = c;
            _eleveId = null;
          }),
        ),
      ],
    );

    final liste = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TextField(
          decoration: const InputDecoration(
            prefixIcon: Icon(Icons.search),
            hintText: 'Rechercher un élève ou un stagiaire',
            isDense: true,
          ),
          onChanged: (v) => setState(() => _recherche = v),
        ),
        const SizedBox(height: 8),
        Expanded(
          child: elevesAsync.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => EmptyState(
              message: 'Erreur de chargement : ${messageErreur(e)}',
              icon: Icons.error_outline,
            ),
            data: (_) => eleves.isEmpty
                ? const EmptyState(
                    message: 'Aucun élève ni stagiaire ici.',
                    icon: Icons.person_search_outlined,
                  )
                : ListView.separated(
                    itemCount: eleves.length,
                    separatorBuilder: (_, _) => const Divider(height: 1),
                    itemBuilder: (context, i) {
                      final e = eleves[i];
                      final siennes = parEleve[e.id] ?? const <Appreciation>[];
                      final moyenne = _moyenne(siennes);
                      return ListTile(
                        selected: e.id == _eleveId,
                        selectedTileColor: AppColors.blueMist,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 8,
                        ),
                        title: Text('${e.nom} ${e.prenom}'),
                        subtitle: Text(
                          siennes.isEmpty
                              ? 'Aucune appréciation'
                              : '${siennes.length} appréciation(s)',
                          style: const TextStyle(color: AppColors.inkMuted),
                        ),
                        trailing: moyenne == null
                            ? null
                            : Text(
                                moyenne.toStringAsFixed(2),
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                        onTap: () {
                          if (MediaQuery.of(context).size.width >= 1100) {
                            setState(() => _eleveId = e.id);
                          } else {
                            showDialog<void>(
                              context: context,
                              builder: (_) => Dialog(
                                insetPadding: const EdgeInsets.all(16),
                                child: Padding(
                                  padding: const EdgeInsets.all(20),
                                  child: _DossierEleve(
                                    eleve: e,
                                    fermable: true,
                                  ),
                                ),
                              ),
                            );
                          }
                        },
                      );
                    },
                  ),
          ),
        ),
      ],
    );

    return LayoutBuilder(
      builder: (context, contraintes) {
        final corps = contraintes.maxWidth < 1100
            ? liste
            : Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(width: 460, child: liste),
                  const VerticalDivider(width: 32),
                  Expanded(
                    child: choisi == null
                        ? const EmptyState(
                            message:
                                'Choisissez un élève ou un stagiaire pour voir ses '
                                'appréciations.',
                            icon: Icons.star_outline_rounded,
                          )
                        : _DossierEleve(
                            key: ValueKey(choisi.id),
                            eleve: choisi,
                          ),
                  ),
                ],
              );
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            filtres,
            const SizedBox(height: 12),
            Expanded(child: corps),
          ],
        );
      },
    );
  }
}

enum _Vue { graphe, detail, observations }

/// Le dossier d'appréciations d'un élève : graphe, détail, observations.
class _DossierEleve extends ConsumerStatefulWidget {
  const _DossierEleve({super.key, required this.eleve, this.fermable = false});

  final Apprenant eleve;
  final bool fermable;

  @override
  ConsumerState<_DossierEleve> createState() => _DossierEleveState();
}

class _DossierEleveState extends ConsumerState<_DossierEleve> {
  _Vue _vue = _Vue.graphe;

  @override
  Widget build(BuildContext context) {
    final eleve = widget.eleve;
    final async = ref.watch(appreciationsApprenantProvider(eleve.id));
    final rubriques =
        ref.watch(toutesLesRubriquesAppreciationProvider).value ??
        const <RubriqueAppreciation>[];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${eleve.nom} ${eleve.prenom}',
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: AppColors.ink,
                    ),
                  ),
                  if (eleve.matricule != null)
                    Text(
                      eleve.matricule!,
                      style: const TextStyle(color: AppColors.inkMuted),
                    ),
                ],
              ),
            ),
            if (widget.fermable)
              IconButton(
                tooltip: 'Fermer',
                icon: const Icon(Icons.close),
                onPressed: () => Navigator.of(context).pop(),
              ),
          ],
        ),
        const SizedBox(height: 12),
        SegmentedButton<_Vue>(
          showSelectedIcon: false,
          segments: const [
            ButtonSegment(
              value: _Vue.graphe,
              label: Text('Graphe'),
              icon: Icon(Icons.show_chart_rounded, size: 18),
            ),
            ButtonSegment(
              value: _Vue.detail,
              label: Text('Détail'),
              icon: Icon(Icons.list_alt_rounded, size: 18),
            ),
            ButtonSegment(
              value: _Vue.observations,
              label: Text('Observations'),
              icon: Icon(Icons.notes_rounded, size: 18),
            ),
          ],
          selected: {_vue},
          onSelectionChanged: (v) => setState(() => _vue = v.first),
        ),
        const SizedBox(height: 16),
        Expanded(
          child: async.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => EmptyState(
              message: 'Erreur de chargement : ${messageErreur(e)}',
              icon: Icons.error_outline,
            ),
            data: (liste) {
              if (liste.isEmpty) {
                return const EmptyState(
                  message: "Aucune appréciation n'a encore été portée.",
                  icon: Icons.star_outline_rounded,
                );
              }
              return switch (_vue) {
                _Vue.graphe => _Graphe(
                  appreciations: liste,
                  rubriques: rubriques,
                ),
                _Vue.detail => ListView(
                  children: [
                    for (final a in liste)
                      CarteAppreciation(
                        appreciation: a,
                        apprenant: eleve,
                        peutEcrire: true,
                        rubriques: rubriques,
                      ),
                  ],
                ),
                _Vue.observations => _Observations(
                  eleve: eleve,
                  appreciations: liste,
                ),
              };
            },
          ),
        ),
      ],
    );
  }
}

/// L'évolution semaine après semaine, puis la moyenne de chaque rubrique.
class _Graphe extends StatelessWidget {
  const _Graphe({required this.appreciations, required this.rubriques});

  final List<Appreciation> appreciations;
  final List<RubriqueAppreciation> rubriques;

  @override
  Widget build(BuildContext context) {
    // Une moyenne par semaine, toutes appréciations de la semaine réunies —
    // deux cadres la même semaine comptent ensemble.
    final parSemaine = <DateTime, List<Appreciation>>{};
    for (final a in appreciations) {
      parSemaine.putIfAbsent(lundiDe(a.semaine), () => []).add(a);
    }
    final semaines = parSemaine.keys.toList()..sort();
    final points = [
      for (var i = 0; i < semaines.length; i++)
        if (_moyenne(parSemaine[semaines[i]]!) case final m?)
          FlSpot(i.toDouble(), m),
    ];

    final parRubrique = <String, List<int>>{};
    for (final a in appreciations) {
      for (final e in a.etoiles.entries) {
        parRubrique.putIfAbsent(e.key, () => []).add(e.value);
      }
    }
    final libelles = {for (final r in rubriques) r.id: r.libelle};
    final ordre = {for (final r in rubriques) r.id: r.ordre};
    final cles = parRubrique.keys.toList()
      ..sort((a, b) => (ordre[a] ?? 999).compareTo(ordre[b] ?? 999));

    return ListView(
      children: [
        const Text(
          'Moyenne par semaine',
          style: TextStyle(fontWeight: FontWeight.w700, color: AppColors.ink),
        ),
        const SizedBox(height: 12),
        SizedBox(
          height: 220,
          child: points.length < 2
              ? Center(
                  child: Text(
                    points.isEmpty
                        ? 'Pas encore de semaine notée.'
                        : 'Une seule semaine notée : '
                              '${points.first.y.toStringAsFixed(2)} / 5. '
                              "Il en faut deux pour tracer l'évolution.",
                    style: const TextStyle(color: AppColors.inkMuted),
                  ),
                )
              : LineChart(
                  LineChartData(
                    minY: 0,
                    maxY: 5,
                    minX: 0,
                    maxX: (semaines.length - 1).toDouble(),
                    gridData: FlGridData(
                      drawVerticalLine: false,
                      horizontalInterval: 1,
                      getDrawingHorizontalLine: (_) => FlLine(
                        color: AppColors.inkMuted.withValues(alpha: 0.14),
                        strokeWidth: 1,
                      ),
                    ),
                    borderData: FlBorderData(show: false),
                    titlesData: FlTitlesData(
                      topTitles: const AxisTitles(),
                      rightTitles: const AxisTitles(),
                      leftTitles: AxisTitles(
                        sideTitles: SideTitles(
                          showTitles: true,
                          interval: 1,
                          reservedSize: 24,
                          getTitlesWidget: (v, _) => Text(
                            '${v.round()}',
                            style: const TextStyle(
                              fontSize: 10,
                              color: AppColors.inkMuted,
                            ),
                          ),
                        ),
                      ),
                      bottomTitles: AxisTitles(
                        sideTitles: SideTitles(
                          showTitles: true,
                          interval: 1,
                          reservedSize: 24,
                          getTitlesWidget: (v, _) {
                            final i = v.round();
                            if (v != i.toDouble() ||
                                i < 0 ||
                                i >= semaines.length) {
                              return const SizedBox.shrink();
                            }
                            return Padding(
                              padding: const EdgeInsets.only(top: 4),
                              child: Text(
                                libelleSemaineCourte(semaines[i]),
                                style: const TextStyle(
                                  fontSize: 10,
                                  color: AppColors.inkMuted,
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                    ),
                    lineBarsData: [
                      LineChartBarData(
                        spots: points,
                        isCurved: true,
                        preventCurveOverShooting: true,
                        barWidth: 2.5,
                        color: AppColors.navy,
                        belowBarData: BarAreaData(
                          show: true,
                          color: AppColors.navy.withValues(alpha: 0.10),
                        ),
                      ),
                    ],
                  ),
                ),
        ),
        const SizedBox(height: 24),
        const Text(
          'Moyenne par rubrique',
          style: TextStyle(fontWeight: FontWeight.w700, color: AppColors.ink),
        ),
        const SizedBox(height: 12),
        for (final cle in cles)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Builder(
              builder: (context) {
                final valeurs = parRubrique[cle]!;
                final m = valeurs.reduce((a, b) => a + b) / valeurs.length;
                return Row(
                  children: [
                    SizedBox(
                      width: 220,
                      child: Text(libelles[cle] ?? 'Rubrique retirée'),
                    ),
                    Expanded(
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(6),
                        child: LinearProgressIndicator(
                          value: m / 5,
                          minHeight: 10,
                          color: AppColors.warning,
                          backgroundColor: AppColors.border,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    SizedBox(
                      width: 40,
                      child: Text(
                        m.toStringAsFixed(2),
                        textAlign: TextAlign.right,
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
      ],
    );
  }
}

/// Les observations écrites, de la plus récente à la plus ancienne, et la
/// synthèse que l'IA peut en tirer.
class _Observations extends ConsumerStatefulWidget {
  const _Observations({required this.eleve, required this.appreciations});

  final Apprenant eleve;
  final List<Appreciation> appreciations;

  @override
  ConsumerState<_Observations> createState() => _ObservationsState();
}

class _ObservationsState extends ConsumerState<_Observations> {
  bool _enCours = false;
  SyntheseAppreciations? _synthese;
  String? _erreur;

  Future<void> _demander() async {
    setState(() {
      _enCours = true;
      _erreur = null;
    });
    try {
      final s = await ref
          .read(appreciationsRepositoryProvider)
          .synthetiser(widget.eleve.id);
      if (!mounted) return;
      setState(() => _synthese = s);
    } catch (e) {
      if (!mounted) return;
      setState(() => _erreur = messageErreur(e));
    } finally {
      if (mounted) setState(() => _enCours = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final avecTexte = widget.appreciations
        .where((a) => (a.observation ?? '').trim().isNotEmpty)
        .toList();
    final synthese = _synthese;

    return ListView(
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                '${avecTexte.length} observation(s)',
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  color: AppColors.ink,
                ),
              ),
            ),
            FilledButton.icon(
              onPressed: avecTexte.isEmpty || _enCours ? null : _demander,
              icon: _enCours
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.auto_awesome_rounded, size: 18),
              label: Text(
                synthese == null ? 'Synthèse par l\'IA' : 'Refaire la synthèse',
              ),
            ),
          ],
        ),
        if (_erreur != null) ...[
          const SizedBox(height: 8),
          Text(_erreur!, style: const TextStyle(color: AppColors.danger)),
        ],
        if (synthese != null) ...[
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppColors.blueMist,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(
                  children: [
                    Icon(
                      Icons.auto_awesome_rounded,
                      size: 18,
                      color: AppColors.navy,
                    ),
                    SizedBox(width: 6),
                    Text(
                      "Synthèse par l'IA",
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        color: AppColors.navy,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(synthese.synthese),
                if (synthese.evolution.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(
                    synthese.evolution,
                    style: const TextStyle(fontStyle: FontStyle.italic),
                  ),
                ],
                for (final (titre, points) in [
                  ('Points forts', synthese.pointsForts),
                  ('Points à travailler', synthese.pointsATravailler),
                ])
                  if (points.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    Text(
                      titre,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    for (final p in points) Text('•  $p'),
                  ],
                const SizedBox(height: 10),
                const Text(
                  "Lecture produite par l'IA à partir des seules observations "
                  'ci-dessous : à vérifier avant tout usage.',
                  style: TextStyle(fontSize: 12, color: AppColors.inkMuted),
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 16),
        if (avecTexte.isEmpty)
          const Text(
            "Aucun cadre n'a encore écrit d'observation sur cet élève.",
            style: TextStyle(color: AppColors.inkMuted),
          ),
        for (final a in avecTexte)
          Container(
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              border: Border.all(color: AppColors.border),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Semaine du ${libelleSemaine(a.semaine)} — '
                  '${a.auteurNom.isEmpty ? 'Auteur inconnu' : a.auteurNom}',
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppColors.inkMuted,
                  ),
                ),
                const SizedBox(height: 6),
                Text(a.observation!.trim()),
              ],
            ),
          ),
      ],
    );
  }
}
