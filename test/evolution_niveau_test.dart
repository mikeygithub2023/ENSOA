// L'évolution du palier, éprouvée sans serveur.
//
// CE QUE CES ÉPREUVES GARDENT. La courbe est la seconde entorse au silence
// de l'école sur les notes, et la plus risquée : une courbe invite à lisser,
// à interpoler, à donner une hauteur « un peu au-dessus de moyen ». Chacune
// de ces douceurs rendrait la note. Les épreuves tiennent donc la frontière :
//
//  - `hauteur` ne vaut JAMAIS autre chose que 1, 2 ou 3 ;
//  - une ligne dont le palier est inconnu est **écartée**, jamais placée au
//    hasard sur une hauteur qui n'est pas la sienne ;
//  - la courbe générale arrive en tête et reste distincte des matières ;
//  - une courbe d'un seul point n'annonce **aucune** tendance ;
//  - aucun libellé ne juge l'élève.
//
// Les seuils (14 et 10 sur 20) ne sont pas éprouvés ici : ils vivent dans
// `scolarite.palier_de_moyenne()` et le téléphone ne reçoit pas de note.

import 'package:flutter_test/flutter_test.dart';
import 'package:sig_ensoa/modules/scolarite/features/mon_espace/evolution_niveau.dart';
import 'package:sig_ensoa/modules/scolarite/features/mon_espace/niveaux_matieres.dart';

Map<String, dynamic> ligne({
  String? matiere,
  String? code,
  required int rang,
  required String niveau,
  String? quand,
}) => {
  'matiere_nom': matiere,
  'matiere_code': code,
  'rang': rang,
  'niveau_atteint': niveau,
  'quand': quand,
};

void main() {
  group('courbesDeNiveau', () {
    test('sépare la courbe générale des courbes de matière', () {
      final courbes = courbesDeNiveau([
        ligne(rang: 1, niveau: 'moyen'),
        ligne(rang: 2, niveau: 'fort'),
        ligne(matiere: 'TOPOGRAPHIE', code: 'TOPO', rang: 1, niveau: 'faible'),
      ]);

      expect(courbes, hasLength(2));
      expect(courbes.first.estGenerale, isTrue);
      expect(courbes.first.titre, 'Toutes matières');
      expect(courbes.last.estGenerale, isFalse);
      expect(courbes.last.titre, 'TOPOGRAPHIE');
      expect(courbes.last.code, 'TOPO');
    });

    test('conserve l’ordre d’arrivée des matières', () {
      final courbes = courbesDeNiveau([
        ligne(matiere: 'COMBAT', rang: 1, niveau: 'fort'),
        ligne(matiere: 'ARMEMENT', rang: 1, niveau: 'moyen'),
        ligne(matiere: 'TOPOGRAPHIE', rang: 1, niveau: 'faible'),
      ]);

      expect(
        courbes.map((c) => c.titre),
        ['COMBAT', 'ARMEMENT', 'TOPOGRAPHIE'],
      );
    });

    test('range les points par rang, même arrivés en désordre', () {
      final courbes = courbesDeNiveau([
        ligne(matiere: 'COMBAT', rang: 3, niveau: 'fort'),
        ligne(matiere: 'COMBAT', rang: 1, niveau: 'faible'),
        ligne(matiere: 'COMBAT', rang: 2, niveau: 'moyen'),
      ]);

      expect(courbes.single.points.map((p) => p.rang), [1, 2, 3]);
      expect(courbes.single.points.map((p) => p.hauteur), [1, 2, 3]);
    });

    test('écarte une ligne dont le palier est inconnu', () {
      final courbes = courbesDeNiveau([
        ligne(matiere: 'COMBAT', rang: 1, niveau: 'moyen'),
        ligne(matiere: 'COMBAT', rang: 2, niveau: 'excellent'),
      ]);

      expect(courbes.single.points, hasLength(1));
      expect(courbes.single.points.single.niveau, NiveauMatiere.moyen);
    });

    test('écarte une ligne sans rang : elle n’a pas d’abscisse', () {
      final courbes = courbesDeNiveau([
        {'matiere_nom': 'COMBAT', 'rang': null, 'niveau_atteint': 'fort'},
      ]);

      expect(courbes, isEmpty);
    });

    test('ne rend aucune courbe quand rien n’est lisible', () {
      expect(courbesDeNiveau(const []), isEmpty);
      expect(
        courbesDeNiveau([ligne(matiere: 'COMBAT', rang: 1, niveau: '?')]),
        isEmpty,
      );
    });

    test('lit la date en texte, et se tait quand elle est illisible', () {
      final courbes = courbesDeNiveau([
        ligne(matiere: 'COMBAT', rang: 1, niveau: 'fort', quand: '2026-12-11'),
        ligne(matiere: 'COMBAT', rang: 2, niveau: 'fort', quand: 'hier'),
      ]);

      final points = courbes.single.points;
      expect(points.first.quand, DateTime(2026, 12, 11));
      expect(points.last.quand, isNull);
    });

    test('un nom de matière vide vaut la courbe générale', () {
      final courbes = courbesDeNiveau([
        ligne(matiere: '   ', rang: 1, niveau: 'moyen'),
      ]);

      expect(courbes.single.estGenerale, isTrue);
    });
  });

  group('hauteur', () {
    test('ne prend que 1, 2 ou 3 — jamais de valeur intermédiaire', () {
      for (final niveau in NiveauMatiere.values) {
        final point = PointNiveau(rang: 1, niveau: niveau);
        expect(point.hauteur, inInclusiveRange(1, 3));
        expect(point.hauteur, point.hauteur.toInt());
      }
      expect(
        NiveauMatiere.values
            .map((n) => PointNiveau(rang: 1, niveau: n).hauteur)
            .toSet(),
        {1, 2, 3},
      );
    });

    test('monte avec le palier', () {
      int hauteur(NiveauMatiere n) => PointNiveau(rang: 1, niveau: n).hauteur;
      expect(hauteur(NiveauMatiere.faible), lessThan(hauteur(NiveauMatiere.moyen)));
      expect(hauteur(NiveauMatiere.moyen), lessThan(hauteur(NiveauMatiere.fort)));
    });
  });

  group('tendance', () {
    CourbeNiveau avec(List<String> paliers) => courbesDeNiveau([
      for (final (rang, palier) in paliers.indexed)
        ligne(matiere: 'COMBAT', rang: rang + 1, niveau: palier),
    ]).single;

    test('un seul point n’annonce aucune tendance', () {
      expect(avec(['moyen']).tendance, isNull);
    });

    test('monte', () {
      expect(avec(['faible', 'moyen']).tendance, TendanceNiveau.progression);
    });

    test('baisse', () {
      expect(avec(['fort', 'moyen']).tendance, TendanceNiveau.recul);
    });

    test('reste stable quand le palier de départ est celui d’arrivée', () {
      expect(avec(['moyen', 'fort', 'moyen']).tendance, TendanceNiveau.stabilite);
    });

    test('le palier actuel est celui du dernier point', () {
      expect(avec(['faible', 'fort']).niveauActuel, NiveauMatiere.fort);
    });
  });

  group('résumé', () {
    test('compte les contrôles de la générale et dit le sens', () {
      final courbes = courbesDeNiveau([
        ligne(rang: 1, niveau: 'faible'),
        ligne(rang: 2, niveau: 'moyen'),
        ligne(matiere: 'COMBAT', rang: 1, niveau: 'fort'),
      ]);

      expect(resumeDeLevolution(courbes), '2 contrôles · En progression');
    });

    test('au singulier, et sans tendance, quand il n’y a qu’un contrôle', () {
      expect(
        resumeDeLevolution(courbesDeNiveau([ligne(rang: 1, niveau: 'moyen')])),
        '1 contrôle',
      );
    });

    test('se tait quand il n’y a pas de courbe générale', () {
      expect(
        resumeDeLevolution(
          courbesDeNiveau([ligne(matiere: 'COMBAT', rang: 1, niveau: 'fort')]),
        ),
        isNull,
      );
    });
  });

  group('tri des courbes', () {
    final courbes = courbesDeNiveau([
      ligne(rang: 1, niveau: 'moyen'),
      ligne(matiere: 'COMBAT', rang: 1, niveau: 'fort'),
      ligne(matiere: 'TOPOGRAPHIE', rang: 1, niveau: 'faible'),
    ]);

    test('courbeGenerale trouve la générale', () {
      expect(courbeGenerale(courbes)?.estGenerale, isTrue);
    });

    test('courbesParMatiere exclut la générale', () {
      expect(
        courbesParMatiere(courbes).map((c) => c.titre),
        ['COMBAT', 'TOPOGRAPHIE'],
      );
    });

    test('courbeGenerale rend nul quand il n’y en a pas', () {
      expect(courbeGenerale(courbesParMatiere(courbes)), isNull);
    });
  });

  group('la règle de l’école', () {
    test('aucun libellé de tendance ne juge l’élève', () {
      const interdits = [
        'nul',
        'insuffisant',
        'médiocre',
        'mauvais',
        'paresseux',
        'cancre',
        'faible',
      ];

      for (final tendance in TendanceNiveau.values) {
        final texte = '${tendance.libelle} ${tendance.explication}'
            .toLowerCase();
        for (final mot in interdits) {
          expect(
            texte.contains(mot),
            isFalse,
            reason: '« $mot » paraît dans ${tendance.name}',
          );
        }
      }
    });

    test('rien dans un point ne porte de note', () {
      final point = courbesDeNiveau([
        ligne(matiere: 'COMBAT', rang: 1, niveau: 'fort', quand: '2026-12-11'),
      ]).single.points.single;

      // La hauteur est bornée à 3 : aucune note sur 20 ne peut s'y cacher.
      expect(point.hauteur, lessThanOrEqualTo(3));
      expect(point.rang, 1);
    });
  });
}
