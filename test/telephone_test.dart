import 'package:flutter_test/flutter_test.dart';
import 'package:sig_ensoa/core/telephone.dart';

void main() {
  group('telephoneLisible', () {
    test('un numéro ivoirien se groupe par paires', () {
      expect(telephoneLisible('0789566547'), '07 89 56 65 47');
    });

    test('un numéro déjà espacé est rendu de la même façon', () {
      expect(telephoneLisible('07 89 56 65 47'), '07 89 56 65 47');
    });

    test(
      "DEUX numéros collés se séparent — le défaut observé sur la fiche d'une "
      'élève le 10/12/2026',
      () {
        expect(
          telephoneLisible('07 47 28 37 37 01 01 00 43 61'),
          '07 47 28 37 37 / 01 01 00 43 61',
        );
      },
    );

    test('trois numéros collés aussi', () {
      expect(
        telephoneLisible('012345678901234567890123456789'),
        '01 23 45 67 89 / 01 23 45 67 89 / 01 23 45 67 89',
      );
    });

    test('un séparateur écrit à la main est respecté', () {
      expect(
        telephoneLisible('0747283737 / 0101004361'),
        '07 47 28 37 37 / 01 01 00 43 61',
      );
    });

    test("l'indicatif du pays est reconnu quand le compte tombe juste", () {
      expect(telephoneLisible('+225 07 47 28 37 37'), '+225 07 47 28 37 37');
      expect(telephoneLisible('0022507 47 28 37 37'), '+225 07 47 28 37 37');
    });

    test('un numéro local commençant par 225 n\'est pas amputé', () {
      expect(telephoneLisible('2251234567'), '22 51 23 45 67');
    });

    test(
      'une suite dont le compte ne tombe pas juste reste lisible, pas effacée',
      () {
        expect(telephoneLisible('0102034'), '01 02 03 4');
      },
    );

    test('le vide se rend par un tiret, ou par ce qu\'on demande', () {
      expect(telephoneLisible(null), '—');
      expect(telephoneLisible('   '), '—');
      expect(telephoneLisible(null, vide: ''), '');
    });

    test('un texte sans chiffre est conservé tel quel', () {
      expect(telephoneLisible('voir le père'), 'voir le père');
    });
  });
}
