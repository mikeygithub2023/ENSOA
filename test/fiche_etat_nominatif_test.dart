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

  // La carte « Formation civile » tient deux sources : les diplômes rattachés
  // à la fiche, en pastilles, et trois rubriques de l'état nominatif, en
  // lignes. Sans pastille elle annonçait « Aucun diplôme renseigné » au-dessus
  // d'une ligne qui en nommait un — le lieutenant-colonel DJAMA s'y est vu
  // refuser son DESS. Ce témoin fait taire le message.
  // Le dossier de pension, les décorations et le journal des mouvements
  // sont des faits de carrière : ils ne paraissent que sur la fiche d'un
  // membre du personnel. Un élève les portait encore après que les onglets
  // les eurent perdus — la fiche suit maintenant la même règle.
  group('les rubriques de carrière', () {
    test('le personnel les porte', () {
      expect(_personnel.tientDeLaCarriere, isTrue);
    });

    test("ni l'élève ni le stagiaire ne les portent", () {
      expect(_eleve.tientDeLaCarriere, isFalse);
      expect(
        const Apprenant(
          id: 's-2',
          divisionId: 'd-dfc',
          type: ApprenantType.stagiaire,
          nom: 'TRAORE',
          prenom: 'Sita',
          statut: ApprenantStatut.actif,
        ).tientDeLaCarriere,
        isFalse,
      );
    });

    // Un état nominatif rempli ne suffit pas : c'est le type qui tranche.
    test("un élève à l'état nominatif rempli ne les gagne pas", () {
      expect(
        const Apprenant(
          id: 'e-3',
          divisionId: 'd-dfi',
          type: ApprenantType.eleve,
          nom: 'KONE',
          prenom: 'Ali',
          statut: ApprenantStatut.actif,
          numeroMecano: '104699',
          matriculeSolde: '00106000467',
        ).tientDeLaCarriere,
        isFalse,
      );
    });
  });

  group('la formation civile', () {
    test('un diplôme civil suffit à la remplir', () {
      expect(
        const Apprenant(
          id: 'p-2',
          divisionId: 'd-dcl',
          type: ApprenantType.personnel,
          nom: 'DJAMA DJAMA',
          prenom: 'YANNICK JOCELYN',
          statut: ApprenantStatut.actif,
          diplomeCivil: 'DESS FINANCES COMPTABILITE',
        ).aUneFormationCivile,
        isTrue,
      );
    });

    test('la qualification et le permis la remplissent aussi', () {
      expect(
        const Apprenant(
          id: 'p-3',
          divisionId: 'd-dcl',
          type: ApprenantType.personnel,
          nom: 'KONE',
          prenom: 'Ali',
          statut: ApprenantStatut.actif,
          qualification: 'Comptable',
        ).aUneFormationCivile,
        isTrue,
      );
      expect(
        const Apprenant(
          id: 'p-4',
          divisionId: 'd-dcl',
          type: ApprenantType.personnel,
          nom: 'TRAORE',
          prenom: 'Sita',
          statut: ApprenantStatut.actif,
          permisConduire: 'B',
        ).aUneFormationCivile,
        isTrue,
      );
    });

    // Un champ rempli d'espaces est un champ vide : le message doit paraître.
    test('rien, ou des espaces, laissent la carte vide', () {
      expect(_personnel.aUneFormationCivile, isFalse);
      expect(
        const Apprenant(
          id: 'p-5',
          divisionId: 'd-dcl',
          type: ApprenantType.personnel,
          nom: 'YAO',
          prenom: 'Koffi',
          statut: ApprenantStatut.actif,
          diplomeCivil: '   ',
        ).aUneFormationCivile,
        isFalse,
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
