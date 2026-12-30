import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import 'package:sig_ensoa/core/erreurs.dart';
import 'package:sig_ensoa/core/theme.dart' hide AlertLevel, AlertLevelColor;
import 'package:sig_ensoa/modules/scolarite/compat.dart';
import '../../models/apprenant.dart';
import '../../models/division.dart';
import '../../models/mouvement_personnel.dart';
import '../../shared/widgets/common.dart';
import 'portee_promotion.dart';
import 'providers/apprenants_providers.dart';
import 'providers/mouvements_providers.dart';
import 'situation_du_jour.dart';

/// La seconde sous-rubrique de la prise d'armes : ce que l'école a reçu, ce
/// qu'elle a rendu.
///
/// POURQUOI ELLE EXISTE. Un militaire affecté hier était, dans la liste du
/// personnel, un nom parmi deux cent cinquante-cinq — rien ne le
/// distinguait de celui qui sert ici depuis dix ans. Et un militaire
/// reversé, lui, continuait d'être compté parmi les présents d'une école
/// qu'il avait quittée. Les deux manques tiennent au même oubli : la fiche
/// gardait l'état, jamais le mouvement.
///
/// CE QU'ELLE N'EST PAS. Ce n'est pas le journal d'un militaire — celui-là
/// est sur sa fiche, et il tient les cinq natures de mouvement. Ici, on ne
/// lit que les deux qui font varier l'effectif de l'école : l'affectation
/// et le reversement.
class ArriveesEtDepartsVue extends ConsumerWidget {
  const ArriveesEtDepartsVue({
    super.key,
    required this.division,
    this.classesRetenues,
    this.apprenantsRetenus,
  });

  final Division? division;
  final Set<String>? classesRetenues;
  final Set<String>? apprenantsRetenus;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final division = this.division;
    final apprenantsAsync =
        (division != null
                ? ref.watch(apprenantsByDivisionProvider(division.id))
                : ref.watch(apprenantsListProvider))
            .dansLesClasses(classesRetenues, (a) => a.classeId)
            .pourLesApprenants(apprenantsRetenus, (a) => a.id);
    final mouvementsAsync = ref.watch(mouvementsArriveesEtDepartsProvider);

    if (apprenantsAsync.isLoading || mouvementsAsync.isLoading) {
      return const Center(child: CircularProgressIndicator());
    }
    final error = apprenantsAsync.error ?? mouvementsAsync.error;
    if (error != null) {
      return EmptyState(
        message: 'Erreur de chargement : ${messageErreur(error)}',
        icon: Icons.error_outline,
      );
    }

    final effectif = apprenantsAsync.value ?? const <Apprenant>[];
    final mouvements = mouvementsAsync.value ?? const <MouvementPersonnel>[];

    // Le dernier mouvement de chaque nature, par militaire. Le dépôt rend
    // déjà le plus récent d'abord : le premier rencontré est le bon, et
    // `putIfAbsent` garde celui-là.
    final affectations = <String, MouvementPersonnel>{};
    final reversements = <String, MouvementPersonnel>{};
    for (final m in mouvements) {
      final ou = m.nature == NatureMouvement.affectation
          ? affectations
          : m.nature == NatureMouvement.reversement
          ? reversements
          : null;
      ou?.putIfAbsent(m.apprenantId, () => m);
    }

    final nouveaux = nouveauxAffectes(effectif)
      ..sort((a, b) => _dateOuEpoque(
        affectations[b.id],
      ).compareTo(_dateOuEpoque(affectations[a.id])));
    final rendus = rendusAUneAutreUnite(effectif)
      ..sort((a, b) => _dateOuEpoque(
        reversements[b.id],
      ).compareTo(_dateOuEpoque(reversements[a.id])));

    final profil = ref.watch(currentProfileProvider).value;
    // L'administrateur et le chef du bureau RH, et eux seuls — c'est aussi
    // ce que dit la base : les politiques d'écriture d'`apprenants` ne
    // s'ouvrent qu'à eux. Le bouton suit la règle du serveur plutôt que de
    // la doubler d'une autre.
    final peutMarquer =
        profil?.role == AppRole.admin || profil?.role == AppRole.chefDivision;

    return ListView(
      padding: const EdgeInsets.only(bottom: 24),
      children: [
        _Bandeau(
          nouveaux: nouveaux.length,
          rendus: rendus.length,
          presents: presentsALEcole(effectif).length,
        ),
        const SizedBox(height: 24),
        const TitreRubrique(
          titre: 'Nouveaux affectés à l\'école',
          propos:
              'Ils viennent d\'arriver. Ils porteront ce titre jusqu\'à ce '
              'que vous les marquiez comme personnel de l\'école.',
        ),
        const SizedBox(height: 12),
        if (nouveaux.isEmpty)
          const EmptyState(
            message: 'Aucun nouvel affecté.',
            icon: Icons.move_to_inbox_outlined,
          )
        else
          for (final a in nouveaux)
            _LigneNouvelAffecte(
              apprenant: a,
              affectation: affectations[a.id],
              peutMarquer: peutMarquer,
            ),
        const SizedBox(height: 28),
        const TitreRubrique(
          titre: 'Nouveaux affectés de l\'école',
          propos:
              'Ils ont été reversés : ils ne comptent plus dans l\'effectif '
              'de l\'école. Leur dossier demeure.',
        ),
        const SizedBox(height: 12),
        if (rendus.isEmpty)
          const EmptyState(
            message: 'Aucun militaire reversé.',
            icon: Icons.logout_rounded,
          )
        else
          for (final a in rendus)
            _LigneReverse(apprenant: a, reversement: reversements[a.id]),
      ],
    );
  }

  /// Un militaire sans mouvement inscrit — une fiche ouverte avant que le
  /// journal n'existe — se range en fin de liste plutôt que de faire
  /// échouer le tri.
  static DateTime _dateOuEpoque(MouvementPersonnel? m) =>
      m?.dateEffet ?? DateTime(1900);
}

final _dateFmt = DateFormat('dd/MM/yyyy');

/// Le compte des trois, en tête : ce que l'école a, ce qu'elle vient de
/// recevoir, ce qu'elle a rendu. Les trois nombres se lisent ensemble ou
/// ils ne disent rien.
class _Bandeau extends StatelessWidget {
  const _Bandeau({
    required this.nouveaux,
    required this.rendus,
    required this.presents,
  });

  final int nouveaux;
  final int rendus;
  final int presents;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 12,
      runSpacing: 12,
      children: [
        _Compte(
          valeur: presents,
          libelle: 'Présents',
          icone: Icons.groups_outlined,
          couleur: AppColors.navy,
          pleine: true,
        ),
        _Compte(
          valeur: nouveaux,
          libelle: 'Nouveaux affectés à l\'école',
          icone: Icons.move_to_inbox_outlined,
          couleur: AppColors.success,
        ),
        _Compte(
          valeur: rendus,
          libelle: 'Nouveaux affectés de l\'école',
          icone: Icons.logout_rounded,
          couleur: AppColors.warning,
        ),
      ],
    );
  }
}

class _Compte extends StatelessWidget {
  const _Compte({
    required this.valeur,
    required this.libelle,
    required this.icone,
    required this.couleur,
    this.pleine = false,
  });

  final int valeur;
  final String libelle;
  final IconData icone;
  final Color couleur;
  final bool pleine;

  /// L’interligne est fixé pour que la hauteur réservée au
  /// libellé soit exacte, et non devinée à partir d’une valeur par
  /// défaut que la police pourrait changer.
  static const _tailleLibelle = 13.0;
  static const _interligne = 1.25;
  static const _hauteurDeuxLignes = _tailleLibelle * _interligne * 2;

  @override
  Widget build(BuildContext context) {
    final surFond = pleine ? Colors.white : couleur;
    return Container(
      width: 200,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: pleine ? couleur : AppColors.cardBg,
        borderRadius: BorderRadius.circular(AppRadii.card),
        border: Border.all(color: pleine ? couleur : AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: pleine
                  ? Colors.white.withValues(alpha: 0.12)
                  : couleur.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Icon(icone, color: surFond, size: 22),
          ),
          const SizedBox(height: 16),
          Text(
            '$valeur',
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w800,
              color: pleine ? Colors.white : AppColors.ink,
            ),
          ),
          const SizedBox(height: 4),
          // Deux lignes sont réservées quelle que soit la longueur du
          // libellé : « Présents » en tient une, « Nouveaux affectés à
          // l’école » en tient deux. Sans cette réserve, les trois cartes
          // d’un même bandeau n’auraient pas la même hauteur, et le
          // bandeau se lirait de travers.
          SizedBox(
            height: _hauteurDeuxLignes,
            child: Text(
              libelle,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: pleine ? AppColors.blueSoft : AppColors.inkMuted,
                fontSize: _tailleLibelle,
                height: _interligne,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Un titre de section et ce qu'il recouvre. Le propos n'est pas un
/// ornement : sans lui, « Nouveaux affectés » ne dit pas quand ni comment
/// on cesse d'en être.
class TitreRubrique extends StatelessWidget {
  const TitreRubrique({super.key, required this.titre, required this.propos});

  final String titre;
  final String propos;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          titre,
          style: const TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w700,
            color: AppColors.ink,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          propos,
          style: const TextStyle(color: AppColors.inkMuted, fontSize: 13),
        ),
      ],
    );
  }
}

class _LigneNouvelAffecte extends ConsumerStatefulWidget {
  const _LigneNouvelAffecte({
    required this.apprenant,
    required this.affectation,
    required this.peutMarquer,
  });

  final Apprenant apprenant;
  final MouvementPersonnel? affectation;
  final bool peutMarquer;

  @override
  ConsumerState<_LigneNouvelAffecte> createState() =>
      _LigneNouvelAffecteState();
}

class _LigneNouvelAffecteState extends ConsumerState<_LigneNouvelAffecte> {
  bool _enCours = false;

  Future<void> _marquer() async {
    final a = widget.apprenant;
    final confirme = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Marquer comme personnel de l\'école'),
        content: Text(
          '${a.nomComplet} ne figurera plus parmi les nouveaux affectés. '
          'Il reste au personnel de l\'école, et sa fiche ne change pas.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Marquer'),
          ),
        ],
      ),
    );
    if (confirme != true || !mounted) return;

    setState(() => _enCours = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref.read(apprenantsRepositoryProvider).marquerAncienPersonnel(a.id);
      ref.invalidate(apprenantsListProvider);
      ref.invalidate(apprenantByIdProvider(a.id));
      if (!mounted) return;
      messenger.showSnackBar(
        SnackBar(
          content: Text('${a.nomComplet} est du personnel de l\'école.'),
          backgroundColor: AppColors.success,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _enCours = false);
      messenger.showSnackBar(
        SnackBar(
          content: Text('Le marquage a été refusé : ${messageErreur(e)}'),
          backgroundColor: AppColors.danger,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final a = widget.apprenant;
    final m = widget.affectation;
    return _Carte(
      couleur: AppColors.success,
      titre: a.nomComplet,
      pastille: 'Nouvel affecté',
      niveau: AlertLevel.success,
      faits: [
        if ((a.grade ?? '').trim().isNotEmpty) a.grade!.trim(),
        if ((a.matricule ?? '').trim().isNotEmpty) a.matriculeAffiche!.trim(),
        if (m != null) 'Affecté le ${_dateFmt.format(m.dateEffet)}',
        if ((a.serviceAffectation ?? '').trim().isNotEmpty)
          a.serviceAffectation!.trim(),
        if ((m?.reference ?? '').trim().isNotEmpty) 'Réf. ${m!.reference}',
      ],
      action: widget.peutMarquer
          ? OutlinedButton.icon(
              onPressed: _enCours ? null : _marquer,
              icon: const Icon(Icons.how_to_reg_outlined, size: 18),
              label: Text(
                _enCours ? 'Enregistrement…' : 'Marquer comme ancien personnel',
              ),
            )
          : null,
    );
  }
}

class _LigneReverse extends StatelessWidget {
  const _LigneReverse({required this.apprenant, required this.reversement});

  final Apprenant apprenant;
  final MouvementPersonnel? reversement;

  @override
  Widget build(BuildContext context) {
    final a = apprenant;
    final m = reversement;
    return _Carte(
      couleur: AppColors.warning,
      titre: a.nomComplet,
      pastille: 'Reversé',
      niveau: AlertLevel.warning,
      faits: [
        if ((a.grade ?? '').trim().isNotEmpty) a.grade!.trim(),
        if ((a.matricule ?? '').trim().isNotEmpty) a.matriculeAffiche!.trim(),
        if (m != null) 'Reversé le ${_dateFmt.format(m.dateEffet)}',
        if ((a.unite ?? '').trim().isNotEmpty) 'Vers ${a.unite!.trim()}',
        if ((m?.reference ?? '').trim().isNotEmpty) 'Réf. ${m!.reference}',
      ],
    );
  }
}

/// Le gabarit commun aux deux listes : bande de couleur à gauche, nom,
/// pastille, faits séparés par des points médians, et au besoin une action.
class _Carte extends StatelessWidget {
  const _Carte({
    required this.couleur,
    required this.titre,
    required this.pastille,
    required this.niveau,
    required this.faits,
    this.action,
  });

  final Color couleur;
  final String titre;
  final String pastille;
  final AlertLevel niveau;
  final List<String> faits;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: AppColors.cardBg,
        borderRadius: BorderRadius.circular(AppRadii.card),
        border: Border.all(color: AppColors.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(width: 4, color: couleur),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        Text(
                          titre,
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 14,
                            color: AppColors.ink,
                          ),
                        ),
                        StatusChip(label: pastille, level: niveau),
                      ],
                    ),
                    if (faits.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Text(
                        faits.join(' · '),
                        style: const TextStyle(
                          color: AppColors.inkMuted,
                          fontSize: 13,
                        ),
                      ),
                    ],
                    if (action != null) ...[
                      const SizedBox(height: 10),
                      Align(alignment: Alignment.centerLeft, child: action!),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
