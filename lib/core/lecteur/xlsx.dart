import 'dart:typed_data';

import 'package:excel/excel.dart';

import 'blocs.dart';

/// Lit un classeur Excel (.xlsx), feuille par feuille.
///
/// Le paquet `excel` était déjà au projet — il sert à l'import de l'état
/// nominatif et des listes de véhicules. Il connaît déjà le format, les
/// chaînes partagées et les dates : rien à réécrire ici, sinon la mise en
/// tableau.
///
/// ⚠ CE QUI N'EST PAS RENDU : les formules — nous montrons la valeur
/// calculée, enregistrée dans le fichier, et non la formule elle-même —, les
/// couleurs, les graphiques et les images posées sur la feuille. Les lignes
/// et colonnes entièrement vides au bas et à droite sont retirées : Excel en
/// déclare souvent des centaines, et sans cela le tableau se perdrait dans
/// le vide.
Document lireXlsx(Uint8List octets) {
  late final Excel classeur;
  try {
    classeur = Excel.decodeBytes(octets);
  } catch (_) {
    throw Exception(
      'Ce classeur est illisible : il est incomplet, ou ce n\'est pas un '
      'fichier Excel. Retéléchargez-le ; si cela se reproduit, signalez-le '
      'à votre instructeur.',
    );
  }

  final blocs = <Bloc>[];
  final avertissements = <String>[];
  var rang = 0;

  for (final entree in classeur.tables.entries) {
    final lignes = _lignesUtiles(entree.value.rows);
    rang += 1;
    blocs.add(Separateur(entree.key, rang: rang));

    if (lignes.isEmpty) {
      blocs.add(const Paragraphe([Fragment('Cette feuille est vide.')]));
      continue;
    }
    blocs.add(TableauBloc(lignes));
  }

  if (blocs.isEmpty) {
    throw Exception(
      'Ce classeur ne contient aucune feuille lisible. Demandez l\'original '
      'à votre instructeur.',
    );
  }

  return Document(blocs, avertissements: avertissements);
}

/// Les lignes du tableau, le vide du bord retiré.
List<List<String>> _lignesUtiles(List<List<Data?>> brutes) {
  final lignes = [
    for (final ligne in brutes) [for (final cellule in ligne) _texte(cellule)],
  ];

  // Les lignes vides du bas.
  while (lignes.isNotEmpty && lignes.last.every((c) => c.isEmpty)) {
    lignes.removeLast();
  }
  if (lignes.isEmpty) return const [];

  // Les colonnes vides de droite : on cherche la dernière colonne qu'une
  // ligne quelconque remplit.
  var largeur = 0;
  for (final ligne in lignes) {
    for (var c = ligne.length - 1; c >= 0; c--) {
      if (ligne[c].isNotEmpty) {
        if (c + 1 > largeur) largeur = c + 1;
        break;
      }
    }
  }
  if (largeur == 0) return const [];

  return [
    for (final ligne in lignes)
      [
        for (var c = 0; c < largeur; c++) c < ligne.length ? ligne[c] : '',
      ],
  ];
}

/// Le texte d'une cellule.
///
/// `TextCellValue` enferme un texte riche dont `toString()` rend la forme
/// interne ; les autres types se disent bien d'eux-mêmes.
String _texte(Data? cellule) {
  final valeur = cellule?.value;
  if (valeur == null) return '';
  if (valeur is TextCellValue) return valeur.value.text?.trim() ?? '';
  if (valeur is FormulaCellValue) return valeur.formula.trim();
  return valeur.toString().trim();
}
