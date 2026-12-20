import 'package:flutter_test/flutter_test.dart';

import 'package:sig_ensoa/modules/scolarite/models/division.dart';

/// Quelles divisions découpent encore une promotion en phases.
///
/// Règle de l'école du 20 décembre 2026 : la Formation Initiale et les
/// Spécialistes ne découpent plus — une promotion s'y suit d'un bloc. Seule
/// la Formation Continue conserve le découpage.
///
/// Cette règle commande ce que l'écran propose : le type d'un groupe, son
/// coefficient de phase, la clôture qui fige une phase pour faire monter ses
/// élèves. Elle tient en une constante, et c'est précisément pour cela
/// qu'elle mérite une épreuve : une constante se modifie sans bruit.
void main() {
  Division faire(String code) =>
      Division(id: 'id-$code', code: code, nom: code);

  group('le découpage en phases', () {
    test('ne vaut plus que pour la Formation Continue', () {
      expect(faire('formation_continue').decoupeEnPhases, isTrue);
      expect(faire('formation_initiale').decoupeEnPhases, isFalse);
      expect(faire('formation_specialistes').decoupeEnPhases, isFalse);
    });

    test('ne concerne pas la division qui n\'instruit personne', () {
      // Le Commandement et la Logistique tient le personnel de l'école :
      // ni promotion, ni phase, ni stage.
      final commandement = faire(codeDivisionCommandement);
      expect(commandement.decoupeEnPhases, isFalse);
      expect(commandement.tientDuPersonnel, isTrue);
    });
  });

  group('divisionDecoupeEnPhases', () {
    final divisions = [
      faire('formation_initiale'),
      faire('formation_continue'),
    ];

    test('répond pour une division qu\'elle porte', () {
      expect(
        divisionDecoupeEnPhases('id-formation_continue', divisions),
        isTrue,
      );
      expect(
        divisionDecoupeEnPhases('id-formation_initiale', divisions),
        isFalse,
      );
    });

    test(
      'REND `null` QUAND ON NE PEUT PAS LE DIRE, et jamais `false`',
      () {
        // La distinction porte : l'écran ne retire une commande que sur un
        // `false` franc. Rendre `false` par défaut cacherait la clôture
        // d'une phase de Formation Continue pendant que la liste des
        // divisions se charge — une commande disparue vaut moins qu'une
        // commande de trop, puisque c'est la base qui borne.
        expect(divisionDecoupeEnPhases(null, divisions), isNull);
        expect(divisionDecoupeEnPhases('id-formation_continue', null), isNull);
        expect(divisionDecoupeEnPhases('id-inconnue', divisions), isNull);
      },
    );
  });
}
