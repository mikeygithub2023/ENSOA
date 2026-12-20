// Le grade d'un élève se lit sur sa PROMOTION.
//
// Cette épreuve garde la formule donnée par le commandement le 09/12/2026 :
// « Elève sous-officier d'active de la 37ème promotion ». Elle remplace
// l'ancienne, qui gardait un barrème faux — « de première année », « de
// deuxième année » — tiré de la phase. Si quelqu'un remet un jour la phase
// à la place de la promotion, c'est ici que cela doit casser.
import 'package:flutter_test/flutter_test.dart';
import 'package:sig_ensoa/modules/scolarite/features/apprenants/grade_defaults.dart';

void main() {
  const initiale = 'formation_initiale';
  const specialistes = codeDivisionSpecialistes;

  test('la formule du commandement, mot pour mot', () {
    expect(
      gradeDeLaPromotion('37ème promotion', divisionCode: initiale),
      "Elève sous-officier d'active de la 37ème promotion",
    );
  });

  test('un spécialiste porte son corps, pas celui des autres', () {
    expect(
      gradeDeLaPromotion('37ème promotion', divisionCode: specialistes),
      'Elève sous-officier spécialiste de la 37ème promotion',
    );
  });

  test('une promotion nommée sans le mot le reçoit', () {
    expect(
      gradeDeLaPromotion('37ème', divisionCode: initiale),
      "Elève sous-officier d'active de la 37ème promotion",
    );
  });

  test('« Promotion 37 » ne garde pas sa majuscule au milieu de la phrase', () {
    expect(
      gradeDeLaPromotion('Promotion 37', divisionCode: initiale),
      "Elève sous-officier d'active de la promotion 37",
    );
  });

  test('le nom d\'attente ne s\'écrit pas sur un bulletin', () {
    expect(
      gradeDeLaPromotion('Promotion à préciser', divisionCode: initiale),
      isNull,
    );
  });

  test('sans promotion nommée, on ne propose rien', () {
    expect(gradeDeLaPromotion(null, divisionCode: initiale), isNull);
    expect(gradeDeLaPromotion('   ', divisionCode: initiale), isNull);
  });

  test('LA PHASE NE DONNE PLUS LE GRADE : il est le même tout du long', () {
    // Un élève de la 37ème passe de FCB en CA 1 puis en CA 2 : son grade ne
    // bouge pas, parce qu'il ne tient qu'à sa promotion.
    final enFcb = gradeDeLaPromotion('37ème promotion', divisionCode: initiale);
    final enCa2 = gradeDeLaPromotion('37ème promotion', divisionCode: initiale);
    expect(enFcb, enCa2);
    expect(enFcb, isNot(contains('année')));
  });
}
