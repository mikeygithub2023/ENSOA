import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import 'package:sig_ensoa/core/formulaire.dart';
import 'package:sig_ensoa/core/format.dart';
import 'package:sig_ensoa/core/roles.dart';
import 'package:sig_ensoa/core/theme.dart';
import 'package:sig_ensoa/modules/logistique/compat.dart';
import '../../data/models/carburant.dart';
import '../../data/repositories/fuel_providers.dart';
import '../../data/repositories/misc_providers.dart';
import '../../shared/widgets/widgets.dart';

/// Ventiler le carburant d'une soute : des « Activités Ordinaires » vers une
/// autre répartition de la même soute.
///
/// Le carburant reçu entre toujours dans la répartition d'accueil ; c'est
/// d'elle qu'on sert les affectations. La boîte montre donc en permanence ce
/// qui reste disponible : proposer de ventiler plus que ce qu'on a, c'est
/// faire saisir une quantité que la base refusera.
///
/// La même boîte corrige une ventilation déjà enregistrée — les champs sont
/// les mêmes, seul le verbe change. Une quantité mal frappée, un carburant
/// confondu, BA1 servie à la place de CA2 : jusqu'ici rien ne se reprenait, et
/// le journal gardait sa ligne fausse avec le stock qu'elle avait déplacé.
class DepotageInterneFormDialog extends ConsumerStatefulWidget {
  const DepotageInterneFormDialog({super.key, this.existant});

  /// La ventilation à corriger. Nulle pour un nouveau transfert.
  final DepotageInterne? existant;

  @override
  ConsumerState<DepotageInterneFormDialog> createState() =>
      _DepotageInterneFormDialogState();
}

class _DepotageInterneFormDialogState
    extends ConsumerState<DepotageInterneFormDialog> {
  final _formKey = GlobalKey<FormState>();
  final _qteCtrl = TextEditingController();
  final _motifCtrl = TextEditingController();

  String? _souteId;
  String? _repartitionCibleId;
  String _typeCarburant = 'Gasoil';
  bool _envoi = false;

  bool get _correction => widget.existant != null;

  @override
  void initState() {
    super.initState();
    final t = widget.existant;
    if (t == null) return;
    _souteId = t.souteId;
    _typeCarburant = t.typeCarburant;
    _qteCtrl.text = '${t.quantite}';
    _motifCtrl.text = t.motif ?? '';
    // La ligne du journal retient la ligne de stock servie, pas la
    // répartition : on la relit dessus pour repeupler la liste. Si la
    // répartition a été supprimée depuis, elle n'est plus proposée — le
    // champ reste vide et la correction en demande une autre, ce qui vaut
    // mieux que de reconduire en silence une affectation qui n'existe plus.
    final ligne = ref
        .read(souteStocksProvider)
        .where((s) => s.id == t.destinationStockId);
    if (ligne.isNotEmpty) _repartitionCibleId = ligne.first.repartitionId;
  }

  @override
  void dispose() {
    _qteCtrl.dispose();
    _motifCtrl.dispose();
    super.dispose();
  }

  /// Ce que contient la répartition d'accueil de la soute choisie, pour le
  /// carburant choisi — restitution comprise.
  int get _disponible {
    if (_souteId == null) return 0;
    final d = disponibleEnAccueil(ref, _souteId!);
    final enAccueil = _typeCarburant == 'Gasoil' ? d.gasoil : d.superCarburant;
    return enAccueil + _restitution;
  }

  /// Ce que la ventilation corrigée va rendre à l'accueil avant d'être
  /// reprise.
  ///
  /// Corriger 500 L en 600 L ne demande que 100 L de plus : compter le
  /// disponible sans la restitution refuserait une correction que la soute
  /// peut tenir. La base raisonne de même — elle rend d'abord, puis reprend.
  ///
  /// Rien à compter si la correction change de soute : les litres
  /// retourneront dans l'accueil de l'ancienne. Rien non plus si elle change
  /// de carburant : ce sont des colonnes séparées.
  int get _restitution {
    final t = widget.existant;
    if (t == null) return 0;
    if (t.souteId != _souteId || t.typeCarburant != _typeCarburant) return 0;
    return t.quantite;
  }

  @override
  Widget build(BuildContext context) {
    final soutes = ref.watch(soutesProvider);
    // La répartition d'accueil ne peut pas être sa propre destination.
    final cibles = ref
        .watch(repartitionsProvider)
        .where((r) => r.libelle != SouteStocksNotifier.activitesOrdinaires)
        .toList();

    return AlertDialog(
      scrollable: true,
      title: Text(
        _correction ? 'Modifier la ventilation' : 'Dépotage interne',
      ),
      content: SizedBox(
        width: 400,
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<String>(
                isExpanded: true,
                initialValue: _souteId,
                decoration: const InputDecoration(labelText: 'Soute'),
                items: [
                  for (final s in soutes)
                    DropdownMenuItem(value: s.id, child: Text(s.libelle)),
                ],
                onChanged: (v) => setState(() => _souteId = v),
                validator: (v) => v == null ? 'Requis' : null,
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                isExpanded: true,
                initialValue: _typeCarburant,
                decoration: const InputDecoration(
                  labelText: 'Type de carburant',
                ),
                items: const [
                  DropdownMenuItem(value: 'Gasoil', child: Text('Gasoil')),
                  DropdownMenuItem(value: 'Super', child: Text('Super')),
                ],
                onChanged: (v) =>
                    setState(() => _typeCarburant = v ?? _typeCarburant),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                isExpanded: true,
                initialValue: _repartitionCibleId,
                decoration: const InputDecoration(
                  labelText: 'Répartition servie',
                  helperText:
                      'Elle recevra le carburant prélevé sur les Activités '
                      'Ordinaires.',
                  helperMaxLines: 2,
                ),
                items: [
                  for (final r in cibles)
                    DropdownMenuItem(value: r.id, child: Text(r.libelle)),
                ],
                onChanged: (v) => setState(() => _repartitionCibleId = v),
                validator: (v) => v == null ? 'Requis' : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _qteCtrl,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(
                  labelText: 'Quantité (L)',
                  helperText: _souteId == null
                      ? 'Choisissez d\'abord une soute.'
                      : 'Disponible en Activités Ordinaires : '
                            '${formatMilliers(_disponible)} L de '
                            '${_typeCarburant.toLowerCase()}'
                            '${_restitution > 0 ? ', en comptant les ${formatMilliers(_restitution)} L que cette ventilation rendra' : ''}.',
                  helperMaxLines: 3,
                ),
                validator: (v) {
                  final n = int.tryParse(v ?? '');
                  if (n == null || n <= 0) return 'Quantité invalide';
                  // La base refuse de toute façon ; le dire ici évite un
                  // aller-retour et une erreur serveur à déchiffrer.
                  if (n > _disponible) {
                    return 'Il n\'y a que ${formatMilliers(_disponible)} L';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _motifCtrl,
                decoration: const InputDecoration(
                  labelText: 'Motif (facultatif)',
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _envoi ? null : () => Navigator.of(context).pop(),
          child: const Text('Annuler'),
        ),
        FilledButton(
          onPressed: _envoi ? null : _soumettre,
          child: Text(_correction ? 'Enregistrer' : 'Ventiler'),
        ),
      ],
    );
  }

  Future<void> _soumettre() async {
    if (!validerFormulaire(context, _formKey)) return;
    setState(() => _envoi = true);
    final user = ref.read(sessionProvider)!.user;
    final quantite = int.parse(_qteCtrl.text);
    final motif = _motifCtrl.text.trim();
    final ancien = widget.existant;

    try {
      final depot = ref.read(depotagesInternesProvider.notifier);
      if (ancien == null) {
        await depot.depoter(
          souteId: _souteId!,
          repartitionCibleId: _repartitionCibleId!,
          typeCarburant: _typeCarburant,
          quantite: quantite,
          motif: motif.isEmpty ? null : motif,
        );
      } else {
        await depot.corriger(
          id: ancien.id,
          souteId: _souteId!,
          repartitionCibleId: _repartitionCibleId!,
          typeCarburant: _typeCarburant,
          quantite: quantite,
          motif: motif.isEmpty ? null : motif,
        );
      }

      final cible = ref
          .read(repartitionsProvider)
          .firstWhere((r) => r.id == _repartitionCibleId);
      ref
          .read(auditProvider.notifier)
          .log(
            auteurId: user.id,
            action: ancien == null
                ? 'DEPOTAGE_INTERNE'
                : 'DEPOTAGE_INTERNE_MODIFIE',
            cible: cible.libelle,
            detail:
                '${formatMilliers(quantite)} L de $_typeCarburant '
                'vers ${cible.libelle}',
          );

      if (mounted) {
        showSuccessSnackBar(
          context,
          ancien == null
              ? '${formatMilliers(quantite)} L transférés vers ${cible.libelle}.'
              : 'Ventilation modifiée : ${formatMilliers(quantite)} L de '
                    '$_typeCarburant vers ${cible.libelle}.',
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

/// Le journal des ventilations — qui a servi quelle répartition, et quand.
class DepotagesInternesTabContent extends ConsumerWidget {
  const DepotagesInternesTabContent({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final transferts = ref.watch(depotagesInternesProvider);

    // Corriger ou annuler une ventilation revient à qui la décide : le
    // soutien pétrolier, le chef du service, l'administrateur. C'est la même
    // main que pour en enregistrer une — et la base applique la même règle,
    // sans quoi le bouton serait là sans le droit.
    final role = ref.watch(sessionProvider)?.user.role;
    final peutCorriger =
        role == RoleLogistique.soutienPetrolier ||
        role == RoleLogistique.chefSoutienTechnique ||
        role == RoleLogistique.administrateur;

    if (transferts.isEmpty) {
      return const EmptyState(
        message:
            'Aucune ventilation. Le carburant reçu reste en Activités '
            'Ordinaires jusqu\'à ce qu\'on en serve une répartition.',
        icon: Icons.call_split_rounded,
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(4, 4, 4, 100),
      itemCount: transferts.length,
      separatorBuilder: (_, _) => const SizedBox(height: 10),
      itemBuilder: (context, i) {
        final t = transferts[i];
        return Card(
          child: ListTile(
            leading: CircleAvatar(
              backgroundColor: AppColors.blue.withValues(alpha: 0.12),
              child: const Icon(
                Icons.call_split_rounded,
                color: AppColors.blue,
                size: 20,
              ),
            ),
            title: Text(
              '${formatMilliers(t.quantite)} L de ${t.typeCarburant} '
              '→ ${t.destinationLibelle}',
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            subtitle: Text(
              '${t.souteLibelle} · prélevé sur ${t.sourceLibelle}'
              '${t.motif != null ? ' · ${t.motif}' : ''}\n'
              '${DateFormat('dd/MM/yyyy HH:mm').format(t.date)}',
            ),
            isThreeLine: true,
            trailing: peutCorriger
                ? Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        tooltip: 'Modifier',
                        onPressed: () => showDialog(
                          context: context,
                          builder: (_) =>
                              DepotageInterneFormDialog(existant: t),
                        ),
                        icon: const Icon(Icons.edit_outlined),
                      ),
                      IconButton(
                        tooltip: 'Annuler cette ventilation',
                        onPressed: () => _confirmerAnnulation(context, ref, t),
                        icon: const Icon(
                          Icons.delete_outline,
                          color: AppColors.danger,
                        ),
                      ),
                    ],
                  )
                : null,
          ),
        );
      },
    );
  }
}

/// Annuler une ventilation rend le carburant à la répartition d'accueil : on
/// le dit avant, chiffre à l'appui.
///
/// Et l'on prévient quand la base va refuser. La répartition servie a pu
/// distribuer ce qu'elle avait reçu ; lui reprendre ces litres ne les ferait
/// pas revenir, cela la creuserait et gonflerait l'accueil d'autant. Le
/// bouton reste actif pour autant : l'écran peut avoir pris du retard sur la
/// base, et c'est elle qui tranche.
Future<void> _confirmerAnnulation(
  BuildContext context,
  WidgetRef ref,
  DepotageInterne t,
) async {
  final detenu = _detenuEnDestination(ref, t);
  final manque = detenu != null && detenu < t.quantite;

  final confirme = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      scrollable: true,
      title: const Text('Annuler cette ventilation'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Les ${formatMilliers(t.quantite)} L de ${t.typeCarburant} '
            'ventilés vers ${t.destinationLibelle} retourneront en '
            '${t.sourceLibelle} de ${t.souteLibelle}.',
          ),
          if (manque) ...[
            const SizedBox(height: 12),
            Text(
              '${t.destinationLibelle} ne détient plus que '
              '${formatMilliers(detenu)} L : une partie a déjà été '
              'distribuée. L\'annulation sera refusée tant que ces '
              'distributions n\'auront pas été corrigées.',
              style: const TextStyle(color: AppColors.danger),
            ),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('Garder'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(true),
          child: const Text('Annuler la ventilation'),
        ),
      ],
    ),
  );
  if (confirme != true) return;

  try {
    await ref.read(depotagesInternesProvider.notifier).annuler(t.id);
    final auteur = ref.read(sessionProvider)?.user.id;
    if (auteur != null) {
      ref
          .read(auditProvider.notifier)
          .log(
            auteurId: auteur,
            action: 'DEPOTAGE_INTERNE_ANNULE',
            cible: t.destinationLibelle,
            detail:
                '${formatMilliers(t.quantite)} L de ${t.typeCarburant} '
                'rendus à ${t.sourceLibelle}',
          );
    }
    if (context.mounted) {
      showSuccessSnackBar(
        context,
        '${formatMilliers(t.quantite)} L rendus à ${t.sourceLibelle}.',
      );
    }
  } catch (e) {
    if (!context.mounted) return;
    showErrorSnackBar(context, e, action: 'Annulation impossible');
  }
}

/// Ce que la répartition servie détient encore, du carburant ventilé. Nul si
/// sa ligne de stock n'est pas connue de l'écran.
int? _detenuEnDestination(WidgetRef ref, DepotageInterne t) {
  final ligne = ref
      .read(souteStocksProvider)
      .where((s) => s.id == t.destinationStockId);
  if (ligne.isEmpty) return null;
  return t.typeCarburant == 'Gasoil'
      ? ligne.first.qteGasoil
      : ligne.first.qteSuper;
}
