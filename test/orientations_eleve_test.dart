// Les orientations de l'élève, éprouvées à une date choisie.
//
// POURQUOI CES ÉPREUVES EXISTENT. Le tableau de bord de l'élève ne se
// contente pas d'afficher ce que le serveur lui donne : il le **lit** et en
// tire ce que l'élève doit faire. Cette lecture peut se tromper en silence,
// et chaque erreur a un coût réel :
//
//  - un devoir remis classé « à rendre » envoie l'élève recomposer ce que le
//    serveur refusera — il croira à une panne ;
//  - un hors-délai passé sous silence lui coûte une note ;
//  - une composition ouverte non signalée laisse courir un chronomètre que
//    l'élève croit arrêté parce qu'il a fermé l'application.
//
// Rien de tout cela ne se verrait à la relecture : les trois cas dépendent de
// la date du jour, et la date du jour est toujours « aujourd'hui » quand on
// relit. C'est pour cela que `maintenant` est un paramètre, et c'est ce que
// ces épreuves exercent.
//
// CE QU'ELLES NE SONT PAS. Une épreuve d'affichage. Elles ne regardent aucun
// widget : elles vérifient les motifs et leurs niveaux, pas les couleurs.
//
// LA RÈGLE QU'ELLES GARDENT AUSSI : **aucune note, nulle part.** La dernière
// épreuve du fichier relit le texte de chaque orientation produite et refuse
// un vocabulaire de jugement. Elle est volontairement grossière — une liste
// de mots —, parce qu'une règle d'école se perd en six mois et qu'un mot
// interdit est plus facile à discuter qu'un écran qu'on n'ouvre plus.

import 'package:flutter_test/flutter_test.dart';

import 'package:sig_ensoa/modules/scolarite/features/mon_espace/orientations.dart';
import 'package:sig_ensoa/modules/scolarite/features/mon_espace/regles.dart';
import 'package:sig_ensoa/modules/scolarite/models/absence.dart';
import 'package:sig_ensoa/modules/scolarite/models/cours.dart';

/// Le jour de référence de toutes les épreuves. Un mercredi quelconque.
final leJour = DateTime(2026, 12, 2, 10, 30);

Cours _ressource(
  String id,
  TypeRessource type, {
  DateTime? remise,
  DateTime? depot,
  bool document = false,
}) => Cours(
  id: id,
  divisionId: 'div',
  classeId: 'phase',
  type: type,
  titre: 'Sujet $id',
  createdAt: depot ?? DateTime(2026, 1, 1),
  dateRemise: remise,
  fichierPath: document ? 'cours/$id.pdf' : null,
);

Absence _absence(String id, {required bool justifiee}) => Absence(
  id: id,
  apprenantId: 'eleve',
  divisionId: 'div',
  classeId: 'phase',
  dateDebut: DateTime(2026, 11, 20),
  justifiee: justifiee,
);

List<OrientationEleve> orienter({
  List<Cours> ressources = const [],
  List<MaComposition> compositions = const [],
  List<Absence> absences = const [],
  DateTime? maintenant,
}) {
  // `absences` est reçu et VOLONTAIREMENT pas transmis : depuis le
  // 11/12/2026 la rubrique ne parle que des devoirs, et le garder ici permet
  // aux épreuves d'écrire « même avec une absence non justifiée, rien ne
  // paraît ». Le jour où quelqu'un le rebranchera, elles tomberont.
  return orientationsDeLeleve(
    ressources: ressources,
    compositions: compositions,
    maintenant: maintenant ?? leJour,
  );
}

Set<MotifOrientation> motifs(List<OrientationEleve> liste) =>
    liste.map((o) => o.motif).toSet();

void main() {
  group('ce qui presse', () {
    test('une composition ouverte et non remise est urgente', () {
      final trouve = orienter(
        ressources: [_ressource('d1', TypeRessource.devoir)],
        compositions: const [MaComposition(devoirId: 'd1')],
      );
      expect(motifs(trouve), contains(MotifOrientation.compositionOuverte));
      expect(
        trouve.first.niveau,
        NiveauOrientation.urgent,
        reason:
            'Le chronomètre court côté serveur. Si cette orientation descend '
            'd’un rang, elle tombe sous les quatre affichées le jour où '
            'l’élève a aussi des absences et des cours récents.',
      );
    });

    test('un devoir dont l’échéance est passée est urgent', () {
      final trouve = orienter(
        ressources: [
          _ressource(
            'd1',
            TypeRessource.devoir,
            remise: DateTime(2026, 12, 1),
          ),
        ],
      );
      expect(motifs(trouve), contains(MotifOrientation.devoirHorsDelai));
    });

    test('une échéance le jour même n’est PAS hors délai', () {
      final trouve = orienter(
        ressources: [
          _ressource(
            'd1',
            TypeRessource.devoir,
            remise: DateTime(2026, 12, 2),
          ),
        ],
      );
      expect(
        motifs(trouve),
        isNot(contains(MotifOrientation.devoirHorsDelai)),
        reason:
            '« À rendre le 2 » vaut jusqu’au bout de la journée du 2. Comparer '
            'des DateTime complets ferait basculer le devoir dès 00 h 01.',
      );
      expect(motifs(trouve), contains(MotifOrientation.devoirProche));
      expect(trouve.first.detail, contains('aujourd’hui'));
    });

    test('une échéance demain se dit « demain »', () {
      final trouve = orienter(
        ressources: [
          _ressource(
            'd1',
            TypeRessource.devoir,
            remise: DateTime(2026, 12, 3),
          ),
        ],
      );
      expect(trouve.first.detail, contains('demain'));
    });

    test('une échéance lointaine n’est pas « bientôt »', () {
      final trouve = orienter(
        ressources: [
          _ressource(
            'd1',
            TypeRessource.devoir,
            remise: DateTime(2026, 12, 25),
          ),
        ],
      );
      expect(motifs(trouve), isNot(contains(MotifOrientation.devoirProche)));
      expect(motifs(trouve), contains(MotifOrientation.devoirsEnAttente));
    });
  });

  group('ce qui est remis ne revient pas', () {
    test('un devoir remis ne paraît dans aucune orientation de devoir', () {
      final trouve = orienter(
        ressources: [
          _ressource(
            'd1',
            TypeRessource.devoir,
            remise: DateTime(2026, 11, 1),
          ),
        ],
        compositions: [
          MaComposition(devoirId: 'd1', remisLe: DateTime(2026, 10, 30)),
        ],
      );
      expect(
        motifs(trouve).intersection({
          MotifOrientation.compositionOuverte,
          MotifOrientation.devoirHorsDelai,
          MotifOrientation.devoirProche,
          MotifOrientation.devoirsEnAttente,
        }),
        isEmpty,
        reason:
            'C’est le défaut le plus trompeur possible : l’élève est envoyé '
            'recomposer ce que le serveur refusera, et il croira à une panne.',
      );
    });

    test('tout remis, rien d’autre : on le dit', () {
      final trouve = orienter(
        ressources: [
          _ressource('d1', TypeRessource.devoir),
        ],
        compositions: [
          MaComposition(devoirId: 'd1', remisLe: DateTime(2026, 11, 30)),
        ],
      );
      expect(trouve, hasLength(1));
      expect(trouve.first.motif, MotifOrientation.ajour);
      expect(trouve.first.niveau, NiveauOrientation.satisfaction);
    });

    test('une liste vide n’arrive jamais à l’écran', () {
      expect(
        orienter(),
        isNotEmpty,
        reason:
            'Un blanc se lit comme une panne. Il doit toujours rester au '
            'moins « Aucun devoir à rendre ».',
      );
    });
  });

  group('la rubrique ne parle que des devoirs', () {
    // Décision de l'école du 11/12/2026. « À faire maintenant » mêlait les
    // devoirs aux absences, aux cours déposés et aux exercices : l'élève y
    // cherchait ce qu'il devait RENDRE au milieu de ce qu'il pouvait LIRE.
    //
    // Ce qui en est sorti n'est pas perdu — les absences restent dans
    // « Mes statistiques » et « Ma situation », les cours et exercices ont
    // leur rubrique — mais plus rien de cela ne doit remonter ici.

    test('une absence non justifiée n’y paraît pas', () {
      final trouve = orienter(absences: [_absence('a1', justifiee: false)]);
      expect(motifs(trouve), {MotifOrientation.ajour});
    });

    test('un cours déposé cette semaine n’y paraît pas', () {
      final trouve = orienter(
        ressources: [
          _ressource('c1', TypeRessource.cours, depot: DateTime(2026, 11, 29)),
        ],
      );
      expect(motifs(trouve), {MotifOrientation.ajour});
    });

    test('un exercice disponible n’y paraît pas', () {
      final trouve = orienter(
        ressources: [_ressource('e1', TypeRessource.exercice)],
      );
      expect(motifs(trouve), {MotifOrientation.ajour});
    });

    test('un devoir, lui, y paraît toujours', () {
      final trouve = orienter(
        ressources: [
          _ressource('d1', TypeRessource.devoir, remise: DateTime(2026, 12, 1)),
        ],
      );
      expect(motifs(trouve), isNot(contains(MotifOrientation.ajour)));
    });

    test('l’énuméré lui-même ne porte que des devoirs', () {
      // Cette épreuve tombe dès qu'un motif s'ajoute. C'est son travail :
      // elle force à se demander si le nouveau venu se REND, ou s'il se lit
      // ailleurs.
      expect(MotifOrientation.values, [
        MotifOrientation.compositionOuverte,
        MotifOrientation.devoirHorsDelai,
        MotifOrientation.devoirProche,
        MotifOrientation.devoirsEnAttente,
        MotifOrientation.ajour,
      ]);
    });
  });

  group('la liste reste lisible', () {
    test('jamais plus de quatre orientations', () {
      final trouve = orienter(
        ressources: [
          _ressource('d0', TypeRessource.devoir),
          _ressource('d1', TypeRessource.devoir, remise: DateTime(2026, 11, 1)),
          _ressource('d2', TypeRessource.devoir, remise: DateTime(2026, 12, 3)),
          _ressource('d3', TypeRessource.devoir, remise: DateTime(2027, 1, 20)),
          _ressource('c1', TypeRessource.cours, depot: DateTime(2026, 12, 1)),
          _ressource('e1', TypeRessource.exercice),
        ],
        compositions: const [MaComposition(devoirId: 'd0')],
        absences: [_absence('a1', justifiee: false)],
      );
      expect(trouve.length, lessThanOrEqualTo(maxOrientations));
    });

    test('l’urgent passe devant, et dans cet ordre', () {
      final trouve = orienter(
        ressources: [
          _ressource('d0', TypeRessource.devoir),
          _ressource('d1', TypeRessource.devoir, remise: DateTime(2026, 12, 3)),
          _ressource('e1', TypeRessource.exercice),
        ],
        compositions: const [MaComposition(devoirId: 'd0')],
        absences: [_absence('a1', justifiee: false)],
      );
      final rangs = trouve.map((o) => o.niveau.index).toList();
      expect(
        rangs,
        orderedEquals(List.of(rangs)..sort()),
        reason:
            'Si l’information passe devant l’urgence, l’élève lit d’abord '
            'qu’il a des exercices, et en dernier que son chronomètre court.',
      );
      expect(trouve.first.niveau, NiveauOrientation.urgent);
    });
  });

  // La règle de l'école, tenue par une liste de mots. Grossière, et c'est
  // voulu : elle doit se discuter, pas se deviner.
  test('aucune orientation ne porte un jugement ni un chiffre de note', () {
    const interdits = [
      'moyenne',
      'note',
      'rang',
      'classement',
      'insuffisant',
      'faible',
      'mauvais',
      'bon élève',
      'en retard',
      'sur 20',
    ];

    final tous = [
      ...orienter(),
      ...orienter(
        ressources: [
          _ressource('d0', TypeRessource.devoir),
          _ressource('d1', TypeRessource.devoir, remise: DateTime(2026, 11, 1)),
          _ressource('d2', TypeRessource.devoir, remise: DateTime(2026, 12, 3)),
          _ressource('c1', TypeRessource.cours, depot: DateTime(2026, 12, 1)),
          _ressource('e1', TypeRessource.exercice),
        ],
        compositions: const [MaComposition(devoirId: 'd0')],
        absences: [_absence('a1', justifiee: false)],
      ),
      // Et les motifs que le cas précédent écarte, faute de place.
      ...orienter(
        ressources: [
          _ressource('d3', TypeRessource.devoir, remise: DateTime(2027, 1, 20)),
          _ressource('e1', TypeRessource.exercice),
        ],
      ),
    ];

    // La garde de la garde : si la fabrique cessait de produire, la boucle
    // ci-dessous passerait au vert sur rien.
    expect(
      motifs(tous).length,
      // Tous les motifs, sans exception : depuis que la rubrique ne parle
      // que des devoirs, il n'y en a plus assez pour qu'un seul échappe au
      // relecteur. Le seuil valait 7 quand ils étaient sept.
      MotifOrientation.values.length,
      reason:
          'Seuls ${motifs(tous).length} motifs sur ${MotifOrientation.values.length} '
          'sont exercés : le reste du texte n’est pas relu.',
    );

    for (final orientation in tous) {
      final texte = '${orientation.titre} ${orientation.detail}'.toLowerCase();
      for (final mot in interdits) {
        expect(
          texte.contains(mot),
          isFalse,
          reason:
              '« $mot » paraît dans une orientation : « ${orientation.titre} — '
              '${orientation.detail} ».\n'
              'La règle de l’école est que l’élève voit des faits, pas un '
              'jugement ni un chiffre tiré de ses notes. Si l’école a changé '
              'd’avis, retirez le mot de cette liste ET dites-le dans '
              'l’en-tête de orientations.dart.',
        );
      }
    }
  });

  group('l’avancement', () {
    test('compte ce qui est à disposition et ce qui est remis', () {
      final avancement = avancementDeLeleve(
        ressources: [
          _ressource('c1', TypeRessource.cours, document: true),
          _ressource('c2', TypeRessource.cours),
          _ressource('e1', TypeRessource.exercice, document: true),
          _ressource('d1', TypeRessource.devoir, document: true),
          _ressource('d2', TypeRessource.devoir),
          _ressource('d3', TypeRessource.devoir),
        ],
        compositions: [
          MaComposition(devoirId: 'd1', remisLe: DateTime(2026, 11, 30)),
          const MaComposition(devoirId: 'd2'),
        ],
        absences: [
          _absence('a1', justifiee: false),
          _absence('a2', justifiee: true),
        ],
        permissions: 3,
      );

      expect(avancement.cours, 2);
      expect(avancement.exercices, 1);
      expect(avancement.devoirs, 3);
      expect(avancement.devoirsRemis, 1);
      expect(avancement.devoirsEnCours, 1);
      expect(avancement.devoirsARendre, 2);
      expect(
        avancement.documents,
        2,
        reason:
            'Le sujet d’un devoir n’est pas un document à télécharger : il se '
            'compose dans l’application. Le compter ferait promettre à l’élève '
            'un fichier qu’aucun écran ne lui offre.',
      );
      expect(avancement.absences, 2);
      expect(avancement.absencesNonJustifiees, 1);
      expect(avancement.permissions, 3);
      expect(avancement.partRemise, closeTo(1 / 3, 0.001));
    });

    test('sans devoir, la part remise est nulle et non zéro', () {
      final avancement = avancementDeLeleve(
        ressources: [_ressource('c1', TypeRessource.cours)],
        compositions: const [],
        absences: const [],
        permissions: 0,
      );
      expect(
        avancement.partRemise,
        isNull,
        reason:
            'Une barre à 0 % laisserait croire qu’il reste des devoirs à '
            'rendre, alors qu’il n’en a jamais été demandé.',
      );
    });
  });
}
