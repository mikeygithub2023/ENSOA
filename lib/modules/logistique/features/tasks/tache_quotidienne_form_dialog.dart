import 'package:flutter/material.dart';
import 'package:sig_ensoa/core/choisir_heure.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import 'package:sig_ensoa/core/formulaire.dart';
import 'package:sig_ensoa/core/roles.dart';
import 'package:sig_ensoa/features/administration/providers/comptes_providers.dart';
import 'package:sig_ensoa/features/auth/providers/auth_providers.dart';
import '../../data/models/oa.dart';
import '../../data/repositories/oa_providers.dart';
import '../../shared/widgets/widgets.dart';

/// Écrit une tâche quotidienne, pour soi — ou, pour un administrateur, pour
/// une ou PLUSIEURS autres personnes. La même boîte sert à la corriger.
///
/// ⚠ LA RÈGLE DU PARTAGE EST ÉCRITE SOUS LA LISTE, avant l'envoi : une tâche
/// confiée à cinq personnes reste une seule tâche, et le premier qui la coche
/// la ferme pour les autres. Mieux vaut la lire au moment de choisir
/// qu'après coup — c'est pourquoi elle n'est pas reléguée dans une
/// infobulle.
class TacheQuotidienneFormDialog extends ConsumerStatefulWidget {
  const TacheQuotidienneFormDialog({super.key, this.tache, this.jour});

  final TacheQuotidienne? tache;

  /// Le jour choisi sur le calendrier, proposé comme échéance.
  final DateTime? jour;

  @override
  ConsumerState<TacheQuotidienneFormDialog> createState() =>
      _TacheQuotidienneFormDialogState();
}

class _TacheQuotidienneFormDialogState
    extends ConsumerState<TacheQuotidienneFormDialog> {
  final _formKey = GlobalKey<FormState>();
  late final _descriptionCtrl = TextEditingController(
    text: widget.tache?.description ?? '',
  );
  late DateTime? _echeance = widget.tache?.echeance?.toLocal() ?? widget.jour;
  late PrioriteTache _priorite =
      widget.tache?.priorite ?? PrioriteTache.normale;

  /// Les destinataires choisis, dans l'ordre. Vide veut dire « pour moi » :
  /// c'est le cas de tous ceux qui ne sont pas administrateurs, et le défaut
  /// d'un administrateur qui n'impute à personne.
  late final List<String> _personnes = [...?widget.tache?.assignes];
  final _personnelCtrl = TextEditingController();
  bool _envoi = false;

  static const String _noteUneSeuleTache =
      'Une seule tâche pour toutes : le premier qui la déclare faite la '
      'ferme pour les autres.';

  @override
  void dispose() {
    _descriptionCtrl.dispose();
    _personnelCtrl.dispose();
    super.dispose();
  }

  bool get _aUneHeure =>
      _echeance != null && (_echeance!.hour != 0 || _echeance!.minute != 0);

  Future<void> _choisirDate() async {
    final maintenant = DateTime.now();
    final depart = _echeance ?? maintenant;
    final date = await showDatePicker(
      context: context,
      initialDate: depart,
      // Une échéance déjà passée doit rester corrigeable.
      firstDate: depart.isBefore(maintenant) ? depart : maintenant,
      lastDate: maintenant.add(const Duration(days: 730)),
    );
    if (date == null) return;
    setState(
      () => _echeance = DateTime(
        date.year,
        date.month,
        date.day,
        _echeance?.hour ?? 0,
        _echeance?.minute ?? 0,
      ),
    );
  }

  Future<void> _choisirHeure() async {
    final base = _echeance ?? DateTime.now();
    final heure = await choisirHeure(
      context: context,
      initialTime: _aUneHeure
          ? TimeOfDay.fromDateTime(base)
          : const TimeOfDay(hour: 8, minute: 0),
    );
    if (heure == null) return;
    setState(
      () => _echeance = DateTime(
        base.year,
        base.month,
        base.day,
        heure.hour,
        heure.minute,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final profil = ref.watch(profilCourantProvider).value;
    final administrateur =
        profil?.peut(Permission.administrerPlateforme) ?? false;
    final correction = widget.tache != null;
    final comptes = administrateur
        ? (ref.watch(comptesProvider).value ?? const [])
              .where((c) => c.actif)
              .toList()
        : const [];
    comptes.sort((a, b) => a.nomDUsage.compareTo(b.nomDUsage));

    // Le nom d'une pastille. Le compte d'abord ; s'il a disparu, le nom que
    // la base avait recopié sur la tâche, retrouvé par l'identifiant et non
    // par la place — l'ordre peut avoir changé depuis.
    String nomDe(String id) {
      for (final c in comptes) {
        if (c.id == id) return c.id == profil?.id ? 'Moi' : c.identiteComplete;
      }
      final t = widget.tache;
      if (t != null) {
        final i = t.assignes.indexOf(id);
        if (i >= 0 &&
            i < t.assignesNoms.length &&
            t.assignesNoms[i].isNotEmpty) {
          return t.assignesNoms[i];
        }
      }
      return 'Compte retiré';
    }

    return AlertDialog(
      scrollable: true,
      title: Text(correction ? 'Modifier la tâche' : 'Nouvelle tâche'),
      content: SizedBox(
        width: 440,
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextFormField(
                controller: _descriptionCtrl,
                autofocus: !correction,
                decoration: const InputDecoration(
                  labelText: 'Tâche à réaliser',
                ),
                maxLines: 2,
                validator: (v) =>
                    v == null || v.trim().isEmpty ? 'Requis' : null,
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    flex: 3,
                    child: InkWell(
                      onTap: _choisirDate,
                      child: InputDecorator(
                        decoration: InputDecoration(
                          labelText: 'Échéance (optionnel)',
                          suffixIcon: _echeance == null
                              ? const Icon(Icons.calendar_today_outlined)
                              : IconButton(
                                  tooltip: "Retirer l'échéance",
                                  icon: const Icon(Icons.close),
                                  onPressed: () =>
                                      setState(() => _echeance = null),
                                ),
                        ),
                        child: Text(
                          _echeance == null
                              ? 'Aucune'
                              : DateFormat('dd/MM/yyyy').format(_echeance!),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    flex: 2,
                    child: InkWell(
                      onTap: _echeance == null ? null : _choisirHeure,
                      child: InputDecorator(
                        decoration: InputDecoration(
                          labelText: 'Heure',
                          enabled: _echeance != null,
                        ),
                        child: Text(
                          _aUneHeure
                              ? DateFormat("HH'h'mm").format(_echeance!)
                              : '—',
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<PrioriteTache>(
                initialValue: _priorite,
                decoration: const InputDecoration(labelText: 'Priorité'),
                items: [
                  for (final p in PrioriteTache.values)
                    DropdownMenuItem(value: p, child: Text(p.label)),
                ],
                onChanged: (v) => setState(() => _priorite = v ?? _priorite),
              ),
              // Seul un administrateur impute : pour les autres, la tâche est
              // la leur, et la base refuserait toute autre chose.
              if (administrateur) ...[
                const SizedBox(height: 12),
                LayoutBuilder(
                  builder: (context, contraintes) => DropdownMenu<String>(
                    controller: _personnelCtrl,
                    width: contraintes.maxWidth,
                    menuHeight: 320,
                    enableFilter: true,
                    requestFocusOnTap: true,
                    label: const Text('Imputée à'),
                    hintText: 'Tapez un nom',
                    dropdownMenuEntries: [
                      // Ceux déjà pris ne sont plus proposés : on ne désigne
                      // pas deux fois la même personne.
                      for (final c in comptes)
                        if (!_personnes.contains(c.id))
                          DropdownMenuEntry(
                            value: c.id,
                            label: c.id == profil?.id
                                ? 'Moi'
                                : c.identiteComplete,
                          ),
                    ],
                    onSelected: (v) => setState(() {
                      if (v != null) _personnes.add(v);
                      // Le champ se vide pour la suivante.
                      _personnelCtrl.clear();
                    }),
                  ),
                ),
                const SizedBox(height: 10),
                if (_personnes.isEmpty)
                  Text(
                    'Personne de choisi : la tâche est pour vous.',
                    style: TextStyle(
                      fontSize: 12,
                      height: 1.35,
                      leadingDistribution: TextLeadingDistribution.even,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  )
                else ...[
                  Wrap(
                    spacing: 6,
                    runSpacing: 2,
                    children: [
                      for (final id in _personnes)
                        InputChip(
                          label: Text(nomDe(id)),
                          onDeleted: () =>
                              setState(() => _personnes.remove(id)),
                        ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    _noteUneSeuleTache,
                    style: TextStyle(
                      fontSize: 12,
                      height: 1.35,
                      leadingDistribution: TextLeadingDistribution.even,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Annuler'),
        ),
        FilledButton(
          onPressed: _envoi ? null : _submit,
          child: Text(correction ? 'Enregistrer' : 'Ajouter'),
        ),
      ],
    );
  }

  Future<void> _submit() async {
    if (!validerFormulaire(context, _formKey)) return;
    final moi = ref.read(profilCourantProvider).value?.id;
    // Personne de choisi : la tâche est pour soi. C'est le seul cas possible
    // pour qui n'est pas administrateur, et la base le vérifie de son côté.
    final assignes = _personnes.isNotEmpty
        ? List<String>.from(_personnes)
        : (moi == null ? const <String>[] : <String>[moi]);
    if (assignes.isEmpty) return;

    setState(() => _envoi = true);
    final notifier = ref.read(tachesQuotidiennesProvider.notifier);
    try {
      if (widget.tache != null) {
        await notifier.modifier(
          id: widget.tache!.id,
          description: _descriptionCtrl.text.trim(),
          echeance: _echeance,
          priorite: _priorite,
          assignes: assignes,
        );
      } else {
        await notifier.creer(
          description: _descriptionCtrl.text.trim(),
          echeance: _echeance,
          priorite: _priorite,
          assignes: assignes,
        );
      }
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      if (mounted) {
        setState(() => _envoi = false);
        showErrorSnackBar(context, e);
      }
    }
  }
}
