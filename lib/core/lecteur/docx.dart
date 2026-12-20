import 'dart:typed_data';

import 'package:xml/xml.dart';

import 'blocs.dart';
import 'ouvrir_archive.dart';

/// Lit un document Word (.docx) et le réduit à ce qui se lit.
///
/// Le corps du document est dans `word/document.xml`. Sa grammaire est
/// simple une fois admis que Word décrit du texte, pas une page :
///
///  - `w:p` est un paragraphe ; son style (`w:pStyle`) dit s'il s'agit d'un
///    titre, et `w:numPr` s'il appartient à une liste ;
///  - `w:r` est un fragment de relief constant, `w:t` son texte ;
///  - `w:tbl` est un tableau, `w:tr` ses lignes, `w:tc` ses cellules ;
///  - une image n'est pas nommée : le document renvoie à `rId7`, et c'est
///    `word/_rels/document.xml.rels` qui dit quel fichier de `word/media`
///    cela désigne.
///
/// ⚠ CE QUI N'EST PAS RENDU, et pourquoi c'est assumé : la pagination, les
/// colonnes, les polices, les couleurs, les en-têtes et pieds de page, les
/// notes de bas de page, les zones de texte flottantes. Un téléphone ne
/// pagine pas en A4, et un cours lu en colonnes sur six centimètres de large
/// serait illisible. Nous rendons le texte, son relief, son ordre et ses
/// images — ce qu'un élève doit réviser.
Document lireDocx(Uint8List octets) {
  final archive = ArchiveOffice.ouvrir(octets);
  final xml = archive.xml('word/document.xml');
  if (xml == null) {
    throw Exception(
      'Ce fichier porte l\'extension .docx mais ne contient pas de document '
      'Word. Il a peut-être été renommé ; demandez l\'original à votre '
      'instructeur.',
    );
  }

  final relations = archive.relations('word/document.xml');
  final lecteur = _LecteurDocx(archive, relations);

  final corps = xml.findAllElements('body', namespace: '*').firstOrNull;
  if (corps == null) return const Document([]);

  final blocs = <Bloc>[];
  for (final enfant in corps.childElements) {
    switch (enfant.localName) {
      case 'p':
        final bloc = lecteur.paragraphe(enfant);
        if (bloc != null) blocs.add(bloc);
      case 'tbl':
        final tableau = lecteur.tableau(enfant);
        if (tableau != null) blocs.add(tableau);
      case 'sdt':
        // Un bloc de contenu structuré — sommaire, champ de formulaire. Son
        // contenu réel est dans `sdtContent`, un cran plus bas.
        final contenu = enfant
            .findElements('sdtContent', namespace: '*')
            .firstOrNull;
        if (contenu == null) continue;
        for (final petit in contenu.childElements) {
          if (petit.localName == 'p') {
            final bloc = lecteur.paragraphe(petit);
            if (bloc != null) blocs.add(bloc);
          } else if (petit.localName == 'tbl') {
            final tableau = lecteur.tableau(petit);
            if (tableau != null) blocs.add(tableau);
          }
        }
    }
  }

  return Document(blocs, avertissements: lecteur.avertissements);
}

class _LecteurDocx {
  _LecteurDocx(this._archive, this._relations);

  final ArchiveOffice _archive;
  final Map<String, String> _relations;
  final avertissements = <String>[];

  /// Un paragraphe, ou `null` s'il ne porte rien — Word en sème des vides
  /// partout, et les rendre creuserait des trous dans la lecture.
  ///
  /// Un paragraphe peut cependant ne porter qu'une image : il n'est alors
  /// pas vide, et c'est l'image qui devient le bloc.
  Bloc? paragraphe(XmlElement p) {
    final images = _images(p);
    final fragments = _fragments(p);
    final texte = fragments.map((f) => f.texte).join().trim();

    if (texte.isEmpty) {
      if (images.isEmpty) return null;
      return images.first;
    }

    final niveau = _niveauDeTitre(p);
    if (niveau != null) return Titre(texte, niveau: niveau);

    return Paragraphe(
      _recoller(fragments),
      puce: _estEnListe(p),
      retrait: _profondeurDeListe(p),
    );
  }

  TableauBloc? tableau(XmlElement tbl) {
    final lignes = <List<String>>[];
    for (final tr in tbl.findElements('tr', namespace: '*')) {
      final cellules = <String>[];
      for (final tc in tr.findElements('tc', namespace: '*')) {
        final morceaux = <String>[];
        for (final p in tc.findAllElements('p', namespace: '*')) {
          final texte = _fragments(p).map((f) => f.texte).join().trim();
          if (texte.isNotEmpty) morceaux.add(texte);
        }
        cellules.add(morceaux.join('\n'));
      }
      if (cellules.isNotEmpty) lignes.add(cellules);
    }
    if (lignes.isEmpty) return null;
    return TableauBloc(lignes);
  }

  /// Les fragments d'un paragraphe, relief compris.
  List<Fragment> _fragments(XmlElement p) {
    final fragments = <Fragment>[];
    for (final r in p.findElements('r', namespace: '*')) {
      final proprietes = r.findElements('rPr', namespace: '*').firstOrNull;
      final gras = _actif(proprietes, 'b');
      final italique = _actif(proprietes, 'i');
      final souligne = _souligne(proprietes);

      for (final morceau in r.childElements) {
        switch (morceau.localName) {
          case 't':
            fragments.add(
              Fragment(
                morceau.innerText,
                gras: gras,
                italique: italique,
                souligne: souligne,
              ),
            );
          case 'tab':
            fragments.add(const Fragment('\t'));
          case 'br':
            fragments.add(const Fragment('\n'));
        }
      }
    }
    return fragments;
  }

  /// Word découpe une phrase en autant de fragments qu'elle a subi de
  /// corrections : « Bonjour » peut arriver en « Bon », « jo », « ur ». On
  /// recolle ce qui a le même relief, sans quoi le rendu multiplierait les
  /// `TextSpan` sans raison.
  List<Fragment> _recoller(List<Fragment> fragments) {
    final sortie = <Fragment>[];
    for (final f in fragments) {
      if (sortie.isNotEmpty && sortie.last.memeRelief(f)) {
        final dernier = sortie.removeLast();
        sortie.add(
          Fragment(
            dernier.texte + f.texte,
            gras: dernier.gras,
            italique: dernier.italique,
            souligne: dernier.souligne,
          ),
        );
      } else {
        sortie.add(f);
      }
    }
    return sortie;
  }

  /// Les images d'un paragraphe, lues par leur relation.
  List<ImageIncluse> _images(XmlElement p) {
    final sortie = <ImageIncluse>[];
    for (final blip in p.findAllElements('blip', namespace: '*')) {
      final id =
          blip.getAttribute('r:embed') ??
          blip.getAttribute('embed', namespace: '*');
      if (id == null) continue;
      final chemin = _relations[id];
      if (chemin == null) continue;
      final octets = _archive.octetsDe(chemin);
      if (octets == null) {
        avertissements.add('Une image du document est introuvable.');
        continue;
      }
      if (!_affichable(chemin)) {
        avertissements.add(
          'Une image du document est dans un format que l\'application ne '
          'sait pas afficher.',
        );
        continue;
      }
      sortie.add(ImageIncluse(octets, nom: chemin));
    }
    return sortie;
  }

  /// Word accepte le format EMF et WMF, dessins de vecteurs propres à
  /// Windows que Flutter ne sait pas peindre.
  static bool _affichable(String chemin) {
    final bas = chemin.toLowerCase();
    return bas.endsWith('.png') ||
        bas.endsWith('.jpg') ||
        bas.endsWith('.jpeg') ||
        bas.endsWith('.gif') ||
        bas.endsWith('.bmp') ||
        bas.endsWith('.webp');
  }

  /// `<w:b/>` vaut vrai ; `<w:b w:val="0"/>` vaut faux. Word écrit les deux.
  static bool _actif(XmlElement? proprietes, String nom) {
    final element = proprietes?.findElements(nom, namespace: '*').firstOrNull;
    if (element == null) return false;
    final valeur =
        element.getAttribute('w:val') ??
        element.getAttribute('val', namespace: '*');
    return valeur != '0' && valeur != 'false' && valeur != 'none';
  }

  static bool _souligne(XmlElement? proprietes) {
    final u = proprietes?.findElements('u', namespace: '*').firstOrNull;
    if (u == null) return false;
    final valeur =
        u.getAttribute('w:val') ?? u.getAttribute('val', namespace: '*');
    return valeur != null && valeur != 'none';
  }

  /// Le degré de titre, ou `null` si ce paragraphe n'en est pas un.
  ///
  /// Le style s'appelle `Heading1` en anglais, `Titre1` en français, et
  /// `Ttulo1` sous d'autres versions : on ne se fie donc pas au nom entier
  /// mais au chiffre qui le termine, précédé d'un mot de titre.
  static int? _niveauDeTitre(XmlElement p) {
    final pPr = p.findElements('pPr', namespace: '*').firstOrNull;
    final style = pPr?.findElements('pStyle', namespace: '*').firstOrNull;
    final valeur =
        style?.getAttribute('w:val') ??
        style?.getAttribute('val', namespace: '*');
    if (valeur == null) return null;

    final bas = valeur.toLowerCase();
    final estTitre =
        bas.startsWith('heading') ||
        bas.startsWith('titre') ||
        bas.startsWith('ttulo') ||
        bas.startsWith('title');
    if (!estTitre) return null;

    final chiffre = RegExp(r'(\d+)$').firstMatch(bas);
    if (chiffre == null) return 1; // « Title » : le titre du document
    final niveau = int.tryParse(chiffre.group(1)!) ?? 1;
    return niveau.clamp(1, 3);
  }

  static bool _estEnListe(XmlElement p) {
    final pPr = p.findElements('pPr', namespace: '*').firstOrNull;
    return pPr?.findElements('numPr', namespace: '*').isNotEmpty ?? false;
  }

  static int _profondeurDeListe(XmlElement p) {
    final pPr = p.findElements('pPr', namespace: '*').firstOrNull;
    final numPr = pPr?.findElements('numPr', namespace: '*').firstOrNull;
    final ilvl = numPr?.findElements('ilvl', namespace: '*').firstOrNull;
    final valeur =
        ilvl?.getAttribute('w:val') ??
        ilvl?.getAttribute('val', namespace: '*');
    return (int.tryParse(valeur ?? '0') ?? 0).clamp(0, 4);
  }
}

extension _Premier<T> on Iterable<T> {
  T? get firstOrNull => isEmpty ? null : first;
}
