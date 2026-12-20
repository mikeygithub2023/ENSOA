// Le niveau par matière, éprouvé sans serveur.
//
// CE QUE CES ÉPREUVES GARDENT, ET POURQUOI ELLES VALENT PLUS QUE LA MOYENNE
// DES ÉPREUVES D'AFFICHAGE. L'école a accepté, le 10/12/2026, de rompre un
// silence qu'elle tenait depuis le début : l'élève voit désormais un palier
// par matière. Ce qu'elle n'a pas accepté, c'est qu'un chiffre lui parvienne.
// Tout ce qui suit mesure cette frontière :
//
//  - une ligne dont le palier est inconnu est **écartée**, jamais rangée au
//    hasard dans un palier qui n'est pas le sien ;
//  - l'ordre du serveur — de la matière la plus forte à la plus faible — est
//    **conservé** : c'est le seul classement dont l'élève dispose ;
//  - un palier vide ne paraît pas : « Où porter votre effort » sans matière
//    se lirait comme une panne, pas comme une bonne nouvelle ;
//  - aucun libellé ne juge l'élève.
//
// Les seuils (14 et 10 sur 20) ne sont PAS éprouvés ici, et c'est voulu :
// ils vivent dans `scolarite.mon_profil_matieres()` et le téléphone ne
// reçoit pas de note à seuiller. Les redire ici aurait fait croire qu'ils
// sont tenus de deux côtés.

import 'package:flutter_test/flutter_test.dart';
import 'package:sig_ensoa/modules/scolarite/features/mon_espace/niveaux_matieres.dart';

Map<String, dynamic> ligne(
  String nom,
  String niveau, {
  String? code,
  Object? notes = 3,
}) => {
  'matiere_nom': nom,
  'matiere_code': code,
  'niveau_atteint': niveau,
  'nombre_notes': notes,
};

void main() {
  group('la lecture de ce que le serveur rend', () {
    test('les trois paliers sont reconnus', () {
      final lus = niveauxParMatiere([
        ligne('COMBAT', 'fort'),
        ligne('TOPOGRAPHIE', 'moyen'),
        ligne('Armement et Instruction sur le Tir', 'faible'),
      ]);

      expect(lus.map((m) => m.matiere), [
        'COMBAT',
        'TOPOGRAPHIE',
        'Armement et Instruction sur le Tir',
      ]);
      expect(lus.map((m) => m.niveau), [
        NiveauMatiere.fort,
        NiveauMatiere.moyen,
        NiveauMatiere.faible,
      ]);
    });

    test("l'ordre du serveur est conservé, jamais retrié par nom", () {
      // Le serveur range de la plus forte à la plus faible. Un tri
      // alphabétique mettrait COMBAT avant TOPOGRAPHIE et enlèverait à
      // l'élève la seule indication de ce qui le porte le plus.
      final lus = niveauxParMatiere([
        ligne('TOPOGRAPHIE', 'fort'),
        ligne('COMBAT', 'fort'),
      ]);

      expect(lus.map((m) => m.matiere), ['TOPOGRAPHIE', 'COMBAT']);
    });

    test('un palier inconnu est écarté, pas rangé au hasard', () {
      final lus = niveauxParMatiere([
        ligne('COMBAT', 'fort'),
        ligne('SPORT', 'excellent'),
        ligne('TOPOGRAPHIE', 'moyen'),
      ]);

      expect(lus.map((m) => m.matiere), ['COMBAT', 'TOPOGRAPHIE']);
    });

    test('une matière sans nom est écartée', () {
      final lus = niveauxParMatiere([
        ligne('', 'fort'),
        {'niveau_atteint': 'moyen', 'nombre_notes': 2},
        ligne('COMBAT', 'faible'),
      ]);

      expect(lus.map((m) => m.matiere), ['COMBAT']);
    });

    test('le code est nul quand la matière n’en porte pas', () {
      final lus = niveauxParMatiere([
        ligne('COMBAT', 'fort', code: 'CBT'),
        ligne('TOPOGRAPHIE', 'moyen', code: '   '),
        ligne('SPORT', 'faible'),
      ]);

      expect(lus.map((m) => m.code), ['CBT', null, null]);
    });

    test('le nombre de notes supporte un entier comme un décimal', () {
      final lus = niveauxParMatiere([
        ligne('COMBAT', 'fort', notes: 4),
        ligne('TOPOGRAPHIE', 'moyen', notes: 7.0),
        ligne('SPORT', 'faible', notes: null),
      ]);

      expect(lus.map((m) => m.nombreNotes), [4, 7, 0]);
    });

    test('rien ne sort de rien', () {
      expect(niveauxParMatiere(const []), isEmpty);
    });
  });

  group('le rangement par palier', () {
    test('les paliers vides ne paraissent pas', () {
      final groupes = parNiveau(
        niveauxParMatiere([ligne('COMBAT', 'fort'), ligne('SPORT', 'fort')]),
      );

      expect(groupes.keys, [NiveauMatiere.fort]);
      expect(groupes[NiveauMatiere.fort]!.length, 2);
    });

    test('les paliers sortent dans l’ordre de l’énumération', () {
      // Même si le serveur les rendait à l'envers : le fort d'abord, ce qui
      // reste à faire ensuite.
      final groupes = parNiveau(
        niveauxParMatiere([
          ligne('SPORT', 'faible'),
          ligne('TOPOGRAPHIE', 'moyen'),
          ligne('COMBAT', 'fort'),
        ]),
      );

      expect(groupes.keys, [
        NiveauMatiere.fort,
        NiveauMatiere.moyen,
        NiveauMatiere.faible,
      ]);
    });

    test('dans un palier, l’ordre d’arrivée tient', () {
      final groupes = parNiveau(
        niveauxParMatiere([
          ligne('TOPOGRAPHIE', 'moyen'),
          ligne('COMBAT', 'fort'),
          ligne('SPORT', 'moyen'),
        ]),
      );

      expect(groupes[NiveauMatiere.moyen]!.map((m) => m.matiere), [
        'TOPOGRAPHIE',
        'SPORT',
      ]);
    });
  });

  group('le résumé d’une ligne', () {
    test('il ne nomme que les paliers qui existent', () {
      final resume = resumeDesNiveaux(
        niveauxParMatiere([
          ligne('COMBAT', 'fort'),
          ligne('SPORT', 'fort'),
          ligne('TOPOGRAPHIE', 'faible'),
        ]),
      );

      expect(resume, '2 points forts · 1 à renforcer');
    });

    test('le singulier se dit au singulier', () {
      final resume = resumeDesNiveaux(
        niveauxParMatiere([ligne('COMBAT', 'fort')]),
      );

      expect(resume, '1 point fort');
    });

    test('sans matière évaluée, il n’y a rien à résumer', () {
      expect(resumeDesNiveaux(const []), isNull);
    });
  });

  group('les libellés montrés à l’élève', () {
    // La règle de l'école : l'écran dit où porter l'effort, il ne dit pas ce
    // que l'élève vaut. Ces mots-là sont donc interdits, et une épreuve vaut
    // mieux qu'une consigne en commentaire.
    test('aucun libellé ne juge l’élève', () {
      const interdits = [
        'nul',
        'insuffisant',
        'médiocre',
        'mauvais',
        'faible',
        'cancre',
        'paresseux',
      ];

      for (final niveau in NiveauMatiere.values) {
        final textes = [
          niveau.libelle,
          niveau.titreGroupe,
          niveau.conseil,
        ].join(' ').toLowerCase();

        for (final mot in interdits) {
          expect(
            textes.contains(mot),
            isFalse,
            reason:
                'Le palier ${niveau.name} écrit « $mot » à l’élève. '
                'L’écran dit ce qu’il y a à faire, pas ce que l’élève vaut.',
          );
        }
      }
    });

    test('chaque palier porte une marque, un titre et un conseil', () {
      for (final niveau in NiveauMatiere.values) {
        expect(niveau.libelle, isNotEmpty);
        expect(niveau.titreGroupe, isNotEmpty);
        expect(niveau.conseil, isNotEmpty);
      }
    });
  });
}
