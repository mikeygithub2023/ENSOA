// Les appréciations hebdomadaires des cadres.
//
// Ce qu'on garde sous contrôle ici : qu'une semaine se désigne toujours par
// son lundi, que la fenêtre d'écriture dise la même chose que la base, et
// surtout qu'une rubrique « non évalué » ne pèse pas dans la moyenne. Ce
// dernier point n'est pas une subtilité : si l'absence comptait pour zéro,
// un cadre qui n'a observé qu'une rubrique enfoncerait la moyenne de sa
// section sans l'avoir voulu.

import 'package:flutter_test/flutter_test.dart';

import 'package:sig_ensoa/modules/scolarite/models/appreciation.dart';

Appreciation _appreciation(Map<String, int> etoiles) => Appreciation(
  id: 'a-1',
  apprenantId: 'e-1',
  auteurNom: 'Leandre DIBY',
  semaine: DateTime(2026, 11, 23),
  etoiles: etoiles,
);

void main() {
  group('la semaine se désigne par son lundi', () {
    test('un mercredi ramène au lundi qui précède', () {
      expect(lundiDe(DateTime(2026, 11, 25)), DateTime(2026, 11, 23));
    });

    test('un lundi reste lui-même', () {
      expect(lundiDe(DateTime(2026, 11, 23)), DateTime(2026, 11, 23));
    });

    test('un dimanche appartient à la semaine qui s’achève', () {
      expect(lundiDe(DateTime(2026, 11, 29)), DateTime(2026, 11, 23));
    });

    test('l’heure ne déplace rien', () {
      expect(
        lundiDe(DateTime(2026, 11, 25, 23, 59)),
        DateTime(2026, 11, 23),
      );
    });

    // Le passage d'un mois à l'autre est l'endroit où un calcul de semaine
    // se trompe le plus volontiers.
    test('une semaine à cheval sur deux mois ne se casse pas', () {
      expect(lundiDe(DateTime(2026, 12, 2)), DateTime(2026, 11, 30));
    });
  });

  group('la fenêtre d’écriture', () {
    final le = DateTime(2026, 11, 25); // un mercredi

    test('la semaine courante est ouverte', () {
      expect(semaineOuverte(DateTime(2026, 11, 23), le: le), isTrue);
    });

    // On remplit souvent le lundi la semaine qui vient de s'achever.
    test('celle qui précède est ouverte', () {
      expect(semaineOuverte(DateTime(2026, 11, 16), le: le), isTrue);
    });

    test('celle d’avant est fermée', () {
      expect(semaineOuverte(DateTime(2026, 11, 9), le: le), isFalse);
    });

    test('une semaine à venir est fermée', () {
      expect(semaineOuverte(DateTime(2026, 11, 30), le: le), isFalse);
    });

    // La fonction accepte n'importe quel jour et le ramène à son lundi,
    // comme la base.
    test('un jour quelconque de la semaine courante est ouvert', () {
      expect(semaineOuverte(DateTime(2026, 11, 27), le: le), isTrue);
    });
  });

  group('la moyenne', () {
    // 4 + 3 + 5 + 4 + 2 = 18, sur cinq rubriques renseignées — et non sur
    // les sept du catalogue.
    test('ne compte que les rubriques renseignées', () {
      final a = _appreciation({
        'r1': 4,
        'r2': 3,
        'r3': 5,
        'r4': 4,
        'r5': 2,
      });
      expect(a.moyenne, closeTo(3.6, 0.001));
    });

    test('une seule rubrique vaut la sienne', () {
      expect(_appreciation({'r1': 2}).moyenne, 2.0);
    });

    // Jamais zéro : une appréciation vide n'est pas une mauvaise
    // appréciation, et un écran qui afficherait 0,00 mentirait.
    test('rien de renseigné ne donne pas zéro mais rien', () {
      expect(_appreciation(const {}).moyenne, isNull);
    });
  });

  group('ce que vaut une étoile', () {
    test('les cinq échelons se lisent en toutes lettres', () {
      expect(libelleEtoiles(1), 'Insuffisant');
      expect(libelleEtoiles(2), 'Passable');
      expect(libelleEtoiles(3), 'Satisfaisant');
      expect(libelleEtoiles(4), 'Bien');
      expect(libelleEtoiles(5), 'Très bien');
    });

    test('hors des bornes, on ne prétend rien', () {
      expect(libelleEtoiles(0), '—');
      expect(libelleEtoiles(7), '—');
    });
  });

  group('la relecture depuis la base', () {
    test('une appréciation et ses étoiles', () {
      final a = Appreciation.fromJson({
        'id': 'a-9',
        'apprenant_id': 'e-9',
        'auteur_id': '11111111-1111-1111-1111-111111111111',
        'auteur_nom': 'Elvis KAKOU',
        'semaine': '2026-11-23',
        'observation': 'Solide au terrain.',
        'appreciation_etoiles': [
          {'rubrique_id': 'r1', 'etoiles': 4},
          {'rubrique_id': 'r2', 'etoiles': 2},
        ],
      });
      expect(a.auteurNom, 'Elvis KAKOU');
      expect(a.semaine, DateTime(2026, 11, 23));
      expect(a.etoiles, {'r1': 4, 'r2': 2});
      expect(a.moyenne, 3.0);
    });

    // Un cadre muté dont on a fermé le compte : le lien se dénoue, le nom
    // reste. L'appréciation ne doit pas devenir anonyme.
    test('un auteur sans compte garde son nom', () {
      final a = Appreciation.fromJson({
        'id': 'a-10',
        'apprenant_id': 'e-9',
        'auteur_id': null,
        'auteur_nom': 'Samuel BADOU',
        'semaine': '2026-11-16',
        'appreciation_etoiles': const [],
      });
      expect(a.auteurId, isNull);
      expect(a.auteurNom, 'Samuel BADOU');
      expect(a.moyenne, isNull);
    });

    test('une moyenne de section se relit avec son assiette', () {
      final m = MoyenneAppreciation.fromJson({
        'section_id': 's-1',
        'semaine': '2026-11-23',
        'moyenne': 3.6,
        'valeurs': 5,
        'eleves': 1,
      }, colonneCle: 'section_id', colonneSujets: 'eleves');
      expect(m.cle, 's-1');
      expect(m.moyenne, 3.6);
      expect(m.valeurs, 5);
      expect(m.sujets, 1);
    });
  });
}
