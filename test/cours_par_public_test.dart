// Les cours vont à un public, les exercices et devoirs à une promotion
// (règle du 30/12/2026).
import 'package:flutter_test/flutter_test.dart';

import 'package:sig_ensoa/modules/scolarite/features/cours/data/cours_repository.dart';
import 'package:sig_ensoa/modules/scolarite/models/cours.dart';

void main() {
  group('le public d\'un stage se lit dans son nom', () {
    for (final (nom, attendu) in [
      ('CA1', PublicCours.ca1),
      ('CA2 2026', PublicCours.ca2),
      ('Stage BA 1', PublicCours.ba1),
      ('ba-2', PublicCours.ba2),
      ('Stage Transmissions', PublicCours.modulesArmes),
      ('CA3', PublicCours.modulesArmes),
      ('CA12', PublicCours.modulesArmes),
      ('BAC1', PublicCours.modulesArmes),
      ('', PublicCours.modulesArmes),
    ]) {
      test('« $nom » → ${attendu.label}', () {
        expect(publicDuStage(nom), attendu);
      });
    }
  });

  test('six onglets, dans l\'ordre de l\'école', () {
    expect(PublicCours.values.map((p) => p.label), [
      'ESOA/S',
      'Modules armes',
      'CA1',
      'CA2',
      'BA1',
      'BA2',
    ]);
  });

  test('ESOA/S relève de la Formation Initiale et des Spécialistes', () {
    expect(PublicCours.esoaS.codesDivisions, {
      'formation_initiale',
      'formation_specialistes',
    });
    for (final p in PublicCours.values.skip(1)) {
      expect(p.codesDivisions, {'formation_continue'});
    }
  });

  test('un cours part avec son public, sans promotion ni phase', () {
    final json = const CoursDraft(
      divisionId: 'd',
      publicCours: PublicCours.ca1,
      promotionId: 'p',
      type: TypeRessource.cours,
      titre: 't',
    ).toJson();
    expect(json['public'], 'ca1');
    expect(json['promotion_id'], isNull);
    expect(json['classe_id'], isNull);
  });

  test('un devoir part avec sa promotion, sans public ni phase', () {
    final json = const CoursDraft(
      divisionId: 'd',
      publicCours: PublicCours.esoaS,
      promotionId: 'p',
      type: TypeRessource.devoir,
      titre: 't',
    ).toJson();
    expect(json['public'], isNull);
    expect(json['promotion_id'], 'p');
    expect(json['classe_id'], isNull);
  });

  test('la clé de la liste distingue public et promotion', () {
    expect(
      const CibleRessource.public(PublicCours.ba2, divisionId: 'd').cle,
      'public:ba2',
    );
    expect(
      const CibleRessource.promotion(
        promotionId: 'p1',
        nomPromotion: '37ème',
        divisionId: 'd',
      ).cle,
      'promotion:p1',
    );
  });
}
