import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:printing/printing.dart';

import '../erreurs.dart';
import '../theme.dart';
import 'blocs.dart';
import 'docx.dart';
import 'pptx.dart';
import 'vue_document.dart';
import 'xlsx.dart';

/// Les formats que l'application sait ouvrir elle-même.
enum FormatLu { pdf, word, powerpoint, excel, image, texte, inconnu }

extension FormatLuLibelle on FormatLu {
  String get libelle => switch (this) {
    FormatLu.pdf => 'PDF',
    FormatLu.word => 'Document Word',
    FormatLu.powerpoint => 'Présentation PowerPoint',
    FormatLu.excel => 'Classeur Excel',
    FormatLu.image => 'Image',
    FormatLu.texte => 'Texte',
    FormatLu.inconnu => 'Format inconnu',
  };
}

/// Reconnaît le format d'un fichier.
///
/// ⚠ ON NE SE FIE PAS À L'EXTENSION SEULE. Un instructeur renomme un .pptx
/// en .pdf pour « que ça s'ouvre », ou dépose un fichier dont le nom a perdu
/// son extension en chemin. Les premiers octets, eux, ne mentent pas : on
/// les lit d'abord, et l'extension ne sert que lorsqu'ils ne tranchent pas —
/// les trois formats Office partageant la même signature ZIP.
FormatLu reconnaitre(String nom, Uint8List octets) {
  final extension = nom.toLowerCase().split('.').last;

  if (_commencePar(octets, [0x25, 0x50, 0x44, 0x46])) return FormatLu.pdf;
  if (_commencePar(octets, [0x89, 0x50, 0x4E, 0x47])) return FormatLu.image;
  if (_commencePar(octets, [0xFF, 0xD8, 0xFF])) return FormatLu.image;
  if (_commencePar(octets, [0x47, 0x49, 0x46, 0x38])) return FormatLu.image;

  // PK… : une archive ZIP, donc l'un des trois formats Office. Seule
  // l'extension les distingue sans ouvrir l'archive.
  if (_commencePar(octets, [0x50, 0x4B])) {
    return switch (extension) {
      'docx' || 'docm' || 'dotx' => FormatLu.word,
      'pptx' || 'pptm' || 'potx' => FormatLu.powerpoint,
      'xlsx' || 'xlsm' || 'xltx' => FormatLu.excel,
      _ => FormatLu.inconnu,
    };
  }

  return switch (extension) {
    'pdf' => FormatLu.pdf,
    'txt' || 'md' || 'csv' || 'log' => FormatLu.texte,
    'png' || 'jpg' || 'jpeg' || 'gif' || 'bmp' || 'webp' => FormatLu.image,
    _ => FormatLu.inconnu,
  };
}

bool _commencePar(Uint8List octets, List<int> signature) {
  if (octets.length < signature.length) return false;
  for (var i = 0; i < signature.length; i++) {
    if (octets[i] != signature[i]) return false;
  }
  return true;
}

/// Lit un document, dans l'application et hors connexion.
///
/// L'élève reçoit ses cours en Word, en PowerPoint, en PDF ; il les lit ici,
/// sans qu'aucun fichier ne quitte l'appareil. C'est ce qui a décidé de la
/// façon de faire : une visionneuse en ligne aurait exigé d'envoyer chaque
/// cours de l'école chez un éditeur, et confier le fichier à une autre
/// application aurait supposé qu'il y en ait une d'installée.
///
/// L'écran est le même dans les deux applications, celle des cadres et celle
/// de l'élève : un cours mal rendu l'est pour les deux, et se corrige une
/// fois.
class LecteurDocument extends StatefulWidget {
  const LecteurDocument({
    super.key,
    required this.nom,
    required this.octets,
    this.sousTitre,
  });

  /// Le nom du fichier, tel qu'il a été déposé — il porte l'extension, et
  /// sert de titre à l'écran.
  final String nom;
  final Uint8List octets;

  /// Le titre du cours, affiché sous le nom du fichier.
  final String? sousTitre;

  @override
  State<LecteurDocument> createState() => _LecteurDocumentState();
}

class _LecteurDocumentState extends State<LecteurDocument> {
  late final FormatLu _format = reconnaitre(widget.nom, widget.octets);

  /// La lecture est faite une fois, hors du `build` : analyser un .docx de
  /// cent pages à chaque reconstruction figerait le défilement.
  late final Future<Document>? _document = switch (_format) {
    FormatLu.word => Future(() => lireDocx(widget.octets)),
    FormatLu.powerpoint => Future(() => lirePptx(widget.octets)),
    FormatLu.excel => Future(() => lireXlsx(widget.octets)),
    FormatLu.texte => Future(() => _lireTexte(widget.octets)),
    _ => null,
  };

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.cardBg,
      appBar: AppBar(
        backgroundColor: AppColors.navy,
        foregroundColor: Colors.white,
        titleSpacing: 0,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              widget.sousTitre ?? widget.nom,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
            ),
            Text(
              '${_format.libelle} · ${_poids(widget.octets.length)}',
              style: const TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w500,
                color: AppColors.blueSoft,
              ),
            ),
          ],
        ),
      ),
      body: _corps(),
    );
  }

  Widget _corps() {
    // UN FICHIER VIDE EST LE CAS LE PLUS TROMPEUR, et il arrive : le
    // dépôt a échoué, ou l'objet déposé a été écrasé par une version
    // sans octets. L'extension dit encore « .pdf », le lecteur essaie,
    // et le moteur de rendu échoue sur une erreur d'indice que personne
    // ne peut interpréter — relevée sur le téléphone le 09/12/2026 :
    //   RangeError (length): Invalid value: Valid value range is empty: 0
    //   #0  PdfPreviewRaster._raster (package:printing/.../raster.dart)
    // On tranche AVANT d'essayer, et on dit quoi faire.
    if (widget.octets.isEmpty) {
      return const _Echec(
        message:
            "Ce document est vide : il ne contient aucun octet. Le "
            "dépôt n'a pas abouti, ou le fichier a été remplacé par une "
            "version vide. Demandez à votre instructeur de le déposer à "
            "nouveau.",
      );
    }

    if (_format == FormatLu.pdf) {
      // ⚠ CE N'EST PAS `PdfPreview` DU PAQUET `printing`, ET C'EST
      // VOULU. Sa visionneuse n'agrandit une page qu'après un double
      // appui, geste que personne ne devine : le pincement, lui, n'y
      // fait rien. Un élève qui veut lire la légende d'un croquis
      // pince, n'obtient rien, et conclut que le lecteur ne zoome pas.
      // Ici, LE ZOOM EST EN PLACE DÈS L'OUVERTURE : on pince, on
      // glisse, sans rien apprendre au préalable.
      return _VuePdf(
        octets: widget.octets,
        poids: _poids(widget.octets.length),
      );
    }

    if (_format == FormatLu.image) {
      return InteractiveViewer(
        maxScale: 6,
        child: Center(
          child: Image.memory(
            widget.octets,
            errorBuilder: (context, _, _) =>
                const _Echec(message: 'Cette image n\'a pas pu être affichée.'),
          ),
        ),
      );
    }

    final lecture = _document;
    if (lecture == null) {
      return _Echec(
        message:
            'L\'application ne sait pas encore ouvrir ce type de fichier '
            '(${widget.nom.split('.').last.toUpperCase()}). Elle lit le PDF, '
            'le Word, le PowerPoint, l\'Excel, les images et le texte. '
            'Signalez-le à votre instructeur pour qu\'il le dépose dans un '
            'de ces formats.',
      );
    }

    return FutureBuilder<Document>(
      future: lecture,
      builder: (context, instantane) {
        if (instantane.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        final erreur = instantane.error;
        if (erreur != null) {
          return _Echec(message: messageErreur(erreur));
        }
        return VueDocument(document: instantane.data!);
      },
    );
  }

  /// Un fichier texte, décodé en UTF-8 tolérant puis rendu paragraphe par
  /// paragraphe. Les lignes commençant par `#` ou `-` sont celles du
  /// Markdown : les reconnaître coûte trois lignes et rend un mémento
  /// lisible.
  static Document _lireTexte(Uint8List octets) {
    final texte = utf8.decode(octets, allowMalformed: true);
    final blocs = <Bloc>[];
    for (final ligne in texte.split(RegExp(r'\r?\n'))) {
      final nette = ligne.trimRight();
      if (nette.trim().isEmpty) continue;

      final titre = RegExp(r'^(#{1,3})\s+(.*)$').firstMatch(nette);
      if (titre != null) {
        blocs.add(Titre(titre.group(2)!, niveau: titre.group(1)!.length));
        continue;
      }
      final puce = RegExp(r'^\s*[-*+]\s+(.*)$').firstMatch(nette);
      if (puce != null) {
        blocs.add(Paragraphe([Fragment(puce.group(1)!)], puce: true));
        continue;
      }
      blocs.add(Paragraphe([Fragment(nette)]));
    }
    return Document(blocs);
  }

  static String _poids(int octets) {
    if (octets < 1024) return '$octets o';
    if (octets < 1024 * 1024) return '${(octets / 1024).round()} Ko';
    return '${(octets / (1024 * 1024)).toStringAsFixed(1)} Mo';
  }
}

/// Une page rendue, prête à être peinte.
class _PagePdf {
  const _PagePdf(this.png, this.largeur, this.hauteur);

  final Uint8List png;
  final int largeur;
  final int hauteur;
}

/// Le PDF, agrandissable d'emblée.
///
/// Les pages sont rendues en images, empilées, et l'ensemble est confié à
/// un `InteractiveViewer` SANS CONTRAINTE : il assure à la fois le
/// défilement vertical et le déplacement latéral une fois agrandi. Un seul
/// geste à connaître, le pincement, et il est celui que tout le monde
/// essaie en premier.
class _VuePdf extends StatefulWidget {
  const _VuePdf({required this.octets, required this.poids});

  final Uint8List octets;
  final String poids;

  @override
  State<_VuePdf> createState() => _VuePdfState();
}

class _VuePdfState extends State<_VuePdf> {
  Future<List<_PagePdf>>? _rendu;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _rendu ??= _rasteriser();
  }

  /// ⚠ LA DÉFINITION SE CHOISIT D'APRÈS LE NOMBRE DE PAGES, et ce n'est
  /// pas un raffinement : toutes les pages rendues tiennent en mémoire en
  /// même temps. Une page A4 à 195 points par pouce pèse une quinzaine de
  /// mégaoctets ; un cours de cinquante pages à cette finesse ferait tomber
  /// un téléphone modeste. On compte donc les pages par une passe à très
  /// basse définition — rapide et sans coût — avant de décider.
  Future<List<_PagePdf>> _rasteriser() async {
    var nombre = 0;
    await for (final _ in Printing.raster(widget.octets, dpi: 12)) {
      nombre++;
    }
    final dpi = nombre <= 8
        ? 195.0
        : nombre <= 25
        ? 130.0
        : 100.0;

    final pages = <_PagePdf>[];
    await for (final page in Printing.raster(widget.octets, dpi: dpi)) {
      pages.add(_PagePdf(await page.toPng(), page.width, page.height));
    }
    return pages;
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<_PagePdf>>(
      future: _rendu,
      builder: (context, instantane) {
        if (instantane.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        if (instantane.hasError || (instantane.data?.isEmpty ?? true)) {
          return _Echec(
            message:
                "Ce PDF n'a pas pu être affiché (${widget.poids}). Il est "
                "tronqué, protégé par un mot de passe, ou ce n'est pas un "
                "PDF malgré son nom. Signalez-le à votre instructeur avec le "
                "nom du fichier.",
          );
        }

        final pages = instantane.data!;
        return LayoutBuilder(
          builder: (context, contraintes) {
            final largeur = contraintes.maxWidth;
            // ⚠ LE FOND EST SOMBRE, ET LES PAGES PORTENT UNE OMBRE. Sans
            // cela, une page blanche posée sur un fond blanc se fond dans la
            // suivante : le lecteur ne voit plus où l'une finit et où l'autre
            // commence, et croit lire un seul rouleau. Relevé le 09/12/2026.
            return ColoredBox(
              color: AppColors.navy,
              child: InteractiveViewer(
                // `constrained: false` est la clé : sans lui, la pile de
                // pages serait bridée à la taille de l'écran et le
                // déplacement n'aurait nulle part où aller.
                constrained: false,
                minScale: 1,
                maxScale: 6,
                boundaryMargin: const EdgeInsets.all(40),
                child: SizedBox(
                  width: largeur,
                  child: Column(
                    children: [
                      for (var i = 0; i < pages.length; i++) ...[
                        const SizedBox(height: 14),
                        _Page(
                          page: pages[i],
                          largeur: largeur,
                          numero: i + 1,
                          total: pages.length,
                        ),
                      ],
                      const SizedBox(height: 18),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }
}

/// Une page, détachée de sa voisine.
class _Page extends StatelessWidget {
  const _Page({
    required this.page,
    required this.largeur,
    required this.numero,
    required this.total,
  });

  final _PagePdf page;
  final double largeur;
  final int numero;
  final int total;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Container(
          width: largeur,
          height: largeur * page.hauteur / page.largeur,
          decoration: const BoxDecoration(
            color: Colors.white,
            boxShadow: [
              BoxShadow(
                color: Color(0x66000000),
                blurRadius: 10,
                offset: Offset(0, 3),
              ),
            ],
          ),
          child: Image.memory(
            page.png,
            fit: BoxFit.fill,
            filterQuality: FilterQuality.medium,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          'Page $numero sur $total',
          style: const TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w600,
            height: 1.35,
            leadingDistribution: TextLeadingDistribution.even,
            color: AppColors.blueSoft,
          ),
        ),
      ],
    );
  }
}

class _Echec extends StatelessWidget {
  const _Echec({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.description_outlined,
              size: 42,
              color: AppColors.inkMuted,
            ),
            const SizedBox(height: 14),
            Text(
              message,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 13.5,
                height: 1.5,
                color: AppColors.inkMuted,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
