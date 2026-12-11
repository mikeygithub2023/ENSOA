// Les orientations — ce que l'élève doit faire maintenant, et pourquoi.
//
// POURQUOI CE FICHIER EXISTE À PART. Un tableau de bord qui empile des
// chiffres laisse l'élève faire lui-même le travail de lecture : « 5 devoirs,
// 3 remis » ne lui dit pas que l'un des deux restants est hors délai depuis
// hier. Les orientations font cette lecture à sa place, et une seule fois.
//
// Elles vivent sans écran, sans réseau et sans Supabase, pour la même raison
// que `regles.dart` : **ce sont elles qui peuvent se tromper en silence.**
// Une orientation qui classe un devoir « à rendre » alors qu'il est remis
// envoie l'élève recomposer ce qu'il ne peut plus toucher ; une qui tait un
// hors-délai lui coûte une note. `maintenant` est un paramètre et non
// `DateTime.now()` : c'est ce qui permet de les éprouver à une date choisie.
//
// ⚠ CE QU'UNE ORIENTATION NE DOIT JAMAIS ÊTRE : un jugement sur l'élève.
// La règle de l'école est qu'il voit des **faits** — un devoir à rendre,
// une absence non justifiée, un cours déposé —, pas une appréciation de sa
// valeur. Aucune note n'entre ici, et aucune orientation ne doit dire à
// l'élève s'il travaille bien : ni « en retard », ni « insuffisant », ni
// « bon élève ». Elle dit ce qui est, et ce qu'il peut faire.
//
// ET CE N'EST PAS ICI QUE LE NIVEAU PAR MATIÈRE SE DIT. L'école a voulu, le
// 10/12/2026, que l'élève sache dans quelles matières il est fort, moyen ou
// faible. Cela vit à part, dans `niveaux_matieres.dart`, et pour deux
// raisons : le palier vient du serveur alors qu'une orientation se calcule
// ici — donc s'éprouve ici —, et surtout une orientation est **urgente** par
// nature. « Faible en topographie » ne demande pas une action aujourd'hui ;
// le ranger parmi les urgences noierait le devoir à rendre demain.

import '../../models/absence.dart';
import '../../models/cours.dart';
import 'regles.dart';

/// Le degré d'une orientation. L'écran en tire sa couleur et son rang.
///
/// L'ordre de déclaration **est** l'ordre d'affichage : urgent d'abord.
enum NiveauOrientation { urgent, attention, information, satisfaction }

/// Ce dont l'orientation parle. L'écran en tire son icône, et les épreuves
/// s'y accrochent — un libellé se reformule, un motif ne change pas de sens.
enum MotifOrientation {
  compositionOuverte,
  devoirHorsDelai,
  devoirProche,
  devoirsEnAttente,
  absencesNonJustifiees,
  nouveauxCours,
  exercicesDisponibles,
  ajour,
}

/// La rubrique vers laquelle l'orientation mène, quand il y a quelque part
/// à aller. Nulle quand il n'y a rien à ouvrir.
enum RubriqueEleve { accueil, cours, exercices, devoirs, situation }

/// Une orientation : un fait, ce qu'il implique, et où agir.
///
/// Le nom porte le suffixe `Eleve` parce que `Orientation` est déjà pris par
/// Flutter — l'orientation du téléphone. Un homonyme dans un fichier qui
/// importe `material.dart` donnerait une erreur à la ligne la plus éloignée
/// du problème.
class OrientationEleve {
  const OrientationEleve({
    required this.motif,
    required this.niveau,
    required this.titre,
    required this.detail,
    this.mene,
  });

  final MotifOrientation motif;
  final NiveauOrientation niveau;

  /// Le fait, en une ligne, et au présent.
  final String titre;

  /// Ce qu'il y a à faire. Jamais un reproche.
  final String detail;

  /// Où l'élève doit aller. Nulle quand l'orientation ne mène nulle part —
  /// une régularisation se demande au bureau, pas dans l'application.
  final RubriqueEleve? mene;
}

/// Le nombre d'orientations montrées au plus.
///
/// Au-delà, la liste cesse d'orienter : tout est également important, donc
/// rien ne l'est. Les motifs sont rangés par niveau, donc ce qui tombe est
/// toujours le moins pressant.
const int maxOrientations = 4;

/// Le délai au-delà duquel une échéance n'est plus « proche ».
const int joursEcheanceProche = 3;

/// L'âge au-delà duquel un cours n'est plus « nouveau ».
const int joursDepotRecent = 7;

/// Lit la situation de l'élève et en tire ce qu'il a à faire.
///
/// `maintenant` sert à comparer les échéances. Les heures sont écrasées : une
/// échéance au 5 décembre vaut jusqu'au bout de la journée du 5, parce que
/// c'est ainsi qu'un élève lit « à rendre le 5 ».
List<OrientationEleve> orientationsDeLeleve({
  required Iterable<Cours> ressources,
  required Iterable<MaComposition> compositions,
  required Iterable<Absence> absences,
  required DateTime maintenant,
}) {
  final jour = DateTime(maintenant.year, maintenant.month, maintenant.day);

  final devoirs = ressources
      .where((r) => r.type == TypeRessource.devoir)
      .toList();
  final cours = ressources.where((r) => r.type == TypeRessource.cours).toList();
  final exercices = ressources
      .where((r) => r.type == TypeRessource.exercice)
      .toList();

  final parDevoir = {for (final c in compositions) c.devoirId: c};
  final piles = repartirDevoirs(
    devoirs,
    compositions,
    identifiant: (d) => d.id,
  );
  final aRendre = piles.aRendre;

  // Une composition ouverte et non remise : le chronomètre court côté
  // serveur, et l'élève ne le sait peut-être pas — il a fermé l'application.
  //
  // On part de `aRendre`, et c'est ce qui rend le second test inutile :
  // `repartirDevoirs` a déjà écarté tout ce qui est remis — c'est son
  // contrat, et `test/espace_eleve_test.dart` le tient. Y rajouter
  // `!remise` donnait une condition qu'aucune épreuve ne pouvait distinguer,
  // donc une condition que personne ne saurait corriger si elle devenait
  // fausse.
  final ouvertes = aRendre.where((d) => parDevoir.containsKey(d.id)).toList();

  final horsDelai = aRendre.where((d) {
    final remise = d.dateRemise;
    return remise != null &&
        DateTime(remise.year, remise.month, remise.day).isBefore(jour);
  }).toList();

  final proches = aRendre.where((d) {
    final remise = d.dateRemise;
    if (remise == null) return false;
    final echeance = DateTime(remise.year, remise.month, remise.day);
    if (echeance.isBefore(jour)) return false;
    return echeance.difference(jour).inDays <= joursEcheanceProche;
  }).toList()..sort((a, b) => a.dateRemise!.compareTo(b.dateRemise!));

  // Ce qui reste : ni ouvert, ni hors délai, ni proche.
  final deja = {
    ...ouvertes.map((d) => d.id),
    ...horsDelai.map((d) => d.id),
    ...proches.map((d) => d.id),
  };
  final enAttente = aRendre.where((d) => !deja.contains(d.id)).toList();

  final nonJustifiees = absences.where((a) => !a.justifiee).length;

  final recents = cours
      .where(
        (c) => jour.difference(_jourDe(c.createdAt)).inDays <= joursDepotRecent,
      )
      .length;

  final trouvees = <OrientationEleve>[];

  if (ouvertes.isNotEmpty) {
    trouvees.add(
      OrientationEleve(
        motif: MotifOrientation.compositionOuverte,
        niveau: NiveauOrientation.urgent,
        titre: _pluriel(
          ouvertes.length,
          'Une composition est ouverte',
          '${ouvertes.length} compositions sont ouvertes',
        ),
        detail:
            'Le temps court déjà côté serveur. Reprenez et remettez votre '
            'copie : fermer l’application ne l’arrête pas.',
        mene: RubriqueEleve.devoirs,
      ),
    );
  }

  if (horsDelai.isNotEmpty) {
    trouvees.add(
      OrientationEleve(
        motif: MotifOrientation.devoirHorsDelai,
        niveau: NiveauOrientation.urgent,
        titre: _pluriel(
          horsDelai.length,
          'Un devoir a dépassé son échéance',
          '${horsDelai.length} devoirs ont dépassé leur échéance',
        ),
        detail:
            'La date de remise est passée. Composez tout de même, puis '
            'signalez-le à votre instructeur.',
        mene: RubriqueEleve.devoirs,
      ),
    );
  }

  if (proches.isNotEmpty) {
    final premier = proches.first.dateRemise!;
    final reste = DateTime(
      premier.year,
      premier.month,
      premier.day,
    ).difference(jour).inDays;
    trouvees.add(
      OrientationEleve(
        motif: MotifOrientation.devoirProche,
        niveau: NiveauOrientation.attention,
        titre: _pluriel(
          proches.length,
          'Un devoir est à rendre bientôt',
          '${proches.length} devoirs sont à rendre bientôt',
        ),
        detail: switch (reste) {
          0 =>
            'Le plus proche est à rendre aujourd’hui : « ${proches.first.titre} ».',
          1 =>
            'Le plus proche est à rendre demain : « ${proches.first.titre} ».',
          _ =>
            'Le plus proche est à rendre dans $reste jours : '
                '« ${proches.first.titre} ».',
        },
        mene: RubriqueEleve.devoirs,
      ),
    );
  }

  if (nonJustifiees > 0) {
    trouvees.add(
      OrientationEleve(
        motif: MotifOrientation.absencesNonJustifiees,
        niveau: NiveauOrientation.attention,
        titre: _pluriel(
          nonJustifiees,
          'Une absence reste non justifiée',
          '$nonJustifiees absences restent non justifiées',
        ),
        detail:
            'Portez votre justificatif au bureau de la scolarité : lui seul '
            'peut la régulariser.',
        // Rien à ouvrir : la régularisation se fait au bureau. La rubrique
        // « Ma situation » montre tout de même le détail des dates.
        mene: RubriqueEleve.situation,
      ),
    );
  }

  if (enAttente.isNotEmpty) {
    trouvees.add(
      OrientationEleve(
        motif: MotifOrientation.devoirsEnAttente,
        niveau: NiveauOrientation.information,
        titre: _pluriel(
          enAttente.length,
          'Un devoir vous attend',
          '${enAttente.length} devoirs vous attendent',
        ),
        detail: 'Sans échéance rapprochée. Prenez-les quand vous êtes prêt.',
        mene: RubriqueEleve.devoirs,
      ),
    );
  }

  if (recents > 0) {
    trouvees.add(
      OrientationEleve(
        motif: MotifOrientation.nouveauxCours,
        niveau: NiveauOrientation.information,
        titre: _pluriel(
          recents,
          'Un cours a été déposé cette semaine',
          '$recents cours ont été déposés cette semaine',
        ),
        // Le document se LIT dans l'application ; il ne se range pas dans
        // le téléphone. La même promesse fausse traînait sur l'écran des
        // cours — corrigée là aussi.
        detail:
            "Ouvrez le document pendant que vous avez du réseau : il "
            "n'est pas conservé dans l'appareil.",
        mene: RubriqueEleve.cours,
      ),
    );
  }

  if (exercices.isNotEmpty) {
    trouvees.add(
      OrientationEleve(
        motif: MotifOrientation.exercicesDisponibles,
        niveau: NiveauOrientation.information,
        titre: _pluriel(
          exercices.length,
          'Un exercice d’application est disponible',
          '${exercices.length} exercices d’application sont disponibles',
        ),
        detail: 'Ils suivent les leçons de votre phase. Ils ne sont pas notés.',
        mene: RubriqueEleve.exercices,
      ),
    );
  }

  // Rien à signaler : on le dit, plutôt que de laisser un blanc. Un blanc se
  // lit comme une panne.
  if (trouvees.isEmpty) {
    return const [
      OrientationEleve(
        motif: MotifOrientation.ajour,
        niveau: NiveauOrientation.satisfaction,
        titre: 'Vous êtes à jour',
        detail:
            'Aucun devoir à rendre, aucune absence à régulariser. Les '
            'nouveautés de votre phase paraîtront ici.',
      ),
    ];
  }

  trouvees.sort((a, b) => a.niveau.index.compareTo(b.niveau.index));
  return trouvees.take(maxOrientations).toList();
}

DateTime _jourDe(DateTime quand) =>
    DateTime(quand.year, quand.month, quand.day);

String _pluriel(int combien, String un, String plusieurs) =>
    combien <= 1 ? un : plusieurs;

/// L'avancement de l'élève, en faits dénombrables.
///
/// Rassemblé ici plutôt que calculé dans l'écran : les mêmes nombres servent
/// au bandeau, aux cartes et aux barres, et trois calculs séparés finissent
/// par diverger d'un écran à l'autre.
class AvancementEleve {
  const AvancementEleve({
    required this.cours,
    required this.exercices,
    required this.devoirs,
    required this.devoirsRemis,
    required this.devoirsEnCours,
    required this.documents,
    required this.absences,
    required this.absencesNonJustifiees,
    required this.permissions,
  });

  final int cours;
  final int exercices;
  final int devoirs;
  final int devoirsRemis;

  /// Ouverts et non remis : le chronomètre court.
  final int devoirsEnCours;

  /// Les cours et exercices qui portent un document téléchargeable.
  final int documents;

  final int absences;
  final int absencesNonJustifiees;
  final int permissions;

  int get devoirsARendre => devoirs - devoirsRemis;

  /// La part des devoirs remis, de 0 à 1. Nulle quand il n'y a pas de devoir
  /// — une barre à 0 % laisserait croire qu'il en reste.
  double? get partRemise => devoirs == 0 ? null : devoirsRemis / devoirs;

  int get ressources => cours + exercices;
}

AvancementEleve avancementDeLeleve({
  required Iterable<Cours> ressources,
  required Iterable<MaComposition> compositions,
  required Iterable<Absence> absences,
  required int permissions,
}) {
  final devoirs = ressources.where((r) => r.type == TypeRessource.devoir);
  final remises = {
    for (final c in compositions)
      if (c.remise) c.devoirId,
  };
  final ouvertes = {
    for (final c in compositions)
      if (!c.remise) c.devoirId,
  };
  final listeAbsences = absences.toList();

  return AvancementEleve(
    cours: ressources.where((r) => r.type == TypeRessource.cours).length,
    exercices: ressources.where((r) => r.type == TypeRessource.exercice).length,
    devoirs: devoirs.length,
    devoirsRemis: devoirs.where((d) => remises.contains(d.id)).length,
    devoirsEnCours: devoirs.where((d) => ouvertes.contains(d.id)).length,
    documents: ressources
        .where((r) => r.type != TypeRessource.devoir && r.aUnDocument)
        .length,
    absences: listeAbsences.length,
    absencesNonJustifiees: listeAbsences.where((a) => !a.justifiee).length,
    permissions: permissions,
  );
}
