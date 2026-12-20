// Lire un cours Word dans l'application, sans rien envoyer dehors.
//
// L'élève recevait ses cours en .docx et ne pouvait pas les ouvrir : le
// bouton téléchargeait les octets et les jetait. Plutôt que de confier le
// fichier à une application tierce — ou pire, à une visionneuse en ligne qui
// aurait expédié les cours de l'école chez un éditeur —, l'application lit
// elle-même le format.
//
// Ce que ces épreuves tiennent : le texte, son relief, son ordre, les
// listes, les tableaux et les images. Et surtout, ce que le lecteur ne sait
// pas rendre, il le DIT — un cours amputé en silence serait pire qu'un cours
// illisible.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sig_ensoa/core/lecteur/blocs.dart';
import 'package:sig_ensoa/core/lecteur/docx.dart';

Document _cours() =>
    lireDocx(File('test/fixtures/lecteur/cours.docx').readAsBytesSync());

/// Le texte de tous les blocs qui en portent, dans l'ordre.
List<String> _textes(Document d) => [
  for (final b in d.blocs)
    if (b is Titre) b.texte else if (b is Paragraphe) b.texte,
];

void main() {
  group('un cours Word se lit', () {
    test('les titres sont reconnus, en français comme en anglais', () {
      final blocs = _cours().blocs.whereType<Titre>().toList();

      expect(blocs.map((t) => t.texte), [
        'Le combat en zone urbaine',
        '1. Généralités',
        '1.1 Les appuis',
      ]);
      // « Title » est le titre du document, « Titre1 » et « Heading2 » sont
      // le même style nommé dans deux langues.
      expect(blocs.map((t) => t.niveau), [1, 1, 2]);
    });

    test('le relief d\'un mot survit à la lecture', () {
      final p = _cours().blocs.whereType<Paragraphe>().firstWhere(
        (p) => p.texte.startsWith('Le combat en localité'),
      );

      final gras = p.fragments.where((f) => f.gras).map((f) => f.texte);
      expect(gras, ['trois']);

      final souligne = p.fragments.where((f) => f.souligne);
      expect(souligne.single.texte, 'première');
      expect(souligne.single.italique, isTrue);

      // Le texte entier reste lisible d'un bloc, relief ou non.
      expect(
        p.texte,
        'Le combat en localité impose trois contraintes, et la première '
        'est la vue.',
      );
    });

    test('les fragments de même relief se recollent', () {
      // Word découpe une phrase à chaque correction orthographique : trois
      // morceaux dans le fichier, un seul fragment à l'arrivée.
      final p = _cours().blocs.whereType<Paragraphe>().firstWhere(
        (p) => p.texte.startsWith('Un paragraphe découpé'),
      );

      expect(p.fragments, hasLength(1));
      expect(p.texte, 'Un paragraphe découpé par le correcteur en trois '
          'morceaux.');
    });

    test('les listes gardent leur puce et leur profondeur', () {
      final puces = _cours().blocs
          .whereType<Paragraphe>()
          .where((p) => p.puce)
          .toList();

      expect(puces.map((p) => p.texte), [
        'Reconnaitre avant d\'engager',
        'De jour comme de nuit',
      ]);
      expect(puces.map((p) => p.retrait), [0, 1]);
    });

    test('le saut de ligne reste dans son paragraphe', () {
      final p = _cours().blocs.whereType<Paragraphe>().firstWhere(
        (p) => p.texte.startsWith('Un passage'),
      );
      expect(p.texte, 'Un passage à la ligne\ndans le même paragraphe.');
    });

    test('le tableau garde ses lignes et ses colonnes', () {
      final tableau = _cours().blocs.whereType<TableauBloc>().single;

      expect(tableau.lignes, [
        ['Phase', 'Durée'],
        ['Approche', '20 min'],
      ]);
    });

    test('l\'image du cours arrive avec ses octets', () {
      final images = _cours().blocs.whereType<ImageIncluse>().toList();

      // Deux images dans le fichier, mais l'une est un EMF — un dessin
      // propre à Windows que Flutter ne sait pas peindre.
      expect(images, hasLength(1));
      expect(images.single.nom, 'word/media/image1.png');
      expect(images.single.octets.length, greaterThan(8));
      // La signature PNG : les octets sont bien ceux de l'image, pas ceux
      // d'une pièce voisine.
      expect(images.single.octets.sublist(1, 4), [0x50, 0x4E, 0x47]);
    });

    test('ce qui n\'a pas pu être rendu est dit, non tu', () {
      final avertissements = _cours().avertissements;

      expect(avertissements, hasLength(1));
      expect(avertissements.single, contains('format'));
    });

    test('le bloc structuré n\'est pas perdu', () {
      // Un sommaire ou un champ de formulaire enferme son texte d'un cran
      // plus bas : sans le descendre, le paragraphe disparaîtrait.
      expect(
        _textes(_cours()),
        contains('Un bloc structuré, qui porte du texte lui aussi.'),
      );
    });

    test('les paragraphes vides ne creusent pas la lecture', () {
      // Le fichier en porte deux : un vide, un fait de trois espaces.
      expect(_textes(_cours()).where((t) => t.trim().isEmpty), isEmpty);
    });

    test('l\'ordre du document est celui de la lecture', () {
      final textes = _textes(_cours());
      expect(
        textes.indexOf('1. Généralités'),
        lessThan(textes.indexOf('1.1 Les appuis')),
      );
    });
  });

  group('un fichier qui n\'en est pas un', () {
    test('un .docx tronqué le dit en français', () {
      expect(
        () => lireDocx(File('test/fixtures/lecteur/cours.docx')
            .readAsBytesSync()
            .sublist(0, 400)),
        throwsA(
          predicate(
            (e) => e.toString().contains('incomplet'),
            'une phrase écrite pour l\'élève',
          ),
        ),
      );
    });
  });
}
