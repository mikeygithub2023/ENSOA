// Le tableau de bord de l'élève — la première chose qu'il voit.
//
// CE QU'IL RÉPOND, DANS CET ORDRE. Un élève qui ouvre l'application a trois
// questions, et elles ne se valent pas :
//
//  1. « Qu'est-ce que j'ai à faire ? » — les **orientations**, en haut, parce
//     que c'est la seule chose qui demande une action aujourd'hui.
//  2. « Où j'en suis ? » — l'**avancement** : ce qui est remis sur ce qui est
//     demandé, en faits dénombrables.
//  3. « Où je vais ? » — l'**accès direct** aux trois rubriques.
//
// L'ancien écran répondait d'abord à une quatrième question que personne ne
// posait : « quelles rubriques existe-t-il ? » — trois onglets, et une liste
// de cours. Il fallait lire la liste entière pour savoir qu'un devoir était à
// rendre le lendemain.
//
// ⚠ AUCUN CHIFFRE TIRÉ DE SES NOTES, NULLE PART. C'est la décision de
// l'école, rappelée dans `mon_espace_screen.dart` et dans
// `espace_eleve_repository.dart`, et c'est un tableau de bord qui la met le
// plus en danger : une « progression » devient vite une moyenne. Ni
// moyenne, ni rang, ni note de contrôle, ni note de devoir. Les compteurs
// qui s'affichent ici sont des **dénombrements** — des cours disponibles,
// des copies remises, des absences portées au compte.
//
// LA SEULE EXCEPTION, ET ELLE EST BORNÉE : « Mon niveau par matière », où
// l'école a voulu, le 10/12/2026, que l'élève sache enfin où porter son
// effort. Il y lit un palier — fort, moyen, faible — et le nombre de notes
// qui le composent. **Le chiffre, lui, ne quitte pas le serveur** : les
// seuils vivent dans `scolarite.mon_profil_matieres()`, et rien de ce qui
// arrive ici ne permet de reconstituer une moyenne. Voir
// `niveaux_matieres.dart`.
//
// LA SECONDE EXCEPTION, BORNÉE DE LA MÊME FAÇON : « Mon avancement », où
// l'école a voulu, le 11/12/2026, que l'élève voie s'il progresse. Il y lit
// une courbe qui ne monte QUE PAR MARCHES — à renforcer, acquis, point fort.
// **N'adoucissez pas ce tracé.** Une pente entre deux paliers laisserait
// lire une hauteur intermédiaire, et une hauteur qui croît avec la moyenne
// s'inverse : ce serait rendre la note. Voir `evolution_niveau.dart`.
//
// CE QUI A QUITTÉ CET ÉCRAN le 11/12/2026, pour que personne ne le remette
// par réflexe : « Accès direct », trois grandes tuiles qui doublaient la
// barre du bas ; et les deux barres de progression de l'ancien
// « Mon avancement », dont les nombres sont restés sous « Mes statistiques ».
//
// Ce que cela ne remplace pas : la RLS. Les chiffres sont tirés de ce que le
// serveur accepte de servir à cet élève, et rien d'autre ne lui parviendrait.

import 'package:flutter/material.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:sig_ensoa/core/erreurs.dart';
import 'package:sig_ensoa/core/theme.dart' hide AlertLevel, AlertLevelColor;
import '../../models/absence.dart';
import '../../models/apprenant.dart';
import '../../models/classe.dart';
import '../../models/cours.dart';
import '../../models/division.dart';
import '../../models/permission.dart';
import '../../shared/widgets/common.dart';
import '../../shared/widgets/ligne_cartes.dart';
import '../apprenants/providers/absences_providers.dart';
import '../apprenants/providers/permissions_providers.dart';
import '../cours/providers/cours_providers.dart';
import '../matieres/providers/matieres_providers.dart';
import 'data/espace_eleve_repository.dart';
import 'orientations.dart';
import 'providers/espace_eleve_providers.dart';
import 'widgets_eleve.dart';

class TableauDeBordVue extends ConsumerWidget {
  const TableauDeBordVue({
    super.key,
    required this.apprenant,
    required this.onAller,
  });

  final Apprenant apprenant;

  /// Mène vers une rubrique. L'écran qui héberge la vue tient l'onglet
  /// courant : le tableau de bord ne sait pas comment on y navigue.
  final void Function(RubriqueEleve rubrique) onAller;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final classeId = apprenant.classeId;
    final ressourcesAsync = classeId == null
        ? const AsyncValue<List<Cours>>.data(<Cours>[])
        : ref.watch(coursByClasseProvider(classeId));
    final compositionsAsync = ref.watch(mesCompositionsProvider);
    final absencesAsync = ref.watch(absencesByApprenantProvider(apprenant.id));
    final permissionsAsync = ref.watch(
      permissionsByApprenantProvider(apprenant.id),
    );

    // Les cours et les compositions font le fond du tableau : sans eux, il n'y
    // a rien à montrer. L'assiduité, elle, se contente d'arriver en retard —
    // les cartes se remplissent quand elle arrive, sans vider l'écran.
    if (ressourcesAsync.isLoading || compositionsAsync.isLoading) {
      return const Center(child: CircularProgressIndicator());
    }
    final erreur = ressourcesAsync.error ?? compositionsAsync.error;
    if (erreur != null) {
      return EmptyState(
        message: 'Tableau de bord illisible : ${messageErreur(erreur)}',
        icon: Icons.error_outline,
      );
    }

    final ressources = ressourcesAsync.value ?? const <Cours>[];
    final compositions = compositionsAsync.value ?? const <MaComposition>[];
    final absences = absencesAsync.value ?? const <Absence>[];
    final permissions = permissionsAsync.value ?? const <Permission>[];

    final avancement = avancementDeLeleve(
      ressources: ressources,
      compositions: compositions,
      absences: absences,
      permissions: permissions.length,
    );
    final orientations = orientationsDeLeleve(
      ressources: ressources,
      compositions: compositions,
      maintenant: DateTime.now(),
    );

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
      children: [
        _Entete(apprenant: apprenant, avancement: avancement),
        const SizedBox(height: 20),

        // La rubrique ne porte QUE des devoirs — décision de l'école du
        // 11/12/2026. C'est `orientationsDeLeleve` qui le garantit, et son
        // en-tête dit ce qui en est sorti et où cela se lit désormais.
        TitreSection(
          titre: 'À faire maintenant',
          appoint: avancement.devoirsARendre > 0
              ? '${avancement.devoirsARendre} à rendre'
              : null,
        ),
        for (final orientation in orientations) ...[
          CarteOrientation(
            orientation: orientation,
            onOuvrir: orientation.mene == null
                ? null
                : () => onAller(orientation.mene!),
          ),
          const SizedBox(height: 10),
        ],
        const SizedBox(height: 12),

        const _NiveauxParMatiere(),
        const SizedBox(height: 20),

        const _CourbesNiveau(),
        const SizedBox(height: 20),

        const TitreSection(titre: 'Mes statistiques'),
        LigneCartes(
          cartes: [
            CarteStat(
              libelle: 'Cours',
              valeur: avancement.cours,
              icone: Icons.menu_book_rounded,
              teinte: AppColors.blueDeep,
            ),
            CarteStat(
              libelle: 'Exercices',
              valeur: avancement.exercices,
              icone: Icons.fitness_center_rounded,
              teinte: AppColors.blue,
            ),
          ],
        ),
        const SizedBox(height: 12),
        LigneCartes(
          cartes: [
            CarteStat(
              libelle: 'Devoirs à rendre',
              valeur: avancement.devoirsARendre,
              icone: Icons.pending_actions_rounded,
              teinte: avancement.devoirsARendre == 0
                  ? AppColors.success
                  : AppColors.warning,
              appoint: avancement.devoirsEnCours > 0
                  ? 'dont ${avancement.devoirsEnCours} commencé(s)'
                  : null,
            ),
            CarteStat(
              libelle: 'Absences',
              valeur: avancement.absences,
              icone: Icons.event_busy_rounded,
              teinte: avancement.absencesNonJustifiees == 0
                  ? AppColors.blueDeep
                  : AppColors.danger,
              appoint: avancement.absencesNonJustifiees > 0
                  ? 'dont ${avancement.absencesNonJustifiees} non justifiée(s)'
                  : null,
            ),
          ],
        ),
        const SizedBox(height: 12),
        LigneCartes(
          cartes: [
            CarteStat(
              libelle: 'Documents à télécharger',
              valeur: avancement.documents,
              icone: Icons.description_outlined,
              teinte: AppColors.blue,
            ),
            CarteStat(
              libelle: 'Permissions',
              valeur: avancement.permissions,
              icone: Icons.flight_takeoff_rounded,
              teinte: AppColors.blueDeep,
            ),
          ],
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// L'en-tête : qui je suis, et où j'en suis
// ---------------------------------------------------------------------------

/// La carte de contraste du tableau de bord.
///
/// Sombre, pour qu'elle serve d'ancre en haut de l'écran et qu'on reconnaisse
/// l'application d'un coup d'œil. Elle porte l'anneau des devoirs remis
/// parce que c'est le seul chiffre qui résume l'ensemble — et son centre
/// écrit la part en clair, l'anneau seul n'étant pas lisible.
class _Entete extends ConsumerWidget {
  const _Entete({required this.apprenant, required this.avancement});

  final Apprenant apprenant;
  final AvancementEleve avancement;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final divisions = ref.watch(divisionsProvider).value ?? const <Division>[];
    final classes = ref.watch(classesListProvider).value ?? const <Classe>[];
    final division = divisions
        .where((d) => d.id == apprenant.divisionId)
        .firstOrNull;
    final classe = classes
        .where((c) => c.id == apprenant.classeId)
        .firstOrNull;

    final part = avancement.partRemise;

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppRadii.card),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppColors.contrastCard, AppColors.blueDeep],
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      salutation(DateTime.now()),
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: AppColors.blueSoft,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${apprenant.prenom} ${apprenant.nom}'.trim(),
                      style: const TextStyle(
                        fontSize: 19,
                        height: 1.35,
                        leadingDistribution: TextLeadingDistribution.even,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        if (apprenant.grade != null) _Puce(apprenant.grade!),
                        if (classe != null) _Puce(classe.nom),
                        if (division != null) _Puce(division.nom),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              AnneauProgression(
                part: part,
                centre: part == null
                    ? '—'
                    : '${(part * 100).round()}%',
                sousCentre: 'remis',
                teinte: AppColors.blueBright,
              ),
            ],
          ),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(AppRadii.control),
            ),
            child: Text(
              avancement.devoirs == 0
                  ? 'Aucun devoir n’est encore demandé à votre phase.'
                  : '${avancement.devoirsRemis} copie(s) remise(s) sur '
                        '${avancement.devoirs} devoir(s) demandé(s) à votre phase. '
                        'La correction revient à vos instructeurs.',
              style: TextStyle(
                fontSize: 12,
                height: 1.35,
                color: Colors.white.withValues(alpha: 0.86),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// La salutation, selon l'heure. Extraite pour qu'elle s'éprouve : « Bonsoir »
/// à neuf heures du matin se remarque, et personne ne le voit en relisant.
String salutation(DateTime quand) => switch (quand.hour) {
  < 12 => 'Bonjour,',
  < 18 => 'Bon après-midi,',
  _ => 'Bonsoir,',
};

class _Puce extends StatelessWidget {
  const _Puce(this.texte);

  final String texte;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(AppRadii.pill),
      ),
      child: Text(
        texte,
        style: const TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.w700,
          color: Colors.white,
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Mon avancement : les courbes de palier
// ---------------------------------------------------------------------------

/// L'avancement de l'élève : une courbe générale, puis une par matière.
///
/// CE QUI ÉTAIT ICI AVANT, ET POURQUOI C'EST PARTI. Deux barres — copies
/// remises, documents consultés — et trois compteurs. Cela disait ce que
/// l'élève avait FAIT, jamais où il en était ARRIVÉ. L'école a tranché le
/// 11/12/2026 : « Mon avancement » montre désormais si le niveau monte. Les
/// dénombrements n'ont pas disparu, ils sont restés sous « Mes statistiques »,
/// qui est leur place.
///
/// ⚠ LA COURBE NE MONTE QUE PAR MARCHES, ET IL NE FAUT PAS L'ADOUCIR. Trois
/// hauteurs : à renforcer, acquis, point fort. `isStepLineChart` n'est pas un
/// choix d'esthétique — une ligne qui monterait en pente laisserait lire une
/// valeur entre deux paliers, et cette valeur n'existe pas. L'inventer
/// reviendrait à rendre la note que l'école a décidé de taire. Voir
/// `evolution_niveau.dart`, qui porte l'avertissement en entier.
class _CourbesNiveau extends ConsumerWidget {
  const _CourbesNiveau();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final evolution = ref.watch(monEvolutionNiveauProvider);
    final courbes = evolution.value ?? const <CourbeNiveau>[];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TitreSection(
          titre: 'Mon avancement',
          appoint: resumeDeLevolution(courbes),
        ),
        ..._contenu(evolution, courbes),
      ],
    );
  }

  List<Widget> _contenu(
    AsyncValue<List<CourbeNiveau>> evolution,
    List<CourbeNiveau> courbes,
  ) {
    // Le détail serveur ne descend jamais à l'écran : `messageErreur` rend
    // une phrase, le reste va aux journaux.
    final erreur = evolution.error;
    if (erreur != null) {
      return [
        _Mention(
          'Votre avancement est momentanément illisible : '
          '${messageErreur(erreur)}',
          icone: Icons.cloud_off_rounded,
        ),
      ];
    }

    if (evolution.isLoading && courbes.isEmpty) {
      return const [
        _Mention('Lecture de votre avancement…', icone: Icons.hourglass_empty),
      ];
    }

    final generale = courbeGenerale(courbes);
    if (generale == null) {
      return const [
        _Mention(
          'Votre avancement paraîtra ici dès vos premières évaluations. Il '
          'montre si votre niveau monte, jamais un chiffre.',
          icone: Icons.show_chart_rounded,
        ),
      ];
    }

    final matieres = courbesParMatiere(courbes);
    return [
      _CarteCourbe(courbe: generale),
      for (final courbe in matieres) ...[
        const SizedBox(height: 12),
        _CarteCourbe(courbe: courbe),
      ],
    ];
  }
}

/// Une courbe et ce qu'elle dit : le titre, le sens, le tracé.
class _CarteCourbe extends StatelessWidget {
  const _CarteCourbe({required this.courbe});

  final CourbeNiveau courbe;

  /// La teinte suit le palier D'AUJOURD'HUI, pas la tendance : l'élève doit
  /// reconnaître d'un coup d'œil où il en est, et non d'où il vient.
  ///
  /// `faible` prend l'ambre et jamais le rouge, pour la même raison que dans
  /// `_GroupeNiveau` : l'écran dit où progresser, il ne sanctionne pas.
  AlertLevel get _palier => switch (courbe.niveauActuel) {
    NiveauMatiere.fort => AlertLevel.success,
    NiveauMatiere.moyen => AlertLevel.info,
    NiveauMatiere.faible => AlertLevel.warning,
  };

  @override
  Widget build(BuildContext context) {
    final teinte = _palier.color;
    final tendance = courbe.tendance;

    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  courbe.estGenerale
                      ? Icons.insights_rounded
                      : Icons.subject_rounded,
                  size: 18,
                  color: teinte,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    courbe.titre,
                    style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w800,
                      color: AppColors.ink,
                    ),
                  ),
                ),
                _Pastille(texte: courbe.niveauActuel.libelle, teinte: teinte),
              ],
            ),
            const SizedBox(height: 14),
            // Un seul contrôle ne dessine pas une courbe. Tracer un point
            // isolé sur une grille laisserait croire à une mesure ; la
            // phrase dit ce qui est.
            if (courbe.nombrePoints < 2)
              _Mention(
                'Un seul contrôle pour l’instant. La courbe se dessinera au '
                'suivant.',
                icone: Icons.timeline_outlined,
              )
            else
              SizedBox(
                height: courbe.estGenerale ? 148 : 120,
                child: _TraceNiveau(points: courbe.points, teinte: teinte),
              ),
            if (tendance != null) ...[
              const SizedBox(height: 12),
              Text(
                tendance.explication,
                style: TextStyle(
                  fontSize: 12,
                  height: 1.35,
                  color: AppColors.inkMuted,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// La pastille du palier, à droite du titre.
class _Pastille extends StatelessWidget {
  const _Pastille({required this.texte, required this.teinte});

  final String texte;
  final Color teinte;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: teinte.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        texte,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: teinte,
        ),
      ),
    );
  }
}

/// Le tracé lui-même.
///
/// ⚠ TROIS RÈGLES QU'IL NE FAUT PAS DÉFAIRE :
///
///  1. `isStepLineChart: true` et `isCurved: false`. Une pente ou une courbe
///     de Bézier laisseraient lire une hauteur entre deux paliers. Cette
///     hauteur n'existe pas : le serveur ne rend que 1, 2 ou 3.
///  2. L'axe vertical est **étiqueté en mots**, jamais en chiffres. « 2 » se
///     prend pour une note ; « Acquis » ne se prend pour rien d'autre.
///  3. L'axe horizontal porte le RANG du contrôle, pas sa date. Deux
///     contrôles du même jour occupent deux abscisses ; à l'échelle des
///     jours la courbe se replierait sur elle-même.
class _TraceNiveau extends StatelessWidget {
  const _TraceNiveau({required this.points, required this.teinte});

  final List<PointNiveau> points;
  final Color teinte;

  static const _etiquettes = {
    1: 'À renforcer',
    2: 'Acquis',
    3: 'Point fort',
  };

  @override
  Widget build(BuildContext context) {
    return LineChart(
      LineChartData(
        minY: 0.55,
        maxY: 3.45,
        minX: points.first.rang.toDouble(),
        maxX: points.last.rang.toDouble(),
        gridData: FlGridData(
          show: true,
          drawVerticalLine: false,
          horizontalInterval: 1,
          getDrawingHorizontalLine: (valeur) => FlLine(
            color: AppColors.inkMuted.withValues(alpha: 0.14),
            strokeWidth: 1,
          ),
        ),
        titlesData: FlTitlesData(
          topTitles: const AxisTitles(),
          rightTitles: const AxisTitles(),
          leftTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              interval: 1,
              reservedSize: 74,
              getTitlesWidget: (valeur, meta) {
                final mot = _etiquettes[valeur.round()];
                if (mot == null || valeur != valeur.roundToDouble()) {
                  return const SizedBox.shrink();
                }
                return Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: Text(
                    mot,
                    textAlign: TextAlign.right,
                    style: TextStyle(
                      fontSize: 10,
                      color: AppColors.inkMuted,
                    ),
                  ),
                );
              },
            ),
          ),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              interval: 1,
              reservedSize: 22,
              getTitlesWidget: (valeur, meta) {
                if (valeur != valeur.roundToDouble()) {
                  return const SizedBox.shrink();
                }
                return Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    '${valeur.round()}',
                    style: TextStyle(
                      fontSize: 10,
                      color: AppColors.inkMuted,
                    ),
                  ),
                );
              },
            ),
          ),
        ),
        borderData: FlBorderData(show: false),
        // Pas d'infobulle : elle n'aurait qu'un palier à répéter, et une
        // infobulle sur un tableau de bord d'élève invite à chercher le
        // chiffre qu'elle ne porte pas.
        lineTouchData: const LineTouchData(enabled: false),
        lineBarsData: [
          LineChartBarData(
            spots: [
              for (final point in points)
                FlSpot(point.rang.toDouble(), point.hauteur.toDouble()),
            ],
            isStepLineChart: true,
            isCurved: false,
            barWidth: 2.5,
            color: teinte,
            dotData: FlDotData(
              show: true,
              getDotPainter: (spot, part, barre, index) =>
                  FlDotCirclePainter(
                    radius: 3.5,
                    color: teinte,
                    strokeWidth: 0,
                    strokeColor: teinte,
                  ),
            ),
            belowBarData: BarAreaData(
              show: true,
              color: teinte.withValues(alpha: 0.10),
            ),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Mon niveau par matière
// ---------------------------------------------------------------------------

/// Les matières de l'élève, rangées par palier : ce qu'il tient, et où il
/// doit porter son effort.
///
/// POURQUOI C'EST ICI, ET PAS DERRIÈRE « Moi ». Un palier n'est pas une
/// pièce d'identité : c'est une consigne de travail, de la même nature que
/// les orientations juste au-dessus. L'élève qui ouvre l'application pour
/// savoir quoi faire doit le lire sans aller le chercher.
///
/// ⚠ AUCUN CHIFFRE N'ARRIVE JUSQU'ICI, hormis le nombre de notes. La moyenne
/// est calculée et seuillée par `scolarite.mon_profil_matieres()` ; cette vue
/// reçoit un mot — `fort`, `moyen`, `faible` — et le met en couleur. N'y
/// ajoutez pas de moyenne : ce serait reprendre d'une main ce que la règle
/// de l'école donne de l'autre.
///
/// Ce que la section fait quand elle n'a rien : elle le dit. Une matière sans
/// note n'est **pas** un point faible — elle n'a pas encore été évaluée —, et
/// un blanc se lirait comme une panne.
class _NiveauxParMatiere extends ConsumerWidget {
  const _NiveauxParMatiere();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profil = ref.watch(mesNiveauxParMatiereProvider);
    final matieres = profil.value ?? const <NiveauParMatiere>[];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TitreSection(
          titre: 'Mon niveau par matière',
          appoint: resumeDesNiveaux(matieres),
        ),
        ..._contenu(profil, matieres),
      ],
    );
  }

  List<Widget> _contenu(
    AsyncValue<List<NiveauParMatiere>> profil,
    List<NiveauParMatiere> matieres,
  ) {
    // L'erreur ne descend jamais telle quelle à l'écran : `messageErreur`
    // rend une phrase, et le détail serveur reste dans les journaux.
    final erreur = profil.error;
    if (erreur != null) {
      return [
        _Mention(
          'Vos matières sont momentanément illisibles : '
          '${messageErreur(erreur)}',
          icone: Icons.cloud_off_rounded,
        ),
      ];
    }

    if (profil.isLoading && matieres.isEmpty) {
      return const [
        _Mention('Lecture de vos matières…', icone: Icons.hourglass_empty),
      ];
    }

    final groupes = parNiveau(matieres);
    if (groupes.isEmpty) {
      return const [
        _Mention(
          // Le mot « note » ne paraît nulle part sur cet écran, pas même
          // pour annoncer ce qui viendra : l'épreuve « aucune note, aucune
          // moyenne, aucun rang » de `espace_eleve_test.dart` le refuse, et
          // elle a raison — c'est le mot que l'école a choisi de taire.
          'Aucune matière n’est encore évaluée. Votre niveau paraîtra ici '
          'dès vos premières évaluations.',
          icone: Icons.insights_outlined,
        ),
      ];
    }

    final cartes = <Widget>[];
    for (final groupe in groupes.entries) {
      if (cartes.isNotEmpty) cartes.add(const SizedBox(height: 12));
      cartes.add(_GroupeNiveau(niveau: groupe.key, matieres: groupe.value));
    }
    return cartes;
  }
}

/// Une carte par palier : son titre, ce qu'il y a à en faire, ses matières.
class _GroupeNiveau extends StatelessWidget {
  const _GroupeNiveau({required this.niveau, required this.matieres});

  final NiveauMatiere niveau;
  final List<NiveauParMatiere> matieres;

  /// L'icône et la couleur du palier.
  ///
  /// `faible` prend l'ambre et une flèche qui monte, pas le rouge et un
  /// triangle : l'écran dit à l'élève où progresser, il ne le sanctionne
  /// pas. Le rouge est réservé à ce qui est déjà perdu — une absence non
  /// justifiée, une échéance dépassée.
  (IconData, AlertLevel) get _marque => switch (niveau) {
    NiveauMatiere.fort => (Icons.military_tech_rounded, AlertLevel.success),
    NiveauMatiere.moyen => (Icons.check_circle_outline, AlertLevel.info),
    NiveauMatiere.faible => (Icons.trending_up_rounded, AlertLevel.warning),
  };

  @override
  Widget build(BuildContext context) {
    final (icone, niveauAlerte) = _marque;
    final teinte = niveauAlerte.color;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icone, size: 18, color: teinte),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    niveau.titreGroupe,
                    style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w800,
                      color: AppColors.ink,
                    ),
                  ),
                ),
                Text(
                  '${matieres.length}',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    color: teinte,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              niveau.conseil,
              style: TextStyle(
                fontSize: 12,
                height: 1.35,
                color: AppColors.inkMuted,
              ),
            ),
            const SizedBox(height: 12),
            // Indexé et non `matieres.last` : deux matières de même nom
            // existent, et `NiveauParMatiere` ne redéfinit pas `==` — la
            // comparaison porterait sur l'identité et la dernière ligne
            // garderait sa marge au mauvais endroit.
            for (final (rang, matiere) in matieres.indexed)
              Padding(
                padding: EdgeInsets.only(
                  bottom: rang == matieres.length - 1 ? 0 : 10,
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            matiere.matiere,
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: AppColors.ink,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            _appoint(matiere),
                            style: TextStyle(
                              fontSize: 11.5,
                              color: AppColors.inkMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    StatusChip(
                      label: niveau.libelle,
                      level: niveauAlerte,
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  /// Le code de la matière, et sur combien de notes le palier repose.
  ///
  /// Ce nombre n'est pas une note : c'est ce qui dit à l'élève qu'un palier
  /// tenu sur une seule évaluation ne vaut pas celui qui en compte dix.
  static String _appoint(NiveauParMatiere matiere) {
    final notes = matiere.nombreNotes <= 1
        ? '1 évaluation'
        : '${matiere.nombreNotes} évaluations';
    return matiere.code == null ? notes : '${matiere.code} · $notes';
  }
}

/// Une ligne de texte posée là où une carte aurait dû être : chargement,
/// panne, ou rien à montrer.
class _Mention extends StatelessWidget {
  const _Mention(this.texte, {required this.icone});

  final String texte;
  final IconData icone;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icone, size: 18, color: AppColors.inkMuted),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                texte,
                style: TextStyle(
                  fontSize: 12.5,
                  height: 1.35,
                  color: AppColors.inkMuted,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
