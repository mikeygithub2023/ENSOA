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
// une courbe qui ne passe QUE PAR TROIS HAUTEURS — faible, moyen, haut.
//
// **CE QUI EST INTERDIT, C'EST LA HAUTEUR DES POINTS, PAS LA FORME DU TRAIT.**
// Une hauteur qui croît avec la moyenne s'inverse : ce serait rendre la note.
// Les points restent donc à 1, 2 ou 3, toujours. Le trait qui les relie, lui,
// peut être courbe : ce qu'il dessine entre deux points est une interpolation
// calculée par la bibliothèque à partir des deux extrémités, et elle ne porte
// aucune information que ces extrémités ne donnent déjà. Le 11/12/2026,
// l'école a demandé un tracé courbe plutôt qu'un escalier.
// Voir `evolution_niveau.dart`.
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
import '../../models/cours.dart';
import '../../models/division.dart';
import '../../models/permission.dart';
import '../../shared/widgets/common.dart';
import '../../shared/widgets/ligne_cartes.dart';
import '../apprenants/providers/absences_providers.dart';
import '../apprenants/providers/permissions_providers.dart';
import '../cours/providers/cours_providers.dart';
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
    final divisionsAsync = ref.watch(divisionsProvider);

    // Les cours et les compositions font le fond du tableau : sans eux, il n'y
    // a rien à montrer. L'assiduité, elle, se contente d'arriver en retard —
    // les cartes se remplissent quand elle arrive, sans vider l'écran.
    //
    // L'IDENTITÉ, ELLE, ENTRE PAR LA PORTE. Les divisions attendent ici
    // depuis le 11/12/2026 : l'écran se dessinait sans elles, puis une
    // pastille SORTAIT quelques dixièmes plus tard et poussait tout ce qui
    // suit. Ce n'est pas un détail d'affichage — un écran qui bouge sous le
    // doigt fait rater la ligne qu'on visait. C'est une liste de référence,
    // courte et presque toujours déjà en cache : l'attendre ne coûte rien,
    // et l'en-tête paraît entier du premier coup.
    //
    // `classesListProvider` attendait ici aussi, pour la pastille de phase.
    // La pastille est partie le même jour, et l'attente avec elle.
    //
    // Si vous ajoutez une pastille à l'en-tête, ajoutez son fournisseur ici.
    if (ressourcesAsync.isLoading ||
        compositionsAsync.isLoading ||
        divisionsAsync.isLoading) {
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
        _Entete(apprenant: apprenant),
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

/// La carte de contraste du tableau de bord : qui est l'élève, et rien de plus.
///
/// Sombre, pour qu'elle serve d'ancre en haut de l'écran et qu'on reconnaisse
/// l'application d'un coup d'œil.
///
/// CE QU'ELLE PORTAIT ET QUE L'ÉCOLE A RETIRÉ le 11/12/2026 : l'anneau des
/// devoirs remis, qui écrivait une part en pourcentage, et la phrase
/// « N copie(s) remise(s) sur M … la correction revient à vos instructeurs ».
///
/// LA PASTILLE DE PHASE est partie le 11/12/2026 elle aussi — c'est la
/// fameuse « FCB ». L'élève sait dans quelle phase il est ; la lui répéter
/// en tête de chaque ouverture ne lui apprenait rien. Avec elle est parti le
/// besoin de `classesListProvider` dans cet écran.
///
/// Les deux premiers disaient la même chose que « Mes statistiques » plus bas, en
/// plus gros et plus tôt. Surtout, un pourcentage en tête d'écran se lit
/// comme une note : c'est le premier chiffre que l'œil rencontre, sur fond
/// sombre, à côté du nom de l'élève. Qu'il compte des copies et non des
/// points ne se voit qu'en lisant la légende — et personne ne lit la
/// légende. **N'y remettez pas de pourcentage.**
class _Entete extends ConsumerWidget {
  const _Entete({required this.apprenant});

  final Apprenant apprenant;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final divisions = ref.watch(divisionsProvider).value ?? const <Division>[];
    final division = divisions
        .where((d) => d.id == apprenant.divisionId)
        .firstOrNull;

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
              if (division != null) _Puce(division.nom),
            ],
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
/// ⚠ LA COURBE NE PASSE QUE PAR TROIS HAUTEURS : faible, moyen, haut. Ce
/// n'est pas un choix d'esthétique. Une hauteur qui suivrait la moyenne se
/// laisserait inverser, et ce serait rendre la note que l'école a décidé de
/// taire. La FORME du trait, elle, est libre — voir `_TraceNiveau`. Voir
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

    // LA COURBE GÉNÉRALE A QUITTÉ L'ÉCRAN le 11/12/2026. Elle moyennait
    // toutes les matières, donc elle ne bougeait presque jamais : sur
    // quarante contrôles elle ne changeait de palier qu'une fois, au tout
    // premier point. Une ligne plate posée au-dessus de cinq courbes
    // vivantes se lit comme une panne, et elle occupait le premier écran.
    //
    // Son sens n'est pas perdu, il est dit en MOTS : c'est l'appoint du
    // titre de section, que `resumeDeLevolution` tire encore de la courbe
    // générale. Le serveur continue de la rendre — c'est ici, et nulle part
    // ailleurs, qu'on l'écarte de l'affichage.
    final matieres = courbesParMatiere(courbes);
    if (matieres.isEmpty) {
      return const [
        _Mention(
          'Votre avancement paraîtra ici dès vos premières évaluations. Il '
          'montre si votre niveau monte, jamais un chiffre.',
          icone: Icons.show_chart_rounded,
        ),
      ];
    }

    return [
      for (final (rang, courbe) in matieres.indexed) ...[
        if (rang > 0) const SizedBox(height: 12),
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
                Icon(Icons.subject_rounded, size: 18, color: teinte),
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
                height: 132,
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

/// Le tracé lui-même : une échelle qui ne bouge pas, et une courbe qui
/// coulisse sous elle.
///
/// ⚠ QUATRE RÈGLES QU'IL NE FAUT PAS DÉFAIRE :
///
///  1. Les `FlSpot` prennent `point.hauteur`, qui ne vaut que 1, 2 ou 3.
///     **Ne les faites jamais porter la moyenne elle-même**, ni rien qui en
///     dépende de façon continue : une hauteur continue se lit à l'envers et
///     rend la note. Le trait entre deux points peut être courbe sans rien
///     livrer — c'est la bibliothèque qui l'interpole à partir des deux
///     extrémités — mais `preventCurveOverShooting` doit rester à `true` :
///     sans lui, une Bézier dépasse les bornes et dessine une quatrième
///     hauteur qui n'existe nulle part.
///  2. L'échelle verticale est **étiquetée en mots**, jamais en chiffres.
///     « 2 » se prend pour une note ; « Moyen » ne se prend pour rien
///     d'autre. Et depuis le 11/12/2026 elle est tenue **hors du
///     défilement**, dans `_EchelleNiveau` : fl_chart sait écrire ses propres
///     étiquettes de gauche, mais elles vivent DANS le graphe — au premier
///     glissement elles partiraient avec lui et l'élève perdrait la clé de
///     lecture au moment même où il en a besoin.
///  3. L'axe horizontal porte le RANG du contrôle, pas sa date. Deux
///     contrôles du même jour occupent deux abscisses ; à l'échelle des
///     jours la courbe se replierait sur elle-même.
///  4. `_pointsVisibles` fixe la fenêtre à NEUF contrôles. Au-delà, le graphe
///     s'étend et coulisse — **il ne se comprime pas**. Quarante points
///     écrasés dans la largeur d'un téléphone ne font plus une courbe, ils
///     font une frange : les marches se touchent et le sens disparaît.
class _TraceNiveau extends StatelessWidget {
  const _TraceNiveau({required this.points, required this.teinte});

  final List<PointNiveau> points;
  final Color teinte;

  /// Combien de contrôles tiennent à l'écran d'un seul coup.
  static const _pointsVisibles = 9;

  /// Les bornes verticales. `_EchelleNiveau` s'en sert aussi : les trois mots
  /// doivent tomber en face des trois lignes de la grille, et ils n'y
  /// tombent que s'ils sont calculés avec les mêmes nombres.
  static const _minY = 0.55;
  static const _maxY = 3.45;
  static const _etiquettes = {1: 'Faible', 2: 'Moyen', 3: 'Haut'};

  /// Ce que l'échelle prend à gauche, et ce que les rangs prennent en bas.
  /// `_hauteurAbscisses` doit valoir le `reservedSize` des abscisses : c'est
  /// la bande où le graphe ne dessine pas, et où l'échelle ne doit donc pas
  /// descendre.
  static const _largeurEchelle = 54.0;
  static const _hauteurAbscisses = 22.0;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        const SizedBox(width: _largeurEchelle, child: _EchelleNiveau()),
        Expanded(
          child: LayoutBuilder(
            builder: (context, contraintes) {
              final graphe = _graphe(contraintes.maxWidth);
              if (points.length <= _pointsVisibles) return graphe;
              return SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                // La vue s'ouvre sur les DERNIERS contrôles. L'élève veut
                // savoir où il en est, pas où il en était il y a deux mois ;
                // il fait coulisser vers la droite pour remonter le temps.
                reverse: true,
                child: graphe,
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _graphe(double largeurVisible) {
    // Neuf points occupent HUIT intervalles : c'est ce rapport-là, et pas
    // le rapport des effectifs, qui fait tenir exactement neuf contrôles
    // dans la largeur disponible.
    final largeur = points.length <= _pointsVisibles
        ? largeurVisible
        : largeurVisible * (points.length - 1) / (_pointsVisibles - 1);

    return SizedBox(
      width: largeur,
      child: LineChart(
        LineChartData(
          minY: _minY,
          maxY: _maxY,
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
            // Les mots de l'échelle sont dessinés dehors, par
            // `_EchelleNiveau`, pour qu'ils ne coulissent pas.
            leftTitles: const AxisTitles(),
            bottomTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                interval: 1,
                reservedSize: _hauteurAbscisses,
                getTitlesWidget: (valeur, meta) {
                  if (valeur != valeur.roundToDouble()) {
                    return const SizedBox.shrink();
                  }
                  return Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      '${valeur.round()}',
                      style: TextStyle(fontSize: 10, color: AppColors.inkMuted),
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
              isStepLineChart: false,
              isCurved: true,
              curveSmoothness: 0.22,
              preventCurveOverShooting: true,
              barWidth: 2.5,
              color: teinte,
              // Les pastilles étaient masquées au-delà de douze contrôles,
              // parce qu'elles se touchaient. La fenêtre de neuf points a
              // réglé la cause : l'écartement ne dépend plus du nombre de
              // contrôles, donc elles peuvent revenir toutes.
              dotData: FlDotData(
                show: true,
                getDotPainter: (spot, part, barre, index) => FlDotCirclePainter(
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
      ),
    );
  }
}

/// L'échelle verticale, à côté du graphe et non dedans.
///
/// Trois mots, posés en face des trois lignes de la grille. Les hauteurs sont
/// calculées avec les bornes de `_TraceNiveau` : une valeur `v` tombe à la
/// fraction `(maxY - v) / (maxY - minY)` de la zone de tracé. Si vous touchez
/// `_minY` ou `_maxY`, ceci suit tout seul — mais si vous ajoutez des
/// étiquettes d'axe au graphe, l'échelle se décalera : c'est la place qu'elles
/// prendraient qui compte.
class _EchelleNiveau extends StatelessWidget {
  const _EchelleNiveau();

  /// La moitié d'une ligne de 10 pixels, pour centrer le mot sur sa ligne.
  static const _demiLigne = 7.0;

  @override
  Widget build(BuildContext context) {
    const amplitude = _TraceNiveau._maxY - _TraceNiveau._minY;

    return Column(
      children: [
        Expanded(
          child: LayoutBuilder(
            builder: (context, contraintes) {
              final hauteur = contraintes.maxHeight;
              return Stack(
                children: [
                  for (final etiquette in _TraceNiveau._etiquettes.entries)
                    Positioned(
                      right: 6,
                      top:
                          hauteur *
                              (_TraceNiveau._maxY - etiquette.key) /
                              amplitude -
                          _demiLigne,
                      child: Text(
                        etiquette.value,
                        style: TextStyle(
                          fontSize: 10,
                          color: AppColors.inkMuted,
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
        ),
        // La bande que le graphe réserve aux rangs. Sans elle, l'échelle
        // s'étirerait plus bas que la zone de tracé et les trois mots
        // glisseraient sous leurs lignes.
        const SizedBox(height: _TraceNiveau._hauteurAbscisses),
      ],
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
                    StatusChip(label: niveau.libelle, level: niveauAlerte),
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
