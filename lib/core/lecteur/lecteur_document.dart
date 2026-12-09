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
      // `PdfPreview` rend les pages l'une après l'autre, à la demande : un
      // cours de deux cents pages ne tient pas en mémoire d'un bloc.
      return PdfPreview(
        build: (format) => widget.octets,
        useActions: false,
        canChangePageFormat: false,
        canChangeOrientation: false,
        canDebug: false,
        loadingWidget: const Center(child: CircularProgressIndicator()),
        onError: (context, erreur) => _Echec(
          message:
              "Ce PDF n'a pas pu être affiché "
              "(${_poids(widget.octets.length)}). Il est tronqué, protégé "
              "par un mot de passe, ou ce n'est pas un PDF malgré son nom. "
              "Signalez-le à votre instructeur avec le nom du fichier.",
        ),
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
