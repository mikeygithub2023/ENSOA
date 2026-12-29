// Porter une appréciation hebdomadaire sur un élève.
//
// Les notes disent ce qu'un élève sait ; elles ne disent pas ce qu'il est au
// rang. Cet écran tient l'autre moitié — tenue, discipline, esprit de corps,
// initiative —, semaine après semaine.
//
// Deux partis pris s'y voient tout de suite :
//
//  - **« non évalué » est un état à part**, et pas une étoile de moins. Un
//    cadre qui n'a rien observé ne doit pas être forcé de juger ; sinon les
//    moyennes de section mentent. Chaque rubrique s'efface d'un geste.
//  - **La semaine se choisit entre deux**, la courante et celle qui
//    précède. On remplit souvent le lundi la semaine qui vient de finir ;
//    au-delà, l'appréciation est un fait daté, et la base refuse.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import 'package:sig_ensoa/core/erreurs.dart';
import 'package:sig_ensoa/core/theme.dart' hide AlertLevel, AlertLevelColor;
import '../../models/apprenant.dart';
import '../../models/appreciation.dart';
import 'data/appreciations_repository.dart';
import 'providers/appreciations_providers.dart';

/// Ouvre la saisie d'une appréciation.
///
/// [existante] remplit le formulaire pour une correction ; sa semaine est
/// alors imposée, puisqu'on ne déplace pas une appréciation d'une semaine à
/// l'autre.
Future<void> showAppreciationDialog(
  BuildContext context, {
  required Apprenant apprenant,
  Appreciation? existante,
}) {
  return showDialog<void>(
    context: context,
    builder: (context) => Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      insetPadding: const EdgeInsets.all(24),
      child: _AppreciationDialog(apprenant: apprenant, existante: existante),
    ),
  );
}

class _AppreciationDialog extends ConsumerStatefulWidget {
  const _AppreciationDialog({required this.apprenant, required this.existante});

  final Apprenant apprenant;
  final Appreciation? existante;

  @override
  ConsumerState<_AppreciationDialog> createState() =>
      _AppreciationDialogState();
}

class _AppreciationDialogState extends ConsumerState<_AppreciationDialog> {
  late DateTime _semaine;
  late final Map<String, int> _etoiles;
  late final TextEditingController _observationCtrl;
  bool _envoi = false;
  String? _erreur;

  bool get _correction => widget.existante != null;

  @override
  void initState() {
    super.initState();
    _semaine = lundiDe(widget.existante?.semaine ?? DateTime.now());
    _etoiles = {...?widget.existante?.etoiles};
    _observationCtrl = TextEditingController(
      text: widget.existante?.observation ?? '',
    );
  }

  @override
  void dispose() {
    _observationCtrl.dispose();
    super.dispose();
  }

  /// Les deux semaines ouvertes : celle qui court, et celle d'avant.
  List<DateTime> get _semainesOuvertes {
    final courante = lundiDe(DateTime.now());
    return [courante, courante.subtract(const Duration(days: 7))];
  }

  Future<void> _soumettre() async {
    setState(() {
      _envoi = true;
      _erreur = null;
    });
    final draft = AppreciationDraft(
      apprenantId: widget.apprenant.id,
      semaine: _semaine,
      etoiles: _etoiles,
      observation: _observationCtrl.text,
    );
    try {
      final depot = ref.read(appreciationsRepositoryProvider);
      if (_correction) {
        await depot.modifier(widget.existante!.id, draft);
      } else {
        await depot.creer(draft);
      }
      ref.invalidate(appreciationsApprenantProvider(widget.apprenant.id));
      ref.invalidate(moyennesEleveProvider(widget.apprenant.id));
      ref.invalidate(appreciationsSemaineProvider(_semaine));
      ref.invalidate(
        appreciationsDivisionProvider(widget.apprenant.divisionId),
      );
      if (!mounted) return;
      final messenger = ScaffoldMessenger.of(context);
      Navigator.of(context).pop();
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            _correction ? 'Appréciation corrigée.' : 'Appréciation portée.',
          ),
          backgroundColor: AppColors.success,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _envoi = false;
        _erreur = messageErreur(e);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final rubriquesAsync = ref.watch(rubriquesAppreciationProvider);
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 560, maxHeight: 720),
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              _correction
                  ? 'Corriger l\'appréciation'
                  : 'Porter une appréciation',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 4),
            Text(
              '${widget.apprenant.nom} ${widget.apprenant.prenom}',
              style: TextStyle(color: AppColors.inkMuted),
            ),
            const SizedBox(height: 16),
            _ChoixSemaine(
              semaine: _semaine,
              choix: _correction ? const [] : _semainesOuvertes,
              onChange: (s) => setState(() => _semaine = s),
            ),
            const SizedBox(height: 16),
            Flexible(
              child: rubriquesAsync.when(
                data: (rubriques) => rubriques.isEmpty
                    ? Text(
                        'Aucune rubrique en service. L\'administrateur en '
                        'ajoute depuis les catalogues.',
                        style: TextStyle(color: AppColors.inkMuted),
                      )
                    : SingleChildScrollView(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            for (final r in rubriques)
                              _LigneRubrique(
                                libelle: r.libelle,
                                etoiles: _etoiles[r.id],
                                onChange: (n) => setState(() {
                                  if (n == null) {
                                    _etoiles.remove(r.id);
                                  } else {
                                    _etoiles[r.id] = n;
                                  }
                                }),
                              ),
                            const SizedBox(height: 12),
                            TextField(
                              controller: _observationCtrl,
                              maxLines: 4,
                              decoration: const InputDecoration(
                                labelText: 'Observation',
                                hintText:
                                    'Ce que les étoiles ne disent pas : un '
                                    'fait, une date, un entretien.',
                                alignLabelWithHint: true,
                              ),
                            ),
                          ],
                        ),
                      ),
                loading: () => const Center(
                  child: Padding(
                    padding: EdgeInsets.all(24),
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                ),
                error: (e, _) => Text(
                  messageErreur(e),
                  style: TextStyle(color: AppColors.danger),
                ),
              ),
            ),
            if (_erreur != null) ...[
              const SizedBox(height: 12),
              Text(_erreur!, style: TextStyle(color: AppColors.danger)),
            ],
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: Text(
                    _etoiles.isEmpty
                        ? 'Aucune rubrique renseignée.'
                        : '${_etoiles.length} rubrique(s) renseignée(s) · '
                              'moyenne ${_moyenneAffichee()}',
                    style: TextStyle(color: AppColors.inkMuted, fontSize: 13),
                  ),
                ),
                TextButton(
                  onPressed: _envoi ? null : () => Navigator.of(context).pop(),
                  child: const Text('Annuler'),
                ),
                const SizedBox(width: 8),
                FilledButton(
                  onPressed: _envoi ? null : _soumettre,
                  child: Text(_envoi ? 'Enregistrement…' : 'Enregistrer'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  String _moyenneAffichee() {
    final somme = _etoiles.values.fold<int>(0, (a, b) => a + b);
    return (somme / _etoiles.length).toStringAsFixed(2);
  }
}

/// Le choix de la semaine, quand il y en a un.
///
/// À la correction il n'y en a pas : la base refuse de déplacer une
/// appréciation d'une semaine à l'autre, et l'écran ne doit pas laisser
/// croire le contraire.
class _ChoixSemaine extends StatelessWidget {
  const _ChoixSemaine({
    required this.semaine,
    required this.choix,
    required this.onChange,
  });

  final DateTime semaine;
  final List<DateTime> choix;
  final ValueChanged<DateTime> onChange;

  @override
  Widget build(BuildContext context) {
    if (choix.isEmpty) {
      return Text(
        'Semaine du ${libelleSemaine(semaine)}',
        style: const TextStyle(fontWeight: FontWeight.w600),
      );
    }
    return Wrap(
      spacing: 8,
      children: [
        for (final s in choix)
          ChoiceChip(
            label: Text('Semaine du ${libelleSemaine(s)}'),
            selected: s == semaine,
            onSelected: (_) => onChange(s),
          ),
      ],
    );
  }
}

/// Une rubrique et ses cinq étoiles, plus de quoi la rendre à « non
/// évalué ».
class _LigneRubrique extends StatelessWidget {
  const _LigneRubrique({
    required this.libelle,
    required this.etoiles,
    required this.onChange,
  });

  final String libelle;
  final int? etoiles;
  final ValueChanged<int?> onChange;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(libelle),
                Text(
                  etoiles == null ? 'non évalué' : libelleEtoiles(etoiles!),
                  style: TextStyle(
                    fontSize: 12,
                    color: AppColors.inkMuted,
                    fontStyle: etoiles == null
                        ? FontStyle.italic
                        : FontStyle.normal,
                  ),
                ),
              ],
            ),
          ),
          for (var n = 1; n <= 5; n++)
            IconButton(
              visualDensity: VisualDensity.compact,
              tooltip: libelleEtoiles(n),
              icon: Icon(
                (etoiles ?? 0) >= n
                    ? Icons.star_rounded
                    : Icons.star_outline_rounded,
                color: (etoiles ?? 0) >= n
                    ? AppColors.warning
                    : AppColors.inkMuted,
              ),
              onPressed: () => onChange(n),
            ),
          IconButton(
            visualDensity: VisualDensity.compact,
            tooltip: 'Rendre à « non évalué »',
            icon: Icon(
              Icons.backspace_outlined,
              size: 18,
              color: etoiles == null ? AppColors.inkMuted : AppColors.danger,
            ),
            onPressed: etoiles == null ? null : () => onChange(null),
          ),
        ],
      ),
    );
  }
}

/// « 23 novembre 2026 » — la semaine se nomme par son lundi.
String libelleSemaine(DateTime semaine) =>
    DateFormat('d MMMM yyyy', 'fr').format(lundiDe(semaine));

/// « 23/11 » — pour aligner une suite de semaines sans l'encombrer.
String libelleSemaineCourte(DateTime semaine) =>
    DateFormat('dd/MM', 'fr').format(lundiDe(semaine));
