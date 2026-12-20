// Importer un support de cours et en faire proposer un QCM.
//
// Ce que cet écran doit tenir, et qui n'est pas évident :
//
//  - **Il ne promet pas un QCM, il propose des questions.** Le mot compte.
//    L'instructeur les relit, les corrige, en jette, et c'est lui qui
//    enregistre. Rien ne part en base d'ici.
//  - **Il dit où va le document.** Son texte sort de l'école vers le
//    prestataire qui fait tourner le modèle. Un instructeur a le droit de
//    le savoir avant de cliquer, pas après.
//  - **Il refuse tôt ce qui sera refusé tard.** Le format et le poids se
//    vérifient sur le poste : rien ne sert d'envoyer dix mégaoctets pour
//    s'entendre dire au bout de la ligne que c'est un .doc.

import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:sig_ensoa/core/erreurs.dart';
import 'package:sig_ensoa/core/theme.dart' hide AlertLevel, AlertLevelColor;
import 'data/qcm_ia_repository.dart';
import 'providers/cours_providers.dart';

/// Ouvre l'import. Rend les questions proposées, ou `null` si l'instructeur
/// a renoncé.
Future<List<QuestionProposee>?> showQcmImportDialog(BuildContext context) {
  return showDialog<List<QuestionProposee>>(
    context: context,
    builder: (context) => Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      insetPadding: const EdgeInsets.all(24),
      child: const _QcmImportDialog(),
    ),
  );
}

class _QcmImportDialog extends ConsumerStatefulWidget {
  const _QcmImportDialog();

  @override
  ConsumerState<_QcmImportDialog> createState() => _QcmImportDialogState();
}

class _QcmImportDialogState extends ConsumerState<_QcmImportDialog> {
  final TextEditingController _consigneCtrl = TextEditingController();

  Uint8List? _octets;
  String? _nom;
  int _nombre = 10;
  bool _enCours = false;
  String? _erreur;

  @override
  void dispose() {
    _consigneCtrl.dispose();
    super.dispose();
  }

  String get _formatsLisibles => extensionsDocument
      .map((e) => '.$e')
      .join(', ');

  Future<void> _choisirFichier() async {
    final resultat = await FilePicker.platform.pickFiles(
      withData: true,
      type: FileType.custom,
      allowedExtensions: extensionsDocument,
    );
    if (resultat == null) return;
    final fichier = resultat.files.single;
    final octets = fichier.bytes;

    if (octets == null) {
      setState(() => _erreur = 'Ce fichier n\'a pas pu être lu.');
      return;
    }
    // Le sélecteur filtre déjà, mais un fichier glissé ou un format tapé à
    // la main passe outre sur certaines plateformes.
    final extension = fichier.name.contains('.')
        ? fichier.name.split('.').last.toLowerCase()
        : '';
    if (!extensionsDocument.contains(extension)) {
      setState(
        () => _erreur =
            'Format non pris en charge. Importez un fichier $_formatsLisibles.',
      );
      return;
    }
    if (octets.length > maxOctetsDocument) {
      final mo = (octets.length / 1048576).toStringAsFixed(1);
      setState(
        () => _erreur =
            'Ce document pèse $mo Mo ; la limite est de '
            '${maxOctetsDocument ~/ 1048576} Mo.',
      );
      return;
    }

    setState(() {
      _octets = octets;
      _nom = fichier.name;
      _erreur = null;
    });
  }

  Future<void> _proposer() async {
    final octets = _octets;
    final nom = _nom;
    if (octets == null || nom == null) return;

    setState(() {
      _enCours = true;
      _erreur = null;
    });
    try {
      final propose = await ref
          .read(qcmIaRepositoryProvider)
          .proposer(
            nom: nom,
            octets: octets,
            nombre: _nombre,
            consigne: _consigneCtrl.text,
          );
      if (!mounted) return;
      final messenger = ScaffoldMessenger.of(context);
      Navigator.of(context).pop(propose.questions);
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            '${propose.questions.length} question(s) proposée(s). '
            'Relisez-les avant d\'enregistrer.'
            '${propose.tronque ? ' Le document était trop long : sa fin '
                'n\'a pas été lue.' : ''}',
          ),
          backgroundColor: AppColors.success,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _enCours = false;
        _erreur = messageErreur(e);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final taille = MediaQuery.of(context).size;
    final largeur = taille.width - 48 < 580 ? taille.width - 48 : 580.0;

    return SizedBox(
      width: largeur,
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'Proposer un QCM depuis un document',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: AppColors.ink,
                    ),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close),
                  onPressed: _enCours
                      ? null
                      : () => Navigator.of(context).pop(),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              'Le support de cours est lu, et des questions vous sont '
              'proposées. Rien n\'est enregistré : vous les relisez, vous '
              'les corrigez, et c\'est vous qui validez le QCM.',
              style: TextStyle(fontSize: 13, color: AppColors.inkMuted),
            ),
            const SizedBox(height: 20),
            _ChoixDocument(
              nom: _nom,
              formats: _formatsLisibles,
              onChoisir: _enCours ? null : _choisirFichier,
            ),
            const SizedBox(height: 20),
            Text(
              'Nombre de questions souhaité : $_nombre',
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            Slider(
              value: _nombre.toDouble(),
              min: 3,
              max: 30,
              divisions: 27,
              label: '$_nombre',
              onChanged: _enCours
                  ? null
                  : (v) => setState(() => _nombre = v.round()),
            ),
            Text(
              'Un document court en portera moins : mieux vaut six bonnes '
              'questions que douze creuses.',
              style: TextStyle(fontSize: 12, color: AppColors.inkMuted),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _consigneCtrl,
              enabled: !_enCours,
              maxLines: 2,
              decoration: const InputDecoration(
                labelText: 'Consigne particulière (facultatif)',
                hintText:
                    'Ex. porter surtout sur les signes conventionnels et '
                    'les échelles.',
                alignLabelWithHint: true,
              ),
            ),
            const SizedBox(height: 16),
            // L'avertissement n'est pas une formalité : le document part
            // chez un tiers, et c'est le moment de le dire.
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.blueMist,
                borderRadius: BorderRadius.circular(AppRadii.card),
                border: Border.all(color: AppColors.border),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(
                    Icons.info_outline,
                    size: 18,
                    color: AppColors.inkMuted,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Le texte du document est envoyé au service qui fait '
                      'tourner le modèle, hors de l\'école. N\'importez pas '
                      'de document classifié.',
                      style: TextStyle(
                        fontSize: 12,
                        color: AppColors.inkMuted,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            if (_erreur != null) ...[
              const SizedBox(height: 12),
              Text(
                _erreur!,
                style: const TextStyle(color: AppColors.danger),
              ),
            ],
            const SizedBox(height: 20),
            Row(
              children: [
                if (_enCours)
                  Expanded(
                    child: Text(
                      'Lecture du document et rédaction des questions… '
                      'Comptez une minute pour un support fourni.',
                      style: TextStyle(
                        fontSize: 12,
                        color: AppColors.inkMuted,
                      ),
                    ),
                  )
                else
                  const Spacer(),
                TextButton(
                  onPressed: _enCours
                      ? null
                      : () => Navigator.of(context).pop(),
                  child: const Text('Annuler'),
                ),
                const SizedBox(width: 8),
                FilledButton.icon(
                  onPressed: _octets == null || _enCours ? null : _proposer,
                  icon: _enCours
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.auto_awesome, size: 18),
                  label: Text(_enCours ? 'En cours…' : 'Proposer'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// La zone de choix du fichier : vide, elle invite ; remplie, elle nomme.
class _ChoixDocument extends StatelessWidget {
  const _ChoixDocument({
    required this.nom,
    required this.formats,
    required this.onChoisir,
  });

  final String? nom;
  final String formats;
  final VoidCallback? onChoisir;

  @override
  Widget build(BuildContext context) {
    final choisi = nom != null;
    return InkWell(
      onTap: onChoisir,
      borderRadius: BorderRadius.circular(AppRadii.card),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: choisi ? AppColors.blueMist : AppColors.cardBg,
          borderRadius: BorderRadius.circular(AppRadii.card),
          border: Border.all(color: AppColors.border),
        ),
        child: Row(
          children: [
            Icon(
              choisi ? Icons.description_rounded : Icons.upload_file_rounded,
              color: choisi ? AppColors.navy : AppColors.inkMuted,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    nom ?? 'Choisir un document',
                    style: const TextStyle(
                      fontWeight: FontWeight.w600,
                      color: AppColors.ink,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    choisi
                        ? 'Appuyez pour en choisir un autre.'
                        : 'Word, PowerPoint ou PDF ($formats).',
                    style: TextStyle(
                      fontSize: 12,
                      color: AppColors.inkMuted,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
