// Une activité dure plusieurs jours ; une tâche se confie à plusieurs.
//
// Deux demandes du 10/12/2026. Les épreuves gardent ce qui se casserait le
// plus discrètement : une activité en cours qui disparaît des listes parce
// qu'on regarde son début au lieu de sa fin, et une tâche qui n'attend plus
// que la première personne nommée.
import 'package:flutter_test/flutter_test.dart';
import 'package:sig_ensoa/modules/logistique/data/models/oa.dart';
import 'package:sig_ensoa/modules/logistique/features/oa/activites_cellule_tab.dart';

Activite _activite({
  required String id,
  required DateTime debut,
  DateTime? fin,
  StatutActivite statut = StatutActivite.planifiee,
}) => Activite(
  id: id,
  titre: 'Revue $id',
  dateActivite: debut,
  dateFin: fin,
  statut: statut,
  creePar: 'oa',
  creeLe: DateTime(2026, 12, 1),
);

String _jour(DateTime d) =>
    '${d.day.toString().padLeft(2, '0')}/'
    '${d.month.toString().padLeft(2, '0')}/${d.year}';

void main() {
  group("la plage d'une activité", () {
    test('sans fin, elle se lit comme avant', () {
      final a = _activite(id: 'a', debut: DateTime(2026, 12, 12, 8));
      expect(a.surPlusieursJours, isFalse);
      expect(a.periode(_jour), '12/12/2026');
      expect(a.fin, a.dateActivite);
    });

    test('avec une fin, elle se lit « du ... au ... »', () {
      final a = _activite(
        id: 'a',
        debut: DateTime(2026, 12, 12, 8),
        fin: DateTime(2026, 12, 15, 17),
      );
      expect(a.surPlusieursJours, isTrue);
      expect(a.periode(_jour), 'du 12/12/2026 au 15/12/2026');
    });

    test('une fin le même jour ne fait pas une plage', () {
      // Du matin au soir : cela reste une activité d'un seul jour, et
      // l'écrire « du 12/12 au 12/12 » serait du bruit.
      final a = _activite(
        id: 'a',
        debut: DateTime(2026, 12, 12, 8),
        fin: DateTime(2026, 12, 12, 17),
      );
      expect(a.surPlusieursJours, isFalse);
      expect(a.periode(_jour), '12/12/2026');
    });

    test('UNE ACTIVITÉ COMMENCÉE HIER ET FINISSANT DEMAIN RESTE À FAIRE', () {
      // Le piège : se fier au début la ferait sortir de la liste le jour
      // même où elle commence.
      final maintenant = DateTime(2026, 12, 13, 10);
      final enCours = _activite(
        id: 'encours',
        debut: DateTime(2026, 12, 12, 8),
        fin: DateTime(2026, 12, 14, 17),
      );
      final finie = _activite(
        id: 'finie',
        debut: DateTime(2026, 12, 9, 8),
        fin: DateTime(2026, 12, 10, 17),
      );
      final retenues = activitesDeLaCellule([
        enCours,
        finie,
      ], maintenant).map((a) => a.id).toList();
      expect(retenues, ['encours']);
    });
  });

  group('une tâche confiée à plusieurs', () {
    const t = TacheActivite(
      id: '1',
      activiteId: '1',
      assignes: ['u1', 'u2', 'u3'],
      assignesNoms: ['SGT KONE Ali', 'CPL DIALLO Ibrahim', 'SLT ABE Alex'],
      description: 'Monter la tente du commandement',
    );

    test('les noms se lisent en une phrase', () {
      expect(
        t.nomsDesAssignes,
        'SGT KONE Ali, CPL DIALLO Ibrahim et SLT ABE Alex',
      );
      expect(t.destinataire, contains('et SLT ABE Alex'));
    });

    test('ELLE ATTEND CHACUN, PAS SEULEMENT LE PREMIER', () {
      expect(t.mAttend('u1'), isTrue);
      expect(t.mAttend('u3'), isTrue);
      expect(t.mAttend('u9'), isFalse);
      expect(t.mAttend(null), isFalse);
    });

    test('le premier nommé reste celui que la base recopie', () {
      expect(t.assigneA, 'u1');
    });

    test('à deux, la phrase ne met pas de virgule', () {
      const deux = TacheActivite(
        id: '2',
        activiteId: '1',
        assignes: ['u1', 'u2'],
        assignesNoms: ['SGT KONE Ali', 'CPL DIALLO Ibrahim'],
        description: 'Ranger',
      );
      expect(deux.nomsDesAssignes, 'SGT KONE Ali et CPL DIALLO Ibrahim');
    });

    test('un service seul garde son libellé', () {
      const service = TacheActivite(
        id: '3',
        activiteId: '1',
        acteur: ActeurTache.garage,
        description: 'Sortir le car',
      );
      expect(service.assigneA, isNull);
      expect(service.nomsDesAssignes, '');
      expect(service.destinataire, ActeurTache.garage.label);
    });

    test('un service ET des personnes se lisent ensemble', () {
      const mixte = TacheActivite(
        id: '4',
        activiteId: '1',
        acteur: ActeurTache.garage,
        assignes: ['u1', 'u2'],
        assignesNoms: ['SGT KONE Ali', 'CPL DIALLO Ibrahim'],
        description: 'Sortir le car',
      );
      expect(
        mixte.destinataire,
        '${ActeurTache.garage.label} — SGT KONE Ali et CPL DIALLO Ibrahim',
      );
    });
  });
}
