// Une tâche quotidienne se confie à plusieurs personnes.
//
// Demande du 11/12/2026, après la même chose sur la tâche d'activité la
// veille. Les épreuves gardent ce qui se casserait le plus discrètement :
// une tâche qui n'attend plus que la première personne nommée, et une liste
// qui ne nomme qu'elle alors que quatre autres l'attendent aussi.
//
// ⚠ LA RÈGLE QUI COMMANDE TOUT : une tâche confiée à cinq personnes reste UNE
// SEULE TÂCHE, et le premier qui la coche la ferme pour les autres. Elle est
// écrite sous la liste du formulaire, avant l'envoi. Si vous la changez pour
// une ligne par personne, ce fichier doit tomber — ne le réparez pas sans
// avoir rouvert la question avec le commandement.
import 'package:flutter_test/flutter_test.dart';
import 'package:sig_ensoa/modules/logistique/data/models/oa.dart';
import 'package:sig_ensoa/modules/logistique/features/tasks/taches_vue.dart';

TacheQuotidienne _tache({
  String id = '1',
  required List<String> assignes,
  List<String> noms = const [],
  String? creePar = 'chef',
  String creeParNom = 'LCL DJAMA Yannick',
  DateTime? termineeLe,
  String? termineePar,
  String termineeParNom = '',
}) => TacheQuotidienne(
  id: id,
  description: 'Relire le planning des gardes',
  assignes: assignes,
  assignesNoms: noms,
  creePar: creePar,
  creeParNom: creeParNom,
  termineeLe: termineeLe,
  termineePar: termineePar,
  termineeParNom: termineeParNom,
);

List<LigneTache> _lignes(TacheQuotidienne q, {String? moi}) => construireLignes(
  taches: const [],
  mesTaches: const {},
  activites: const [],
  quotidiennes: [q],
  moi: moi,
);

void main() {
  group('la liste des noms', () {
    test('un seul nom se lit seul', () {
      expect(enumererNoms(['DUPONT']), 'DUPONT');
    });

    test('à deux, la phrase ne met pas de virgule', () {
      expect(enumererNoms(['DUPONT', 'MARTIN']), 'DUPONT et MARTIN');
    });

    test('à trois, la virgule sépare et « et » conclut', () {
      expect(
        enumererNoms(['DUPONT', 'MARTIN', 'DIALLO']),
        'DUPONT, MARTIN et DIALLO',
      );
    });

    // La base recopie un nom par destinataire, et il reste vide quand le
    // compte a disparu sans qu'aucun nom n'ait été gardé. Une virgule devant
    // du vide se verrait.
    test('les noms vides ne laissent pas de virgule orpheline', () {
      expect(enumererNoms(['DUPONT', '', '  ', 'DIALLO']), 'DUPONT et DIALLO');
      expect(enumererNoms(['', '']), '');
    });
  });

  group('une tâche quotidienne confiée à plusieurs', () {
    final aTrois = _tache(
      assignes: ['a', 'b', 'c'],
      noms: ['ADJ KONE', 'SGT BAMBA', 'CPL COULIBALY'],
    );

    test('ELLE ATTEND CHACUN, PAS SEULEMENT LE PREMIER', () {
      expect(aTrois.mAttend('a'), isTrue);
      expect(aTrois.mAttend('b'), isTrue);
      expect(aTrois.mAttend('c'), isTrue);
      expect(aTrois.mAttend('etranger'), isFalse);
      expect(aTrois.mAttend(null), isFalse);
    });

    test('le premier nommé reste celui que la base recopie', () {
      expect(aTrois.assigneA, 'a');
      expect(aTrois.assigneNom, 'ADJ KONE');
    });

    test('les noms se lisent en une phrase', () {
      expect(aTrois.nomsDesAssignes, 'ADJ KONE, SGT BAMBA et CPL COULIBALY');
    });

    // Une liste personnelle reste personnelle, y compris face à
    // l'administrateur : c'est `imputee` qui le dit, et les politiques de la
    // base s'appuient sur la même règle.
    test("une tâche qu'on s'écrit à soi seul n'est pas imputée", () {
      expect(_tache(assignes: ['chef'], creePar: 'chef').imputee, isFalse);
    });

    test('un seul autre nom suffit à la rendre imputée', () {
      expect(_tache(assignes: ['chef', 'b'], creePar: 'chef').imputee, isTrue);
      expect(_tache(assignes: ['b'], creePar: 'chef').imputee, isTrue);
    });
  });

  group('ce que la liste affiche', () {
    test('elle nomme tout le monde, pas le premier', () {
      final l = _lignes(
        _tache(assignes: ['a', 'b'], noms: ['ADJ KONE', 'SGT BAMBA']),
      ).single;
      expect(l.personne, 'ADJ KONE et SGT BAMBA');
    });

    test('elle me compte dedans même si je ne suis pas le premier', () {
      final l = _lignes(
        _tache(assignes: ['a', 'moi'], noms: ['ADJ KONE', 'SGT BAMBA']),
        moi: 'moi',
      ).single;
      expect(
        l.aMoi,
        isTrue,
        reason:
            'la tâche attend chacun ; la lire sur le seul premier nom '
            'la ferait disparaître de la liste de tous les autres',
      );
    });

    // La contrepartie de « une seule tâche » : sans ce détail, un second
    // destinataire referait un travail déjà fait.
    test('une fois faite, elle dit QUI l’a faite', () {
      final l = _lignes(
        _tache(
          assignes: ['a', 'b'],
          noms: ['ADJ KONE', 'SGT BAMBA'],
          termineeLe: DateTime(2026, 12, 11, 9),
          termineePar: 'b',
          termineeParNom: 'SGT BAMBA',
        ),
      ).single;
      expect(l.faite, isTrue);
      expect(l.detail, 'Faite par SGT BAMBA');
    });

    test("seule, elle dit plutôt de qui elle vient", () {
      final l = _lignes(
        _tache(assignes: ['moi'], noms: ['ADJ KONE'], creePar: 'chef'),
        moi: 'moi',
      ).single;
      expect(l.detail, 'De LCL DJAMA Yannick');
    });
  });
}
