import 'package:sig_ensoa/core/erreurs.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/postes.dart';
import '../../core/roles.dart';
import '../../core/theme.dart';
import '../../models/profil.dart';
import '../../modules/logistique/features/admin/assistant_ia.dart';
import '../../modules/scolarite/features/admin/espaces_eleves_screen.dart';
import '../../modules/scolarite/models/division.dart';
import '../auth/providers/auth_providers.dart';
import 'services_screen.dart';
import 'modifier_compte_dialog.dart';
import 'nouveau_compte_dialog.dart';
import 'providers/comptes_providers.dart';
import 'providers/profils_personnalises_providers.dart';
import 'regroupement_comptes.dart';

enum _Rubrique { comptes, services, espacesEleves, assistant }

/// L'administration : les comptes du personnel, et les espaces des élèves.
///
/// Les deux ne se ressemblent pas et c'est voulu. Un compte du personnel
/// s'ouvre un par un, à un poste. Un espace élève s'ouvre par classe entière,
/// et son identifiant est le numéro de téléphone de l'élève.
class AdministrationScreen extends ConsumerStatefulWidget {
  const AdministrationScreen({super.key});

  @override
  ConsumerState<AdministrationScreen> createState() =>
      _AdministrationScreenState();
}

class _AdministrationScreenState extends ConsumerState<AdministrationScreen> {
  _Rubrique _rubrique = _Rubrique.comptes;

  @override
  Widget build(BuildContext context) {
    final moi = ref.watch(profilCourantProvider).value;
    // Ouvrir l'espace d'un élève est un acte de la scolarité : un chef de
    // service du soutien technique n'a pas à y toucher.
    final espaces = moi != null && moi.peut(Permission.administrerScolarite);
    // L'assistant interroge les données du domaine que l'on commande : il est
    // ouvert à l'administrateur comme au chef du Soutien Technique, et la
    // fonction serveur borne ce que chacun peut lui faire lire.
    final assistant =
        moi != null &&
        (moi.peut(Permission.administrerScolarite) ||
            moi.peut(Permission.administrerPlateforme));

    final services = moi != null && moi.peut(Permission.administrerPlateforme);

    if (!espaces && !assistant && !services) return const _Comptes();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SegmentedButton<_Rubrique>(
          segments: [
            const ButtonSegment(
              value: _Rubrique.comptes,
              label: Text('Comptes du personnel'),
              icon: Icon(Icons.badge_rounded, size: 18),
            ),
            // Les services que l'école crée elle-même : seul l'administrateur
            // les ouvre, et c'est lui qui nomme les comptes qui s'y rattachent.
            if (services)
              const ButtonSegment(
                value: _Rubrique.services,
                label: Text('Services'),
                icon: Icon(Icons.workspaces_rounded, size: 18),
              ),
            if (espaces)
              const ButtonSegment(
                value: _Rubrique.espacesEleves,
                label: Text('Espaces élèves'),
                icon: Icon(Icons.groups_rounded, size: 18),
              ),
            if (assistant)
              const ButtonSegment(
                value: _Rubrique.assistant,
                label: Text('Assistant'),
                icon: Icon(Icons.auto_awesome_rounded, size: 18),
              ),
          ],
          selected: {_rubrique},
          showSelectedIcon: false,
          onSelectionChanged: (choix) =>
              setState(() => _rubrique = choix.first),
        ),
        const SizedBox(height: 16),
        Expanded(
          child: switch (_rubrique) {
            _Rubrique.comptes => const _Comptes(),
            _Rubrique.services => const ServicesScreen(),
            _Rubrique.espacesEleves => const EspacesElevesScreen(),
            _Rubrique.assistant => const AssistantIa(),
          },
        ),
      ],
    );
  }
}

/// Les comptes du personnel — ouverture, modification, désactivation,
/// suppression. On y nomme quelqu'un à un POSTE, pas à un rôle de module :
/// c'est le poste qui décide des rôles à poser.
class _Comptes extends ConsumerStatefulWidget {
  const _Comptes();

  @override
  ConsumerState<_Comptes> createState() => _ComptesState();
}

class _ComptesState extends ConsumerState<_Comptes> {
  final _rechercheCtrl = TextEditingController();
  String _recherche = '';

  @override
  void dispose() {
    _rechercheCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final comptes = ref.watch(comptesProvider);
    final moi = ref.watch(profilCourantProvider).value;
    // Elles disent lequel des deux postes qui partagent le rôle
    // `chef_division` chaque compte occupe.
    final divisions = ref.watch(divisionsProvider).value;
    final monPoste = moi == null
        ? null
        : posteDepuisRoles(moi.roleScolarite, moi.roleLogistique);
    final sousMonAutorite = postesCreables[monPoste] ?? const <Poste>{};
    final services = <String, String>{
      for (final p in ref.watch(profilsPersonnalisesProvider).value ?? const [])
        p.id: p.libelle,
    };

    return comptes.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Center(
        child: Text(
          'Comptes illisibles : ${messageErreur(e)}',
          style: const TextStyle(color: AppColors.danger),
        ),
      ),
      data: (liste) {
        final filtres = liste
            .where((c) => _correspond(c, divisions))
            .toList();

        return ListView(
          children: [
            TextField(
              controller: _rechercheCtrl,
              decoration: InputDecoration(
                hintText: 'Rechercher un compte (nom, identifiant, poste)…',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: _recherche.isEmpty
                    ? null
                    : IconButton(
                        icon: const Icon(Icons.close),
                        onPressed: () => setState(() {
                          _rechercheCtrl.clear();
                          _recherche = '';
                        }),
                      ),
              ),
              onChanged: (v) => setState(() => _recherche = v),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Comptes (${filtres.length})',
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                      color: AppColors.ink,
                    ),
                  ),
                ),
                if (sousMonAutorite.isNotEmpty)
                  FilledButton.icon(
                    onPressed: () => showDialog(
                      context: context,
                      builder: (_) => const NouveauCompteDialog(),
                    ),
                    icon: const Icon(Icons.person_add_alt_1_rounded, size: 18),
                    label: const Text('Ouvrir un compte'),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            if (filtres.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 48),
                child: Center(
                  child: Text(
                    'Aucun compte pour cette recherche.',
                    style: TextStyle(color: AppColors.inkMuted),
                  ),
                ),
              ),
            for (final (cellule, membres) in regrouperComptes(
              filtres,
              services,
              divisions: divisions,
            )) ...[
              _EnteteCellule(titre: cellule, nombre: membres.length),
              for (final compte in membres) ...[
                _Carte(
                  compte: compte,
                  cestMoi: compte.id == moi?.id,
                  sousMonAutorite: sousMonAutorite.contains(
                    posteDuCompte(compte, divisions),
                  ),
                ),
                const SizedBox(height: 12),
              ],
              const SizedBox(height: 12),
            ],
          ],
        );
      },
    );
  }

  bool _correspond(Profil compte, List<Division>? divisions) {
    if (_recherche.trim().isEmpty) return true;
    final poste = posteDuCompte(compte, divisions);
    final champs = [
      compte.nomComplet,
      compte.matricule ?? '',
      compte.grade ?? '',
      compte.appellation(poste?.libelle),
    ].join(' ').toLowerCase();
    return champs.contains(_recherche.trim().toLowerCase());
  }
}

/// Le titre d'une cellule, au-dessus de ses comptes.
class _EnteteCellule extends StatelessWidget {
  const _EnteteCellule({required this.titre, required this.nombre});

  final String titre;
  final int nombre;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 4, top: 4, bottom: 10),
      child: Row(
        children: [
          Text(
            titre,
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w800,
              color: AppColors.navy,
            ),
          ),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            decoration: BoxDecoration(
              color: AppColors.navy.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(999),
            ),
            child: Text(
              '$nombre',
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: AppColors.navy,
              ),
            ),
          ),
          const SizedBox(width: 12),
          const Expanded(child: Divider(color: AppColors.border, height: 1)),
        ],
      ),
    );
  }
}

class _Carte extends ConsumerStatefulWidget {
  const _Carte({
    required this.compte,
    required this.cestMoi,
    required this.sousMonAutorite,
  });

  final Profil compte;
  final bool cestMoi;
  final bool sousMonAutorite;

  @override
  ConsumerState<_Carte> createState() => _CarteState();
}

class _CarteState extends ConsumerState<_Carte> {
  bool _enCours = false;

  @override
  Widget build(BuildContext context) {
    final compte = widget.compte;
    final poste = posteDepuisRoles(compte.roleScolarite, compte.roleLogistique);

    // Un compte dont le poste n'est pas reconnu — deux rôles qui ne
    // correspondent à aucun poste, ou aucun rôle du tout — n'appartenait à
    // l'autorité de personne : il était donc impossible à corriger comme à
    // supprimer. C'est précisément celui qu'il faut pouvoir reprendre en
    // main, et cela revient à qui ouvre les comptes.
    final orphelin = poste == null;
    // Deux permissions, et pas une seule. Se désactiver ou se supprimer
    // fermerait la porte derrière soi — cela reste interdit. Mais corriger son
    // nom, son grade, ou écrire « Commandant de l'école » sur son propre
    // compte ne met rien en péril, et jusqu'ici c'était impossible : le seul
    // administrateur de l'école n'avait personne pour le faire à sa place.
    final modifiable = widget.sousMonAutorite || orphelin;
    final revocable = modifiable && !widget.cestMoi;

    return Card(
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor:
              (compte.actif ? AppColors.success : AppColors.inkMuted)
                  .withValues(alpha: 0.12),
          child: Icon(
            Icons.person_outline,
            color: compte.actif ? AppColors.success : AppColors.inkMuted,
          ),
        ),
        title: Text(
          compte.identiteComplete,
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
        subtitle: Text(
          '${compte.matricule ?? "sans identifiant"} · '
          '${compte.appellation(poste?.libelle)}',
        ),
        trailing: Wrap(
          spacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            if (compte.doitChangerMotDePasse)
              const _Pastille(
                libelle: 'Mot de passe à changer',
                couleur: AppColors.warning,
              ),
            _Pastille(
              libelle: compte.actif ? 'Actif' : 'Désactivé',
              couleur: compte.actif ? AppColors.blueDeep : AppColors.inkMuted,
            ),
            if (widget.cestMoi)
              const Padding(
                padding: EdgeInsets.only(left: 6),
                child: Text(
                  'vous',
                  style: TextStyle(fontSize: 12, color: AppColors.inkMuted),
                ),
              ),
            if (modifiable) ...[
              IconButton(
                tooltip: 'Modifier',
                onPressed: _enCours
                    ? null
                    : () => showDialog(
                        context: context,
                        builder: (_) => ModifierCompteDialog(
                          compte: compte,
                          cestMoi: widget.cestMoi,
                        ),
                      ),
                icon: const Icon(Icons.edit_outlined),
              ),
              if (revocable) ...[
                // Débloquer quelqu'un qui a perdu son mot de passe. Pas
                // pour soi : son propre mot de passe se change en le
                // connaissant, dans l'écran prévu pour cela.
                IconButton(
                  tooltip: 'Réinitialiser le mot de passe',
                  onPressed: _enCours ? null : _reinitialiser,
                  icon: const Icon(Icons.lock_reset_rounded),
                ),
                IconButton(
                  tooltip: compte.actif ? 'Désactiver' : 'Réactiver',
                  onPressed: _enCours ? null : _basculerActivation,
                  icon: Icon(
                    compte.actif
                        ? Icons.block_outlined
                        : Icons.check_circle_outline,
                  ),
                ),
                IconButton(
                  tooltip: 'Supprimer',
                  onPressed: _enCours ? null : _confirmerSuppression,
                  icon: const Icon(
                    Icons.delete_outline,
                    color: AppColors.danger,
                  ),
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }

  Future<void> _basculerActivation() async {
    await _agir(
      () => ref
          .read(comptesRepositoryProvider)
          .changerActivation(widget.compte.id, !widget.compte.actif),
    );
  }

  Future<void> _confirmerSuppression() async {
    final confirme = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true,
        title: const Text('Supprimer le compte'),
        content: Text(
          "Le compte de ${widget.compte.identiteComplete} sera supprimé "
          "définitivement. Pour conserver la trace de ce qu'il a saisi, "
          "préférez le désactiver.",
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Supprimer'),
          ),
        ],
      ),
    );
    if (confirme != true) return;
    await _agir(
      () => ref.read(comptesRepositoryProvider).supprimer(widget.compte.id),
    );
  }

  /// Pose un mot de passe provisoire sur un compte qui n'est pas le sien.
  ///
  /// Jusqu'ici il fallait ouvrir la console Supabase pour débloquer un agent
  /// qui avait perdu le sien : qui tient les comptes doit pouvoir les
  /// rouvrir depuis l'application.
  ///
  /// Le mot de passe est saisi plutôt que tiré au hasard — l'administrateur
  /// doit le dire à l'intéressé, et un mot de passe illisible se recopie
  /// mal. Il devra être remplacé à la première connexion.
  Future<void> _reinitialiser() async {
    final ctrl = TextEditingController();
    final cle = GlobalKey<FormState>();
    final nouveau = await showDialog<String>(
      context: context,
      builder: (_) => AlertDialog(
        title: Text(
          'Mot de passe de ${widget.compte.matricule ?? 'ce compte'}',
        ),
        content: SizedBox(
          width: 400,
          child: Form(
            key: cle,
            child: TextFormField(
              controller: ctrl,
              autofocus: true,
              decoration: const InputDecoration(
                labelText: 'Mot de passe provisoire',
                helperText:
                    "Dites-le à l'intéressé : il devra le remplacer à sa "
                    'première connexion.',
                helperMaxLines: 2,
              ),
              validator: (v) => (v == null || v.trim().length < 8)
                  ? 'Au moins 8 caractères'
                  : null,
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: () {
              if (cle.currentState?.validate() ?? false) {
                Navigator.of(context).pop(ctrl.text.trim());
              }
            },
            child: const Text('Réinitialiser'),
          ),
        ],
      ),
    );
    ctrl.dispose();
    if (nouveau == null || !mounted) return;

    final messager = ScaffoldMessenger.of(context);
    await _agir(
      () => ref
          .read(comptesRepositoryProvider)
          .reinitialiserMotDePasse(id: widget.compte.id, motDePasse: nouveau),
    );
    if (mounted) {
      messager.showSnackBar(
        const SnackBar(
          content: Text(
            'Mot de passe réinitialisé. Il devra être changé à la première '
            'connexion.',
          ),
        ),
      );
    }
  }

  Future<void> _agir(Future<void> Function() action) async {
    final messager = ScaffoldMessenger.of(context);
    setState(() => _enCours = true);
    try {
      await action();
      ref.invalidate(comptesProvider);
    } catch (e) {
      messager.showSnackBar(
        SnackBar(
          content: Text(messageErreur(e)),
          backgroundColor: AppColors.danger,
        ),
      );
    } finally {
      if (mounted) setState(() => _enCours = false);
    }
  }
}

/// Badge de statut en pilule — fond teinté, texte plein.
class _Pastille extends StatelessWidget {
  const _Pastille({required this.libelle, required this.couleur});

  final String libelle;
  final Color couleur;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: couleur.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(AppRadii.pill),
      ),
      child: Text(
        libelle,
        style: TextStyle(
          color: couleur,
          fontSize: 11,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}
