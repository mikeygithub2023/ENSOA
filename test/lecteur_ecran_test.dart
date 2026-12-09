// L'écran qui ouvre un document, et ce qu'il fait d'un fichier qu'il ne
// connaît pas.
//
// Ce que ces épreuves tiennent : le cours s'affiche vraiment, le format est
// reconnu aux octets et non au nom du fichier — un instructeur renomme un
// .pptx en .pdf « pour que ça s'ouvre » —, et un format qu'on ne sait pas
// lire le dit en français au lieu d'une page blanche.
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sig_ensoa/core/lecteur/lecteur_document.dart';

Uint8List _docx() =>
    File('test/fixtures/lecteur/cours.docx').readAsBytesSync();
Uint8List _pptx() =>
    File('test/fixtures/lecteur/cours.pptx').readAsBytesSync();

Future<void> _ouvrir(
  WidgetTester tester, {
  required String nom,
  required Uint8List octets,
}) async {
  tester.view.physicalSize = const Size(420, 900);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(
    MaterialApp(
      home: LecteurDocument(
        nom: nom,
        octets: octets,
        sousTitre: 'Le combat en zone urbaine',
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  group('reconnaître un fichier', () {
    test('les octets priment sur le nom', () {
      // Un PDF renommé en .docx reste un PDF : le lecteur Word
      // s'étranglerait dessus, et l'élève lirait un message d'erreur sur un
      // fichier parfaitement lisible.
      final pdf = Uint8List.fromList([0x25, 0x50, 0x44, 0x46, 0x2D, 0x31]);
      expect(reconnaitre('cours.docx', pdf), FormatLu.pdf);

      final png = Uint8List.fromList([0x89, 0x50, 0x4E, 0x47, 0, 0, 0, 0]);
      expect(reconnaitre('schema.pdf', png), FormatLu.image);
    });

    test('les trois formats Office se distinguent par l\'extension', () {
      // Ils partagent la signature ZIP : seule l'extension tranche sans
      // ouvrir l'archive.
      expect(reconnaitre('cours.docx', _docx()), FormatLu.word);
      expect(reconnaitre('cours.pptx', _pptx()), FormatLu.powerpoint);
      expect(reconnaitre('etat.xlsx', _docx()), FormatLu.excel);
      expect(reconnaitre('archive.zip', _docx()), FormatLu.inconnu);
    });

    test('un fichier sans signature se juge sur son extension', () {
      final texte = Uint8List.fromList('Bonjour'.codeUnits);
      expect(reconnaitre('memento.txt', texte), FormatLu.texte);
      expect(reconnaitre('notes.md', texte), FormatLu.texte);
      expect(reconnaitre('bidule.xyz', texte), FormatLu.inconnu);
    });
  });

  group('l\'écran du lecteur', () {
    testWidgets('un cours Word s\'affiche vraiment', (tester) async {
      await _ouvrir(tester, nom: 'cours.docx', octets: _docx());

      expect(find.text('1. Généralités'), findsOneWidget);
      expect(find.text('Phase'), findsOneWidget);
      // Le titre du cours prime sur le nom du fichier dans la barre.
      expect(find.text('Le combat en zone urbaine'), findsWidgets);
    });

    testWidgets('la barre dit le format et le poids', (tester) async {
      await _ouvrir(tester, nom: 'cours.docx', octets: _docx());

      expect(find.textContaining('Document Word'), findsOneWidget);
      expect(find.textContaining('Ko'), findsOneWidget);
    });

    testWidgets('ce que le lecteur a laissé est annoncé', (tester) async {
      await _ouvrir(tester, nom: 'cours.docx', octets: _docx());

      // Le document porte une image au format EMF, que Flutter ne sait pas
      // peindre. L'élève doit le savoir : il réviserait sinon sur un cours
      // amputé sans s'en douter.
      expect(find.textContaining('ne sait pas afficher'), findsOneWidget);
    });

    testWidgets('un format inconnu le dit, sans page blanche', (
      tester,
    ) async {
      await _ouvrir(
        tester,
        nom: 'plan.dwg',
        octets: Uint8List.fromList(List.filled(32, 3)),
      );

      expect(find.textContaining('ne sait pas encore ouvrir'), findsOneWidget);
      expect(find.textContaining('DWG'), findsOneWidget);
      // Et l'écran dit ce qu'il sait lire, pour que l'élève puisse le
      // redemander dans un format utile.
      expect(find.textContaining('PowerPoint'), findsOneWidget);
    });

    testWidgets('un fichier abîmé le dit en français', (tester) async {
      await _ouvrir(
        tester,
        nom: 'cours.docx',
        octets: _docx().sublist(0, 300),
      );

      expect(find.textContaining('incomplet'), findsOneWidget);
      // Jamais de détail technique à l'écran.
      expect(find.textContaining('Exception'), findsNothing);
      expect(find.textContaining('zip'), findsNothing);
    });

    testWidgets('un mémento en texte se lit aussi', (tester) async {
      await _ouvrir(
        tester,
        nom: 'memento.md',
        octets: Uint8List.fromList(
          '# Le FAMAS\n\n- Calibre 5,56\n- Chargeur de 25\n\nFin.'.codeUnits,
        ),
      );

      expect(find.text('Le FAMAS'), findsOneWidget);
      expect(find.text('Calibre 5,56'), findsOneWidget);
      expect(find.text('Fin.'), findsOneWidget);
    });

    // Relevé sur le téléphone de l'utilisateur le 09/12/2026 : un fichier
    // sans octets, nommé .pdf, partait au moteur de rendu, qui échouait
    // sur « RangeError (length) … range is empty: 0 ». L'élève lisait un
    // message de repli qui parlait de mot de passe — c'est-à-dire une
    // fausse piste. Le vide se nomme maintenant, et avant d'essayer.
    testWidgets("un document VIDE dit qu'il est vide", (tester) async {
      await _ouvrir(tester, nom: 'cours.pdf', octets: Uint8List(0));

      expect(find.textContaining('vide'), findsOneWidget);
      expect(find.textContaining('déposer à nouveau'), findsOneWidget);
      // La fausse piste ne doit plus paraître.
      expect(find.textContaining('mot de passe'), findsNothing);
      // Et jamais le texte de l'erreur technique.
      expect(find.textContaining('RangeError'), findsNothing);
    });
  });
}
