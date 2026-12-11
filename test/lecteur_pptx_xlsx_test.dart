// Lire une présentation et un classeur dans l'application.
//
// Même raison que pour Word : l'élève reçoit des cours en .pptx et des
// tableaux en .xlsx, et rien ne doit sortir du téléphone pour qu'il les
// lise.
//
// Ce que ces épreuves tiennent : l'ordre des diapositives — PowerPoint
// nomme la dixième `slide10`, qui se range avant `slide2` dès qu'on trie
// comme du texte —, les notes du présentateur, où l'instructeur écrit
// souvent son cours, et le nettoyage du vide qu'Excel sème au bord de ses
// feuilles.
import 'dart:io';
import 'dart:typed_data';

import 'package:excel/excel.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sig_ensoa/core/lecteur/blocs.dart';
import 'package:sig_ensoa/core/lecteur/pptx.dart';
import 'package:sig_ensoa/core/lecteur/xlsx.dart';

Document _presentation() =>
    lirePptx(File('test/fixtures/lecteur/cours.pptx').readAsBytesSync());

/// Un classeur fabriqué à la volée : inutile de poser un fichier au dépôt
/// quand le paquet qui lit sait aussi écrire.
Uint8List _classeur() {
  final excel = Excel.createExcel();
  final feuille = excel['Effectif'];
  feuille.appendRow([TextCellValue('Division'), TextCellValue('Effectif')]);
  feuille.appendRow([TextCellValue('DFI'), IntCellValue(103)]);
  feuille.appendRow([TextCellValue('DFS'), IntCellValue(100)]);
  // Une ligne vide au bas, et une colonne vide à droite : Excel en sème.
  feuille.appendRow([TextCellValue(''), TextCellValue('')]);
  return Uint8List.fromList(excel.encode()!);
}

void main() {
  group('une présentation se lit', () {
    test('les diapositives gardent l\'ordre du cours', () {
      final separateurs = _presentation().blocs.whereType<Separateur>();

      // slide1, slide2, slide10 — et non slide1, slide10, slide2.
      expect(separateurs.map((s) => s.titre), [
        'Le tir au FAMAS',
        'Diapositive',
        'Conclusion',
      ]);
      expect(separateurs.map((s) => s.rang), [1, 2, 3]);
    });

    test('le titre ne se répète pas dans le corps', () {
      final corps = _presentation().blocs
          .whereType<Paragraphe>()
          .map((p) => p.texte);

      expect(corps, isNot(contains('Le tir au FAMAS')));
      // Le numéro de page non plus : il n'apprend rien.
      expect(corps, isNot(contains('1')));
    });

    test('le relief et le retrait des puces survivent', () {
      final puces = _presentation().blocs
          .whereType<Paragraphe>()
          .where((p) => p.puce)
          .toList();

      final position = puces.firstWhere((p) => p.texte.contains('Position'));
      expect(position.texte, 'Position couchée');
      expect(position.fragments.first.gras, isTrue);
      expect(position.fragments.last.gras, isFalse);

      final coude = puces.firstWhere((p) => p.texte.contains('Coude'));
      expect(coude.retrait, 1);
    });

    test('les notes du présentateur sont lues', () {
      // C'est souvent là qu'est le cours : la diapositive ne porte que des
      // mots-clés.
      final textes = _presentation().blocs
          .whereType<Paragraphe>()
          .map((p) => p.texte);

      expect(textes, contains('Insister sur l\'appui du coude.'));
      // Le numéro de page des notes ne remonte pas avec elles.
      expect(textes.where((t) => t.trim() == '1'), isEmpty);
    });

    test('l\'image et le tableau d\'une diapositive arrivent', () {
      final document = _presentation();

      final image = document.blocs.whereType<ImageIncluse>().single;
      expect(image.nom, 'ppt/media/image1.png');

      final tableau = document.blocs.whereType<TableauBloc>().single;
      expect(tableau.lignes, [
        ['Distance', '200 m'],
      ]);
    });

    test('un .pptx sans diapositive le dit en français', () {
      expect(
        () => lirePptx(
          File('test/fixtures/lecteur/cours.docx').readAsBytesSync(),
        ),
        throwsA(
          predicate(
            (e) => e.toString().contains('aucune diapositive'),
            'une phrase écrite pour l\'élève',
          ),
        ),
      );
    });
  });

  group('un classeur se lit', () {
    test('chaque feuille porte son nom et son tableau', () {
      final document = lireXlsx(_classeur());

      final feuilles = document.blocs.whereType<Separateur>();
      expect(feuilles.map((s) => s.titre), contains('Effectif'));

      final tableau = document.blocs
          .whereType<TableauBloc>()
          .firstWhere((t) => t.lignes.first.first == 'Division');
      expect(tableau.lignes, [
        ['Division', 'Effectif'],
        ['DFI', '103'],
        ['DFS', '100'],
      ]);
    });

    test('le vide du bord est retiré', () {
      final tableau = lireXlsx(_classeur()).blocs
          .whereType<TableauBloc>()
          .firstWhere((t) => t.lignes.first.first == 'Division');

      // La ligne vide ajoutée au bas a disparu, et toutes les lignes ont la
      // même largeur : un tableau en dents de scie ne s'afficherait pas.
      expect(tableau.lignes, hasLength(3));
      expect(tableau.lignes.map((l) => l.length).toSet(), {2});
    });

    test('un fichier qui n\'est pas un classeur le dit en français', () {
      expect(
        () => lireXlsx(Uint8List.fromList(List.filled(64, 7))),
        throwsA(
          predicate(
            (e) => e.toString().contains('illisible'),
            'une phrase écrite pour l\'élève',
          ),
        ),
      );
    });
  });
}
