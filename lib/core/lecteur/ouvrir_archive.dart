import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:xml/xml.dart';

/// Un .docx, un .pptx et un .xlsx sont la même chose : une archive ZIP de
/// fichiers XML, plus les images. Ce qui les distingue tient au nom des
/// pièces et à la grammaire de chacune — pas à la façon de les ouvrir.
///
/// Cette classe est donc commune aux trois lecteurs : elle ouvre l'archive
/// une fois, et répond aux questions qu'ils posent tous — quel est le texte
/// de cette pièce, quelles sont ses relations, où sont les images.
class ArchiveOffice {
  ArchiveOffice._(this._pieces);

  final Map<String, Uint8List> _pieces;

  /// Ouvre l'archive, ou lève une phrase écrite pour l'utilisateur.
  ///
  /// Un fichier tronqué par un téléchargement interrompu arrive ici, et
  /// `ZipDecoder` lève alors une exception dont le texte parle de octets et
  /// de signatures. Ce n'est pas ce que l'élève doit lire.
  factory ArchiveOffice.ouvrir(Uint8List octets) {
    late final Archive archive;
    try {
      archive = ZipDecoder().decodeBytes(octets);
    } catch (_) {
      throw Exception(
        'Ce fichier est illisible : il est incomplet, ou ce n\'est pas un '
        'document Office. Retéléchargez-le ; si cela se reproduit, '
        'signalez-le à votre instructeur.',
      );
    }
    final pieces = <String, Uint8List>{};
    for (final fichier in archive.files) {
      if (!fichier.isFile) continue;
      final contenu = fichier.content;
      if (contenu is List<int>) {
        pieces[fichier.name] = Uint8List.fromList(contenu);
      }
    }
    return ArchiveOffice._(pieces);
  }

  Uint8List? octetsDe(String chemin) => _pieces[chemin];

  bool contient(String chemin) => _pieces.containsKey(chemin);

  /// Les noms de pièces d'un dossier donné, triés par leur numéro quand ils
  /// en portent un.
  ///
  /// ⚠ L'ORDRE N'EST PAS CELUI DE L'ARCHIVE. PowerPoint range `slide10.xml`
  /// avant `slide2.xml` dès qu'on trie les noms comme du texte, et le cours
  /// se lirait dans le désordre. On trie donc sur le nombre.
  List<String> pieces(String prefixe, {required String suffixe}) {
    final noms =
        _pieces.keys
            .where((n) => n.startsWith(prefixe) && n.endsWith(suffixe))
            .toList()
          ..sort((a, b) {
            final na = _numero(a);
            final nb = _numero(b);
            if (na != null && nb != null) return na.compareTo(nb);
            return a.compareTo(b);
          });
    return noms;
  }

  static int? _numero(String nom) {
    final chiffres = RegExp(r'(\d+)\.[a-zA-Z]+$').firstMatch(nom);
    return chiffres == null ? null : int.tryParse(chiffres.group(1)!);
  }

  /// Le XML d'une pièce, ou `null` si elle manque.
  XmlDocument? xml(String chemin) {
    final octets = _pieces[chemin];
    if (octets == null) return null;
    try {
      return XmlDocument.parse(_texte(octets));
    } catch (_) {
      return null;
    }
  }

  /// Les relations d'une pièce : l'identifiant `rId3` vers le chemin de ce
  /// qu'il désigne, résolu depuis la racine de l'archive.
  ///
  /// Les images ne sont jamais nommées dans le document lui-même : il y
  /// renvoie par un identifiant, et c'est le fichier `_rels` voisin qui dit
  /// quel fichier de `media/` cela désigne.
  Map<String, String> relations(String cheminDeLaPiece) {
    final dossier = cheminDeLaPiece.contains('/')
        ? cheminDeLaPiece.substring(0, cheminDeLaPiece.lastIndexOf('/'))
        : '';
    final nom = cheminDeLaPiece.split('/').last;
    final rels = xml('${dossier.isEmpty ? '' : '$dossier/'}_rels/$nom.rels');
    if (rels == null) return const {};

    final resultat = <String, String>{};
    for (final r in rels.findAllElements('Relationship')) {
      final id = r.getAttribute('Id');
      final cible = r.getAttribute('Target');
      if (id == null || cible == null) continue;
      if (cible.startsWith('http')) continue; // un lien, pas une pièce
      resultat[id] = _resoudre(dossier, cible);
    }
    return resultat;
  }

  /// `../media/image1.png` vu depuis `ppt/slides` donne `ppt/media/image1.png`.
  static String _resoudre(String dossier, String cible) {
    if (cible.startsWith('/')) return cible.substring(1);
    final morceaux = [
      ...dossier.split('/').where((m) => m.isNotEmpty),
      ...cible.split('/'),
    ];
    final pile = <String>[];
    for (final m in morceaux) {
      if (m == '.') continue;
      if (m == '..') {
        if (pile.isNotEmpty) pile.removeLast();
        continue;
      }
      pile.add(m);
    }
    return pile.join('/');
  }

  /// Le XML d'Office est en UTF-8, mais un fichier produit par un vieil
  /// outil peut porter des octets invalides : `allowMalformed` remplace
  /// l'octet fautif par un losange plutôt que de refuser le document
  /// entier, car une seule lettre abîmée ne vaut pas un cours illisible.
  static String _texte(Uint8List octets) {
    final sansBom =
        octets.length >= 3 &&
            octets[0] == 0xEF &&
            octets[1] == 0xBB &&
            octets[2] == 0xBF
        ? octets.sublist(3)
        : octets;
    return utf8.decode(sansBom, allowMalformed: true);
  }
}
