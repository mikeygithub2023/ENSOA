import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:sig_ensoa/core/erreurs.dart';
import 'package:sig_ensoa/core/theme.dart' hide AlertLevel, AlertLevelColor;
import '../../models/classe.dart';
import '../../models/controle.dart';
import '../../models/division.dart';
import '../../models/matiere.dart';
import '../matieres/providers/matieres_providers.dart';
import 'data/controles_repository.dart';
import 'providers/controles_providers.dart';

/// Élision de "le" devant une voyelle ("l'examen" et non "le examen").
String _leElide(String noun) {
  const voyelles = {'a', 'e', 'i', 'o', 'u', 'h'};
  return voyelles.contains(noun[0].toLowerCase()) ? "l'$noun" : 'le $noun';
}

/// Les items du catalogue qu'une nouvelle évaluation peut prendre.
///
/// Un module interarmes ou un stage porte un seul item, et un item ne se
/// note qu'une fois par phase : ceux qui ont déjà leur évaluation sont
/// écartés. [excludeControleId] garde, en édition, l'item du contrôle
/// modifié — sans quoi il disparaîtrait, « pris » par lui-même.
///
/// Un contrôle continu ou un examen, lui, peut reprendre une matière déjà
/// évaluée : on en passe plusieurs dans l'année.
List<Matiere> itemsDisponibles({
  required ControleType type,
  required List<Matiere> catalogue,
  required List<Controle> controlesDeLaClasse,
  String? excludeControleId,
}) {
  final categorie = type.categorie;
  if (categorie == null) return const [];
  final pris = type.surUnItem
      ? controlesDeLaClasse
            .where((c) => c.type == type && c.id != excludeControleId)
            .map((c) => c.matiereId)
            .whereType<String>()
            .toSet()
      : const <String>{};
  return [
    for (final m in catalogue)
      if (m.categorie == categorie && !pris.contains(m.id)) m,
  ]..sort((a, b) => a.nom.toLowerCase().compareTo(b.nom.toLowerCase()));
}

/// Enregistre une évaluation : module interarmes, stage, contrôle continu
/// ou examen. Le coefficient se fixe ici, à la saisie (demande de l'école,
/// 30/12/2026) — et, pour un contrôle continu ou un examen, celui de
/// chacune de ses matières.
Future<void> showRegisterControleDialog(
  BuildContext context, {
  required Division division,
  required Classe classe,
  required ControleType type,
}) {
  return showDialog<void>(
    context: context,
    builder: (context) => Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      insetPadding: const EdgeInsets.all(24),
      child: _RegisterControleDialog(
        division: division,
        classe: classe,
        type: type,
      ),
    ),
  );
}

/// Modifie une évaluation existante : son item ou ses matières, et les
/// coefficients.
Future<void> showEditControleDialog(
  BuildContext context, {
  required Division division,
  required Classe classe,
  required Controle existing,
}) {
  return showDialog<void>(
    context: context,
    builder: (context) => Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      insetPadding: const EdgeInsets.all(24),
      child: _RegisterControleDialog(
        division: division,
        classe: classe,
        type: existing.type,
        existing: existing,
      ),
    ),
  );
}

class _RegisterControleDialog extends ConsumerStatefulWidget {
  const _RegisterControleDialog({
    required this.division,
    required this.classe,
    required this.type,
    this.existing,
  });

  final Division division;
  final Classe classe;
  final ControleType type;
  final Controle? existing;

  @override
  ConsumerState<_RegisterControleDialog> createState() =>
      _RegisterControleDialogState();
}

class _RegisterControleDialogState
    extends ConsumerState<_RegisterControleDialog> {
  final _libelleCtrl = TextEditingController();
  final _coefficientCtrl = TextEditingController();

  /// Pour un module interarmes ou un stage : l'item retenu.
  String? _itemId;

  /// Pour un contrôle continu ou un examen : les matières cochées, chacune
  /// avec le champ de son coefficient.
  final Map<String, TextEditingController> _matieres = {};

  bool _matieresChargees = false;
  bool _submitting = false;
  String? _error;

  bool get _surUnItem => widget.type.surUnItem;
  bool get _isEdit => widget.existing != null;

  @override
  void initState() {
    super.initState();
    final existing = widget.existing;
    if (existing != null) {
      _libelleCtrl.text = existing.libelle;
      _coefficientCtrl.text = _format(existing.coefficient);
      _itemId = existing.matiereId;
    } else {
      _coefficientCtrl.text = '1';
    }
    _libelleCtrl.addListener(() => setState(() {}));
    _coefficientCtrl.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _libelleCtrl.dispose();
    _coefficientCtrl.dispose();
    for (final c in _matieres.values) {
      c.dispose();
    }
    super.dispose();
  }

  String _format(num value) => value == value.roundToDouble()
      ? value.toStringAsFixed(0)
      : value.toString();

  num? _lire(TextEditingController c) {
    final v = num.tryParse(c.text.trim().replaceAll(',', '.'));
    return v == null || v <= 0 ? null : v;
  }

  /// En édition, les matières déjà portées par le contrôle, une fois.
  void _chargerMatieresExistantes(List<ControleMatiere> lignes) {
    if (_matieresChargees || widget.existing == null) return;
    _matieresChargees = true;
    for (final l in lignes) {
      if (l.controleId != widget.existing!.id) continue;
      _matieres[l.matiereId] = _champ(_format(l.coefficient));
    }
  }

  TextEditingController _champ(String texte) {
    final c = TextEditingController(text: texte);
    c.addListener(() => setState(() {}));
    return c;
  }

  bool get _isValid {
    if (_lire(_coefficientCtrl) == null) return false;
    if (_surUnItem) return _itemId != null;
    return _libelleCtrl.text.trim().isNotEmpty &&
        _matieres.isNotEmpty &&
        _matieres.values.every((c) => _lire(c) != null);
  }

  Future<void> _submit(List<Matiere> items) async {
    if (!_isValid) return;
    final coefficient = _lire(_coefficientCtrl)!;
    setState(() {
      _submitting = true;
      _error = null;
    });
    final messenger = ScaffoldMessenger.of(context);
    final repo = ref.read(controlesRepositoryProvider);
    try {
      final item = _surUnItem ? items.firstWhere((m) => m.id == _itemId) : null;
      final libelle = item?.nom ?? _libelleCtrl.text.trim();
      final matieres = <MatiereCoefficient>[
        for (final e in _matieres.entries)
          (matiereId: e.key, coefficient: _lire(e.value)!),
      ];
      if (_isEdit) {
        await repo.updateControle(
          controleId: widget.existing!.id,
          libelle: libelle,
          coefficient: coefficient,
          matiereId: item?.id,
        );
        if (!_surUnItem) {
          await repo.remplacerMatieres(
            controleId: widget.existing!.id,
            matieres: matieres,
          );
        }
      } else {
        await repo.createControle(
          ControleDraft(
            divisionId: widget.division.id,
            classeId: widget.classe.id,
            type: widget.type,
            libelle: libelle,
            coefficient: coefficient,
            matiereId: item?.id,
            matieres: _surUnItem ? const [] : matieres,
          ),
        );
      }
      ref.invalidate(controlesByClasseProvider(widget.classe.id));
      ref.invalidate(controleMatieresProvider);
      if (_isEdit) {
        ref.invalidate(controleByIdProvider(widget.existing!.id));
        ref.invalidate(notesByControleProvider(widget.existing!.id));
      }
      if (!mounted) return;
      Navigator.of(context).pop();
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            _isEdit ? 'Évaluation modifiée.' : 'Évaluation enregistrée.',
          ),
          backgroundColor: AppColors.success,
        ),
      );
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = 'Échec de l\'enregistrement : ${messageErreur(e)}';
          _submitting = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final screenSize = MediaQuery.of(context).size;
    final width = screenSize.width - 48 < 520 ? screenSize.width - 48 : 520.0;
    final noun = widget.type.noun(widget.classe.type);

    final catalogue = ref.watch(matieresCatalogueProvider).value ?? const [];
    final controles =
        ref.watch(controlesByClasseProvider(widget.classe.id)).value ??
        const <Controle>[];
    final lignes = ref.watch(controleMatieresProvider).value;
    if (lignes != null) _chargerMatieresExistantes(lignes);

    final items = itemsDisponibles(
      type: widget.type,
      catalogue: catalogue,
      controlesDeLaClasse: controles,
      excludeControleId: widget.existing?.id,
    );
    final categorie = widget.type.categorie!;

    return SizedBox(
      width: width,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 20, 12, 0),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    _isEdit
                        ? 'Modifier ${_leElide(noun)}'
                        : 'Enregistrer un $noun',
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: AppColors.ink,
                    ),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close),
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ],
            ),
          ),
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _Bandeau(
                    texte:
                        '${widget.classe.type == ClasseType.phase ? "Classe" : "Stage"} : '
                        '${widget.classe.nom} · ${widget.division.nom}',
                  ),
                  const SizedBox(height: 20),
                  if (_surUnItem) ...[
                    if (items.isEmpty)
                      Text(
                        catalogue.any((m) => m.categorie == categorie)
                            ? 'Tous les ${categorie.onglet.toLowerCase()} du '
                                  'catalogue ont déjà leur évaluation dans '
                                  'cette phase.'
                            : 'Le catalogue ne compte encore aucun '
                                  '${categorie.nom}. Ajoutez-en dans '
                                  'Instruction › Catalogue › '
                                  '${categorie.onglet}.',
                        style: const TextStyle(color: AppColors.inkMuted),
                      )
                    else
                      DropdownButtonFormField<String>(
                        initialValue: items.any((m) => m.id == _itemId)
                            ? _itemId
                            : null,
                        decoration: InputDecoration(
                          labelText:
                              categorie.nom[0].toUpperCase() +
                              categorie.nom.substring(1),
                        ),
                        isExpanded: true,
                        items: [
                          for (final m in items)
                            DropdownMenuItem(value: m.id, child: Text(m.nom)),
                        ],
                        onChanged: (v) => setState(() => _itemId = v),
                      ),
                    const SizedBox(height: 16),
                  ] else ...[
                    TextField(
                      controller: _libelleCtrl,
                      decoration: const InputDecoration(labelText: 'Libellé'),
                    ),
                    const SizedBox(height: 16),
                  ],
                  TextField(
                    controller: _coefficientCtrl,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: InputDecoration(
                      labelText: 'Coefficient',
                      helperText: 'Le poids de ce $noun dans la moyenne.',
                    ),
                  ),
                  if (!_surUnItem) ...[
                    const SizedBox(height: 24),
                    const Text(
                      'Matières et coefficients',
                      style: TextStyle(fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 4),
                    const Text(
                      'Cochez les matières évaluées et donnez à chacune son '
                      'coefficient dans ce contrôle.',
                      style: TextStyle(color: AppColors.inkMuted, fontSize: 13),
                    ),
                    const SizedBox(height: 8),
                    if (items.isEmpty)
                      const Text(
                        'Le catalogue ne compte encore aucune matière. '
                        'Ajoutez-en dans Instruction › Catalogue › Matières.',
                        style: TextStyle(color: AppColors.inkMuted),
                      )
                    else
                      for (final m in items)
                        _LigneMatiere(
                          matiere: m,
                          champ: _matieres[m.id],
                          onCocher: (coche) => setState(() {
                            if (coche) {
                              _matieres[m.id] = _champ('1');
                            } else {
                              _matieres.remove(m.id)?.dispose();
                            }
                          }),
                        ),
                    if (_isEdit)
                      const Padding(
                        padding: EdgeInsets.only(top: 8),
                        child: Text(
                          'Décocher une matière efface ses notes dans ce '
                          'contrôle.',
                          style: TextStyle(
                            color: AppColors.warning,
                            fontSize: 12,
                          ),
                        ),
                      ),
                  ],
                  if (_error != null) ...[
                    const SizedBox(height: 12),
                    Text(
                      _error!,
                      style: const TextStyle(color: AppColors.danger),
                    ),
                  ],
                ],
              ),
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
            decoration: const BoxDecoration(
              border: Border(top: BorderSide(color: AppColors.border)),
            ),
            child: Row(
              children: [
                TextButton(
                  onPressed: _submitting
                      ? null
                      : () => Navigator.of(context).pop(),
                  child: const Text('Annuler'),
                ),
                const Spacer(),
                FilledButton(
                  onPressed: (!_isValid || _submitting)
                      ? null
                      : () => _submit(items),
                  child: _submitting
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Text('Enregistrer'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Bandeau extends StatelessWidget {
  const _Bandeau({required this.texte});

  final String texte;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.blueMist,
        borderRadius: BorderRadius.circular(AppRadii.control),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.groups_outlined,
            size: 18,
            color: AppColors.blueDeep,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              texte,
              style: const TextStyle(
                fontWeight: FontWeight.w700,
                color: AppColors.blueDeep,
                fontSize: 13,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Une matière du catalogue : cochée, elle reçoit un coefficient.
class _LigneMatiere extends StatelessWidget {
  const _LigneMatiere({
    required this.matiere,
    required this.champ,
    required this.onCocher,
  });

  final Matiere matiere;
  final TextEditingController? champ;
  final ValueChanged<bool> onCocher;

  @override
  Widget build(BuildContext context) {
    final champ = this.champ;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          Checkbox(
            value: champ != null,
            onChanged: (v) => onCocher(v ?? false),
          ),
          Expanded(child: Text(matiere.nom)),
          SizedBox(
            width: 110,
            child: champ == null
                ? const SizedBox.shrink()
                : TextField(
                    controller: champ,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: const InputDecoration(
                      labelText: 'Coef.',
                      isDense: true,
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}
