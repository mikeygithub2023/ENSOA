import 'package:sig_ensoa/core/formulaire.dart';
import 'package:flutter/material.dart';
import 'package:sig_ensoa/core/choisir_heure.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:sig_ensoa/modules/logistique/compat.dart';
import '../../data/models/oa.dart';
import '../../data/repositories/misc_providers.dart';
import '../../data/repositories/oa_providers.dart';
import '../../shared/widgets/widgets.dart';

/// Crée une activité, ou corrige une activité existante — la même boîte :
/// les champs sont les mêmes, seul le verbe change.
class ActiviteFormDialog extends ConsumerStatefulWidget {
  /// L'activité à corriger. Nulle pour une création.
  final Activite? activite;

  const ActiviteFormDialog({super.key, this.activite});

  @override
  ConsumerState<ActiviteFormDialog> createState() => _ActiviteFormDialogState();
}

class _ActiviteFormDialogState extends ConsumerState<ActiviteFormDialog> {
  final _formKey = GlobalKey<FormState>();
  late final _titreCtrl = TextEditingController(
    text: widget.activite?.titre ?? '',
  );
  late final _descriptionCtrl = TextEditingController(
    text: widget.activite?.description ?? '',
  );
  late final _lieuCtrl = TextEditingController(
    text: widget.activite?.lieu ?? '',
  );
  late DateTime _date =
      widget.activite?.dateActivite.toLocal() ??
      DateTime.now().add(const Duration(days: 1));

  /// La fin, quand l'activité dure plus d'un instant. Nulle par défaut :
  /// la plupart des activités tiennent sur une seule date, et imposer une
  /// fin obligerait à la saisir pour rien.
  late DateTime? _dateFin = widget.activite?.dateFin?.toLocal();

  bool _envoi = false;

  bool get _correction => widget.activite != null;

  @override
  void dispose() {
    _titreCtrl.dispose();
    _descriptionCtrl.dispose();
    _lieuCtrl.dispose();
    super.dispose();
  }

  Future<void> _choisirDate() async {
    final date = await showDatePicker(
      context: context,
      initialDate: _date,
      // Une activité déjà passée se corrige encore : sa date doit rester
      // proposée.
      firstDate: _date.isBefore(DateTime.now())
          ? _date
          : DateTime.now().subtract(const Duration(days: 1)),
      lastDate: DateTime.now().add(const Duration(days: 730)),
    );
    if (date == null || !mounted) return;
    final heure = await choisirHeure(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_date),
    );
    setState(() {
      _date = DateTime(
        date.year,
        date.month,
        date.day,
        heure?.hour ?? 8,
        heure?.minute ?? 0,
      );
      // Un début repoussé au-delà de la fin laisserait une plage à
      // l'envers, que la base refuse. La fin suit.
      if (_dateFin != null && _dateFin!.isBefore(_date)) _dateFin = _date;
    });
  }

  Future<void> _choisirDateFin() async {
    final depart = _dateFin ?? _date.add(const Duration(days: 1));
    final date = await showDatePicker(
      context: context,
      initialDate: depart.isBefore(_date) ? _date : depart,
      // ⚠ LA FIN NE PRÉCÈDE JAMAIS LE DÉBUT. La base le refuse aussi
      // (`activite_plage_coherente`), mais une erreur serveur à l'écran
      // vaut toujours moins qu'un choix impossible à faire.
      firstDate: DateTime(_date.year, _date.month, _date.day),
      lastDate: DateTime.now().add(const Duration(days: 730)),
    );
    if (date == null || !mounted) return;
    final heure = await choisirHeure(
      context: context,
      initialTime: TimeOfDay.fromDateTime(depart),
    );
    setState(
      () => _dateFin = DateTime(
        date.year,
        date.month,
        date.day,
        heure?.hour ?? 17,
        heure?.minute ?? 0,
      ),
    );
  }

  String _quand(DateTime d) =>
      '${d.day.toString().padLeft(2, '0')}/'
      '${d.month.toString().padLeft(2, '0')}/${d.year} à '
      '${d.hour.toString().padLeft(2, '0')}:'
      '${d.minute.toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final df =
        '${_date.day.toString().padLeft(2, '0')}/${_date.month.toString().padLeft(2, '0')}/${_date.year} à '
        '${_date.hour.toString().padLeft(2, '0')}:${_date.minute.toString().padLeft(2, '0')}';
    return AlertDialog(
      scrollable: true,
      title: Text(_correction ? "Modifier l'activité" : 'Nouvelle activité'),
      content: SizedBox(
        width: 400,
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: _titreCtrl,
                decoration: const InputDecoration(labelText: 'Titre'),
                validator: (v) =>
                    v == null || v.trim().isEmpty ? 'Requis' : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _descriptionCtrl,
                decoration: const InputDecoration(labelText: 'Description'),
                maxLines: 3,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _lieuCtrl,
                decoration: const InputDecoration(labelText: 'Lieu'),
              ),
              const SizedBox(height: 12),
              InkWell(
                onTap: _choisirDate,
                child: InputDecorator(
                  decoration: const InputDecoration(
                    labelText: 'Début — date et heure',
                  ),
                  child: Row(
                    children: [
                      Expanded(child: Text(df)),
                      const Icon(Icons.calendar_today_outlined, size: 18),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              InkWell(
                onTap: _choisirDateFin,
                child: InputDecorator(
                  decoration: InputDecoration(
                    labelText: "Fin — si l'activité dure plusieurs jours",
                    helperText: _dateFin == null
                        ? "L'activité tient sur sa seule date de début."
                        : null,
                    // De quoi revenir à une activité d'un seul jour : sans
                    // cela, une fin posée par erreur ne s'enlèverait plus.
                    suffixIcon: _dateFin == null
                        ? null
                        : IconButton(
                            tooltip: 'Retirer la fin',
                            icon: const Icon(Icons.close, size: 18),
                            onPressed: () => setState(() => _dateFin = null),
                          ),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          _dateFin == null ? 'Aucune' : _quand(_dateFin!),
                        ),
                      ),
                      const Icon(Icons.event_outlined, size: 18),
                    ],
                  ),
                ),
              ),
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
          child: Text(_correction ? 'Enregistrer' : 'Créer'),
        ),
      ],
    );
  }

  Future<void> _submit() async {
    if (!validerFormulaire(context, _formKey)) return;
    setState(() => _envoi = true);
    final user = ref.read(sessionProvider)!.user;
    final description = _descriptionCtrl.text.trim().isEmpty
        ? null
        : _descriptionCtrl.text.trim();
    final lieu = _lieuCtrl.text.trim().isEmpty ? null : _lieuCtrl.text.trim();
    try {
      final activites = ref.read(activitesProvider.notifier);
      if (_correction) {
        await activites.modifier(
          id: widget.activite!.id,
          titre: _titreCtrl.text.trim(),
          description: description,
          dateActivite: _date,
          dateFin: _dateFin,
          lieu: lieu,
        );
      } else {
        await activites.creer(
          titre: _titreCtrl.text.trim(),
          description: description,
          dateActivite: _date,
          dateFin: _dateFin,
          lieu: lieu,
        );
      }
      ref
          .read(auditProvider.notifier)
          .log(
            auteurId: user.id,
            action: _correction ? 'ACTIVITE_MODIFIEE' : 'ACTIVITE_CREEE',
            cible: _titreCtrl.text.trim(),
          );
      if (mounted) {
        showSuccessSnackBar(
          context,
          _correction ? 'Activité modifiée.' : 'Activité créée avec succès.',
        );
        Navigator.of(context).pop();
      }
    } catch (e) {
      if (mounted) {
        setState(() => _envoi = false);
        showErrorSnackBar(context, e);
      }
    }
  }
}
