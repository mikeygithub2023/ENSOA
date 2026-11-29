// L'état nominatif de la DORH sur la fiche d'un militaire.
//
// La base tient ces colonnes depuis la migration 20261119010000, et l'import
// les remplit — mais la fiche, écrite pour un élève, ne les montrait pas :
// un lieutenant-colonel n'y lisait que son type et son grade. Ce qu'on garde
// sous contrôle ici : qui a droit à ces rubriques, comment la catégorie DORH
// se lit en toutes lettres, et que l'âge se recalcule au lieu d'être rangé.
import 'package:flutter_test/flutter_test.dart';

import 'package:sig_ensoa/modules/scolarite/models/apprenant.dart';

const _personnel = Apprenant(
  id: 'p-1',
  divisionId: 'd-dcl',
  type: ApprenantType.personnel,
  nom: 'DJAMA DJAMA',
  prenom: 'YANNICK JOCELYN',
  statut: ApprenantStatut.actif,
);

const _eleve = Apprenant(
  id: 'e-1',
  divisionId: 'd-dfi',
  type: ApprenantType.eleve,
  nom: 'KOUAME',
  prenom: 'Yao',
  statut: ApprenantStatut.actif,
);

void main() {
  group("qui relève de l'état nominatif", () {
    // Le personnel de l'école en relève par nature. Une rubrique vide est
    // elle-même une information : on voit ce que la DORH n'a pas transmis.
    test('le personnel y a droit, même sans rien de rempli', () {
      expect(_personnel.aUnEtatNominatif, isTrue);
    });

    test("l'élève fraîchement incorporé n'y a pas droit", () {
      expect(_eleve.aUnEtatNominatif, isFalse);
    });

    // Dès qu'une seule rubrique est renseignée, toutes paraissent : mieux
    // vaut un champ vide à côté d'un champ rempli que cacher une saisie.
    test('une seule rubrique renseignée ouvre toutes les autres', () {
      expect(
        const Apprenant(
          id: 'e-2',
          divisionId: 'd-dfi',
          type: ApprenantType.eleve,
          nom: 'KONE',
          prenom: 'Ali',
          statut: ApprenantStatut.actif,
          numeroMecano: '104699',
        ).aUnEtatNominatif,
        isTrue,
      );
      expect(
        const Apprenant(
          id: 's-1',
          divisionId: 'd-dfc',
          type: ApprenantType.stagiaire,
          nom: 'TRAORE',
          prenom: 'Sita',
          statut: ApprenantStatut.actif,
          diplomeMilitaire: 'DEM',
        ).aUnEtatNominatif,
        isTrue,
      );
    });
  });

  group('la catégorie DORH', () {
    test('les trois sigles se lisent en toutes lettres', () {
      expect(libelleCategorie('OFF'), 'Officier (OFF)');
      expect(libelleCategorie('SOF'), 'Sous-officier (SOF)');
      expect(libelleCategorie('MDR'), 'Militaire du rang (MDR)');
    });

    test('rien à dire sans catégorie', () {
      expect(libelleCategorie(null), isNull);
      expect(libelleCategorie('   '), isNull);
    });

    // Un sigle qu'on ne connaît pas est rendu tel quel : le traduire de
    // travers serait pire que de le recopier.
    test('un sigle inconnu est rendu tel quel', () {
      expect(libelleCategorie('EVAT'), 'EVAT');
    });
  });

  group("l'âge", () {
    test('en années révolues, anniversaire passé', () {
      expect(
        ageEnAnnees(DateTime(1981, 11, 19), le: DateTime(2026, 11, 29)),
        45,
      );
    });

    test("l'anniversaire du jour compte", () {
      expect(
        ageEnAnnees(DateTime(1981, 11, 29), le: DateTime(2026, 11, 29)),
        45,
      );
    });

    test("la veille de l'anniversaire, on a un an de moins", () {
      expect(
        ageEnAnnees(DateTime(1981, 11, 30), le: DateTime(2026, 11, 29)),
        44,
      );
    });

    // Le classeur de mai disait 45 ans ; il dirait toujours 45 dans dix ans
    // s'il avait été rangé en base. Celui-ci suit le calendrier.
    test("le même né ne vieillit pas de la même façon selon le jour", () {
      final naissance = DateTime(1981, 11, 19);
      expect(ageEnAnnees(naissance, le: DateTime(2026, 5, 15)), 44);
      expect(ageEnAnnees(naissance, le: DateTime(2026, 11, 29)), 45);
    });

    test('rien à dire sans date de naissance, ni sur une date à venir', () {
      expect(ageEnAnnees(null), isNull);
      expect(
        ageEnAnnees(DateTime(2030, 1, 1), le: DateTime(2026, 11, 29)),
        isNull,
      );
    });
  });
}
