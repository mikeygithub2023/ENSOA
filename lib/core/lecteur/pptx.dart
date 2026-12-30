import 'dart:typed_data';

import 'package:xml/xml.dart';

import 'blocs.dart';
import 'ouvrir_archive.dart';

/// Lit une présentation PowerPoint (.pptx), diapositive par diapositive.
///
/// Chaque diapositive est un fichier `ppt/slides/slideN.xml` dont le contenu
/// tient en deux sortes de formes : `p:sp`, une zone de texte, et `p:pic`,
/// une image. Le texte y est rangé comme dans Word, à d'autres noms près :
/// `a:p` pour le paragraphe, `a:r` pour le fragment, `a:t` pour le texte.
///
/// ⚠ CE N'EST PAS UNE PROJECTION. PowerPoint place ses formes au point près
/// sur une diapositive de proportions fixes ; nous rendons leur contenu l'un
/// sous l'autre, dans l'ordre du fichier. Les animations, les transitions,
/// les arrière-plans, les graphiques et les schémas SmartArt ne sont pas
/// rendus — et le lecteur prévient quand il en laisse.
///
/// LES NOTES DU PRÉSENTATEUR SONT LUES, parce que c'est souvent là que
/// l'instructeur écrit son cours, la diapositive ne portant que des
/// mots-clés. Les taire priverait l'élève de l'essentiel.
Document lirePptx(Uint8List octets) {
  final archive = ArchiveOffice.ouvrir(octets);
  final diapositives = archive.pieces('ppt/slides/', suffixe: '.xml');

  if (diapositives.isEmpty) {
    throw Exception(
      'Ce fichier porte l\'extension .pptx mais ne contient aucune '
      'diapositive. Il a peut-être été renommé ; demandez l\'original à '
      'votre instructeur.',
    );
  }

  final blocs = <Bloc>[];
  final avertissements = <String>{};

  for (var i = 0; i < diapositives.length; i++) {
    final chemin = diapositives[i];
    final xml = archive.xml(chemin);
    if (xml == null) {
      avertissements.add('La diapositive ${i + 1} est illisible.');
      continue;
    }
    final relations = archive.relations(chemin);
    final lecteur = _LecteurPptx(archive, relations);

    blocs.add(Separateur(lecteur.titreDe(xml) ?? 'Diapositive', rang: i + 1));
    blocs.addAll(lecteur.contenu(xml));

    final notes = _notesDe(archive, chemin);
    if (notes != null) {
      blocs.add(const Titre('Notes du présentateur', niveau: 3));
      blocs.add(Paragraphe([Fragment(notes)]));
    }

    avertissements.addAll(lecteur.avertissements);
  }

  return Document(blocs, avertissements: avertissements.toList());
}

/// Les notes attachées à une diapositive, ou `null`.
///
/// `slide3.xml` a pour notes `notesSlide3.xml` — PowerPoint ne garantit pas
/// cette correspondance de numéro, mais c'est ainsi qu'il l'écrit, et la
/// relation déclarée le confirme quand elle existe.
String? _notesDe(ArchiveOffice archive, String cheminDiapositive) {
  final numero = RegExp(r'slide(\d+)\.xml$').firstMatch(cheminDiapositive);
  if (numero == null) return null;

  final xml = archive.xml('ppt/notesSlides/notesSlide${numero.group(1)}.xml');
  if (xml == null) return null;

  final morceaux = <String>[];
  for (final forme in xml.findAllElements('sp', namespace: '*')) {
    // Le numéro de page figure parmi les formes des notes : il n'apprend
    // rien et briserait la lecture.
    if (_estUnePlaceholder(forme, 'sldNum')) continue;
    final texte = _texteDe(forme);
    if (texte.trim().isNotEmpty) morceaux.add(texte.trim());
  }
  final notes = morceaux.join('\n').trim();
  return notes.isEmpty ? null : notes;
}

class _LecteurPptx {
  _LecteurPptx(this._archive, this._relations);

  final ArchiveOffice _archive;
  final Map<String, String> _relations;
  final avertissements = <String>{};

  /// Le titre déclaré de la diapositive, quand elle en porte un.
  String? titreDe(XmlDocument xml) {
    for (final forme in xml.findAllElements('sp', namespace: '*')) {
      if (!_estUnePlaceholder(forme, 'title') &&
          !_estUnePlaceholder(forme, 'ctrTitle')) {
        continue;
      }
      final texte = _texteDe(forme).trim();
      if (texte.isNotEmpty) return texte;
    }
    return null;
  }

  /// Ce que porte la diapositive, hors son titre : textes et images, dans
  /// l'ordre du fichier.
  List<Bloc> contenu(XmlDocument xml) {
    final blocs = <Bloc>[];
    final arbre = xml.findAllElements('spTree', namespace: '*').firstOrNull;
    if (arbre == null) return blocs;

    for (final forme in arbre.descendantElements) {
      switch (forme.localName) {
        case 'sp':
          if (_estUnePlaceholder(forme, 'title') ||
              _estUnePlaceholder(forme, 'ctrTitle') ||
              _estUnePlaceholder(forme, 'sldNum')) {
            continue;
          }
          blocs.addAll(_paragraphesDe(forme));
        case 'pic':
          final image = _imageDe(forme);
          if (image != null) blocs.add(image);
        case 'graphicFrame':
          // Un graphique, un tableau ou un SmartArt. Le tableau se lit ;
          // le reste est un dessin que nous ne savons pas peindre.
          final tableau = _tableauDe(forme);
          if (tableau != null) {
            blocs.add(tableau);
          } else {
            avertissements.add(
              'Un graphique ou un schéma de la présentation n\'est pas '
              'affiché : l\'application ne sait pas le dessiner.',
            );
          }
      }
    }
    return blocs;
  }

  List<Bloc> _paragraphesDe(XmlElement forme) {
    final blocs = <Bloc>[];
    for (final p in forme.findAllElements('p', namespace: '*')) {
      final fragments = <Fragment>[];
      for (final r in p.findElements('r', namespace: '*')) {
        final pr = r.findElements('rPr', namespace: '*').firstOrNull;
        final texte = r
            .findElements('t', namespace: '*')
            .map((t) => t.innerText)
            .join();
        if (texte.isEmpty) continue;
        fragments.add(
          Fragment(
            texte,
            gras: _vrai(pr?.getAttribute('b')),
            italique: _vrai(pr?.getAttribute('i')),
            souligne: (pr?.getAttribute('u') ?? 'none') != 'none',
          ),
        );
      }
      if (fragments.isEmpty) continue;
      if (fragments.map((f) => f.texte).join().trim().isEmpty) continue;

      // Une diapositive est faite de listes : le niveau de retrait est écrit
      // sur le paragraphe, et c'est lui qui dit la profondeur.
      final niveau = int.tryParse(p.getAttribute('lvl') ?? '0') ?? 0;
      blocs.add(
        Paragraphe(fragments, puce: true, retrait: niveau.clamp(0, 4)),
      );
    }
    return blocs;
  }

  ImageIncluse? _imageDe(XmlElement pic) {
    final blip = pic.findAllElements('blip', namespace: '*').firstOrNull;
    final id =
        blip?.getAttribute('r:embed') ??
        blip?.getAttribute('embed', namespace: '*');
    if (id == null) return null;

    final chemin = _relations[id];
    if (chemin == null) return null;
    final octets = _archive.octetsDe(chemin);
    if (octets == null) {
      avertissements.add('Une image de la présentation est introuvable.');
      return null;
    }
    final bas = chemin.toLowerCase();
    final affichable =
        bas.endsWith('.png') ||
        bas.endsWith('.jpg') ||
        bas.endsWith('.jpeg') ||
        bas.endsWith('.gif') ||
        bas.endsWith('.bmp') ||
        bas.endsWith('.webp');
    if (!affichable) {
      avertissements.add(
        'Une image de la présentation est dans un format que l\'application '
        'ne sait pas afficher.',
      );
      return null;
    }
    return ImageIncluse(octets, nom: chemin);
  }

  TableauBloc? _tableauDe(XmlElement cadre) {
    final table = cadre.findAllElements('tbl', namespace: '*').firstOrNull;
    if (table == null) return null;

    final lignes = <List<String>>[];
    for (final tr in table.findElements('tr', namespace: '*')) {
      final cellules = [
        for (final tc in tr.findElements('tc', namespace: '*'))
          _texteDe(tc).trim(),
      ];
      if (cellules.isNotEmpty) lignes.add(cellules);
    }
    return lignes.isEmpty ? null : TableauBloc(lignes);
  }

  /// PowerPoint écrit `b="1"`, parfois `b="true"`.
  static bool _vrai(String? valeur) => valeur == '1' || valeur == 'true';
}

/// Cette forme tient-elle la place indiquée — le titre, le numéro de page ?
bool _estUnePlaceholder(XmlElement forme, String type) {
  final ph = forme.findAllElements('ph', namespace: '*').firstOrNull;
  return ph?.getAttribute('type') == type;
}

/// Tout le texte d'une forme, paragraphes séparés par un retour.
String _texteDe(XmlElement forme) {
  final lignes = <String>[];
  for (final p in forme.findAllElements('p', namespace: '*')) {
    final texte = p
        .findAllElements('t', namespace: '*')
        .map((t) => t.innerText)
        .join();
    lignes.add(texte);
  }
  return lignes.join('\n');
}

extension _Premier<T> on Iterable<T> {
  T? get firstOrNull => isEmpty ? null : first;
}
