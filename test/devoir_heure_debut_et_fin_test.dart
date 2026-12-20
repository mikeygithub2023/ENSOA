// Un devoir commence et finit à une heure, plus seulement à une date.
//
// Demande du 11/12/2026. Ce fichier garde LA RÈGLE QUI PROTÈGE L'EXISTANT :
// une date sans heure vaut toute la journée, et minuit est la façon de dire
// « sans heure ».
//
// Ce qu'elle évite se chiffre : sans elle, convertir les colonnes en
// `timestamptz` aurait mis en retard, dès la première minute du jour
// d'échéance, TOUS les devoirs déjà donnés — ils auraient basculé en « hors
// délai » sur l'écran de chaque élève, en même temps, sans qu'une seule
// ligne de code ait l'air fausse.
import 'package:flutter_test/flutter_test.dart';

import 'package:sig_ensoa/core/format.dart';
import 'package:sig_ensoa/modules/scolarite/features/mon_espace/orientations.dart';
import 'package:sig_ensoa/modules/scolarite/models/cours.dart';

Cours _devoir({DateTime? echeance, DateTime? debut}) => Cours(
  id: 'd1',
  divisionId: 'div',
  classeId: 'phase',
  type: TypeRessource.devoir,
  titre: 'Topographie',
  createdAt: DateTime(2026, 12, 1),
  dateSeance: debut,
  dateRemise: echeance,
);

void main() {
  group('minuit veut dire « sans heure »', () {
    test('minuit pile ne porte pas d’heure', () {
      expect(porteUneHeure(DateTime(2026, 12, 12)), isFalse);
      expect(porteUneHeure(DateTime(2026, 12, 12, 0, 0)), isFalse);
    });

    test('tout le reste en porte une', () {
      expect(porteUneHeure(DateTime(2026, 12, 12, 0, 1)), isTrue);
      expect(porteUneHeure(DateTime(2026, 12, 12, 14, 30)), isTrue);
      expect(porteUneHeure(DateTime(2026, 12, 12, 23, 59)), isTrue);
    });

    test('rien du tout n’en porte pas non plus', () {
      expect(porteUneHeure(null), isFalse);
    });
  });

  group('la fin de l’échéance', () {
    test('AVEC une heure, c’est cette heure-là', () {
      final d = _devoir(echeance: DateTime(2026, 12, 12, 16));
      expect(d.finDeLecheance, DateTime(2026, 12, 12, 16));
    });

    // Le cœur de la règle.
    test('SANS heure, l’élève a la journée entière', () {
      final d = _devoir(echeance: DateTime(2026, 12, 12));
      expect(
        d.finDeLecheance,
        DateTime(2026, 12, 13),
        reason:
            'prendre la date elle-même rendrait le devoir en retard dès '
            '00 h 01 le jour même de son échéance',
      );
    });

    test('un dernier jour du mois passe bien au mois suivant', () {
      final d = _devoir(echeance: DateTime(2026, 12, 31));
      expect(d.finDeLecheance, DateTime(2027, 1, 1));
    });

    test('sans échéance, pas de fin — et jamais de retard', () {
      final d = _devoir();
      expect(d.finDeLecheance, isNull);
      expect(d.echeanceDepassee, isFalse);
    });
  });

  group('le retard tel que l’élève le voit', () {
    List<MotifOrientation> motifs(Cours devoir, DateTime maintenant) =>
        orientationsDeLeleve(
          ressources: [devoir],
          compositions: const [],
          maintenant: maintenant,
        ).map((o) => o.motif).toList();

    test(
      'À 09 H, UN DEVOIR DÛ LE JOUR MÊME SANS HEURE N’EST PAS EN RETARD',
      () {
        final m = motifs(
          _devoir(echeance: DateTime(2026, 12, 12)),
          DateTime(2026, 12, 12, 9),
        );
        expect(
          m,
          isNot(contains(MotifOrientation.devoirHorsDelai)),
          reason: 'sans heure, la journée entière lui appartient',
        );
      },
    );

    test('le même devoir dû à 08 h EST en retard à 09 h', () {
      final m = motifs(
        _devoir(echeance: DateTime(2026, 12, 12, 8)),
        DateTime(2026, 12, 12, 9),
      );
      expect(m, contains(MotifOrientation.devoirHorsDelai));
    });

    test('dû à 16 h, il ne l’est pas encore à 09 h', () {
      final m = motifs(
        _devoir(echeance: DateTime(2026, 12, 12, 16)),
        DateTime(2026, 12, 12, 9),
      );
      expect(m, isNot(contains(MotifOrientation.devoirHorsDelai)));
      expect(m, contains(MotifOrientation.devoirProche));
    });

    test('sans heure, il bascule le lendemain', () {
      final m = motifs(
        _devoir(echeance: DateTime(2026, 12, 12)),
        DateTime(2026, 12, 13, 0, 30),
      );
      expect(m, contains(MotifOrientation.devoirHorsDelai));
    });

    // « Proche » se compte en jours pleins : une échéance à 16 h aujourd'hui
    // reste à zéro jour, et ne doit pas se mettre à compter comme demain
    // sous prétexte que la fin tombe après minuit.
    test('l’heure ne décale pas le décompte des jours', () {
      final m = motifs(
        _devoir(echeance: DateTime(2026, 12, 12, 23, 59)),
        DateTime(2026, 12, 12, 9),
      );
      expect(m, contains(MotifOrientation.devoirProche));
    });
  });

  group('ce qui s’écrit à l’écran', () {
    test('sans heure, le jour seul', () {
      expect(jourEtHeure(DateTime(2026, 12, 12), '12/12/2026'), '12/12/2026');
    });

    test('avec une heure, elle suit le jour', () {
      expect(
        jourEtHeure(DateTime(2026, 12, 12, 14, 30), '12/12/2026'),
        '12/12/2026 à 14h30',
      );
    });

    test('les minutes et les heures gardent leur zéro', () {
      expect(
        jourEtHeure(DateTime(2026, 12, 12, 8, 5), 'vendredi 12 décembre'),
        'vendredi 12 décembre à 08h05',
      );
    });
  });
}
