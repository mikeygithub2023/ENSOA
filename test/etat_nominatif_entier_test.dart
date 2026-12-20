// L'état nominatif entier sur la fiche (19 décembre 2026) : la durée en
// unité, recalculée comme le fait le classeur de la DORH, et la liste des
// diplômes telle qu'elle s'écrit.
import 'package:flutter_test/flutter_test.dart';

import 'package:sig_ensoa/modules/scolarite/models/apprenant.dart';
import 'package:sig_ensoa/modules/scolarite/models/diplome_personnel.dart';

void main() {
  group('la durée en unité', () {
    // Le classeur écrit DATEDIF(arrivée; aujourd'hui; "y") ans et "ym" mois.
    test('se lit en années et en mois révolus', () {
      expect(
        dureeEnUnite(DateTime(2025, 8, 1), le: DateTime(2026, 12, 19)),
        '1 an 4 mois',
      );
      expect(
        dureeEnUnite(DateTime(2023, 9, 1), le: DateTime(2026, 12, 19)),
        '3 ans 3 mois',
      );
    });

    test('ne compte pas un mois entamé', () {
      expect(
        dureeEnUnite(DateTime(2026, 11, 20), le: DateTime(2026, 12, 19)),
        '0 mois',
      );
      expect(
        dureeEnUnite(DateTime(2026, 11, 19), le: DateTime(2026, 12, 19)),
        '1 mois',
      );
    });

    test('tait les mois quand l\'année est ronde', () {
      expect(
        dureeEnUnite(DateTime(2019, 12, 1), le: DateTime(2026, 12, 19)),
        '7 ans',
      );
    });

    test('reste vide sans date, ou pour une arrivée à venir', () {
      expect(dureeEnUnite(null), isNull);
      expect(
        dureeEnUnite(DateTime(2027, 1, 1), le: DateTime(2026, 12, 19)),
        isNull,
      );
    });
  });

  group('la date d\'arrivée', () {
    test('se lit sur la fiche et fait paraître l\'état nominatif', () {
      final fiche = Apprenant.fromJson({
        'id': 'a1',
        'division_id': 'd2',
        'type': 'stagiaire',
        'nom': 'KONE',
        'prenom': 'ALI',
        'statut': 'actif',
        'date_arrivee_unite': '2023-09-01',
      });
      expect(fiche.dateArriveeUnite, DateTime(2023, 9, 1));
      expect(fiche.aUnEtatNominatif, isTrue);
    });
  });

  group('les diplômes', () {
    test('s\'écrivent sans ligne vide ni doublon', () {
      final retenus = diplomesAEnregistrer(const [
        DiplomePersonnel(nature: NatureDiplome.militaire, intitule: ' CM1 '),
        DiplomePersonnel(nature: NatureDiplome.militaire, intitule: 'cm1'),
        DiplomePersonnel(nature: NatureDiplome.civil, intitule: 'CM1'),
        DiplomePersonnel(nature: NatureDiplome.civil, intitule: '   '),
        DiplomePersonnel(nature: NatureDiplome.civil, intitule: 'BAC A2'),
      ]);
      // Le même intitulé, militaire puis civil, est deux diplômes ; deux
      // fois militaire, un seul — la base refuserait le second.
      expect(
        [for (final d in retenus) '${d.nature.name}:${d.intitule}'],
        ['militaire:CM1', 'civil:CM1', 'civil:BAC A2'],
      );
    });

    test('se lisent du plus récent au plus ancien, les non datés en fin', () {
      final liste = diplomesDeNature([
        DiplomePersonnel(
          nature: NatureDiplome.militaire,
          intitule: 'CM1',
          obtenuLe: DateTime(2015),
        ),
        const DiplomePersonnel(
          nature: NatureDiplome.militaire,
          intitule: 'CT1',
        ),
        DiplomePersonnel(
          nature: NatureDiplome.militaire,
          intitule: 'BMS2',
          obtenuLe: DateTime(2022),
        ),
        const DiplomePersonnel(nature: NatureDiplome.civil, intitule: 'BAC'),
      ], NatureDiplome.militaire);
      expect([for (final d in liste) d.intitule], ['BMS2', 'CM1', 'CT1']);
    });

    test('envoient leur date au format de la base', () {
      final json = DiplomePersonnel(
        nature: NatureDiplome.civil,
        intitule: 'LICENCE',
        obtenuLe: DateTime(2019, 9, 4),
      ).toInsertJson('a1');
      expect(json, {
        'apprenant_id': 'a1',
        'nature': 'civil',
        'intitule': 'LICENCE',
        'obtenu_le': '2019-09-04',
      });
    });
  });

  group('le matricule des officiers', () {
    Apprenant fiche(int? codeGrade, String? matricule) => Apprenant.fromJson({
      'id': 'a1',
      'division_id': 'd4',
      'type': 'personnel',
      'nom': 'DJAMA DJAMA',
      'prenom': 'YANNICK JOCELYN',
      'statut': 'actif',
      'code_grade': codeGrade,
      'matricule': matricule,
    });

    test('se lit S/M dès le code grade 10', () {
      expect(fiche(15, '001060467').matriculeAffiche, 'S/M');
      expect(fiche(10, '001060467').matriculeSecret, isTrue);
    });

    test('reste lisible en dessous, et sans code grade', () {
      expect(fiche(9, '001060467').matriculeAffiche, '001060467');
      expect(fiche(null, '001060467').matriculeAffiche, '001060467');
    });

    test('ne prétend rien quand il n\'y en a pas', () {
      expect(fiche(15, null).matriculeAffiche, isNull);
      expect(fiche(15, null).matriculeSecret, isFalse);
    });
  });
}
