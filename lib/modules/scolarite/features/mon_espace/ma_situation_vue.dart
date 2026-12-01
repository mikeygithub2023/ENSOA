// « Ma situation » — la rubrique que l'élève ouvre pour se situer.
//
// Elle existe à part, et surtout **sans réemployer `ApprenantDetailView`**.
// Ce n'était pas un choix d'esthétique : la fiche des cadres importe les
// boîtes de dialogue qui inscrivent un apprenant, vérifient un dossier de
// pension, enregistrent une décoration ou un mouvement. Les réemployer
// faisait entrer tout ce code dans l'application de l'élève — 17 281 lignes
// au lieu de 3 000 — car `showActions` est un champ d'instance : le
// compilateur ne peut pas prouver qu'il est faux, donc il ne retire rien.
// Ces écrans étaient inatteignables à l'exécution et la RLS les aurait
// refusés de toute façon, mais ils étaient dans le binaire, lisibles par qui
// le désassemble.
//
// Ce que l'élève voit ici, et la raison de chaque ligne :
//
//  - **Mon avancement** : combien de cours et d'exercices sont à sa
//    disposition, combien de devoirs il a remis, combien lui restent. Des
//    faits dénombrables.
//  - **Mon assiduité** : ses absences et ses permissions, avec leurs dates.
//    Il doit pouvoir vérifier ce qui est porté à son compte.
//  - **Ma fiche** : ce qui l'identifie et le situe dans l'école.
//
// **Ce qui en est délibérément absent**, et qu'il faut rétablir sciemment si
// l'école le décide — chaque rubrique est une section à ajouter ici :
//
//  - toute note : moyenne, rang, contrôle continu, examen, note de devoir ;
//  - les **appréciations hebdomadaires** : ce sont des jugements, et la règle
//    de l'école est que l'élève voit des faits, pas des jugements ;
//  - les **locaux disciplinaires** : la punition se notifie par la voie
//    hiérarchique, pas par une application ;
//  - les **consultations médicales** et les antécédents : données de santé,
//    sur un téléphone qui circule ;
//  - la **filiation**, l'**urgence**, la **solde et la régie**, la carrière
//    militaire et les observations : utiles au bureau, pas à l'élève.
//
// Tout cela reste dans la base et dans la fiche des cadres. C'est l'affichage
// qui s'arrête ici, et la RLS qui tient la vraie frontière.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import 'package:sig_ensoa/core/theme.dart' hide AlertLevel, AlertLevelColor;
import '../../models/absence.dart';
import '../../models/apprenant.dart';
import '../../models/classe.dart';
import '../../models/cours.dart';
import '../../models/division.dart';
import '../../models/permission.dart';
import '../../shared/widgets/common.dart';
import '../../shared/widgets/ligne_cartes.dart';
import '../apprenants/providers/absences_providers.dart';
import '../apprenants/providers/apprenants_providers.dart';
import '../apprenants/providers/permissions_providers.dart';
import '../cours/providers/cours_providers.dart';
import '../matieres/providers/matieres_providers.dart';
import 'data/espace_eleve_repository.dart';
import 'providers/espace_eleve_providers.dart';

final _dateFmt = DateFormat('dd/MM/yyyy');

/// La rubrique « Ma situation », pour l'élève et sur sa seule fiche.
class MaSituationVue extends ConsumerWidget {
  const MaSituationVue({super.key, required this.apprenant});

  final Apprenant apprenant;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final classeId = apprenant.classeId;
    final ressources = classeId == null
        ? const AsyncValue<List<Cours>>.data(<Cours>[])
        : ref.watch(coursByClasseProvider(classeId));
    final compositions = ref.watch(mesCompositionsProvider);
    final absences = ref.watch(absencesByApprenantProvider(apprenant.id));
    final permissions = ref.watch(permissionsByApprenantProvider(apprenant.id));

    final toutes = ressources.value ?? const <Cours>[];
    final devoirs = toutes.where((r) => r.type == TypeRessource.devoir);
    final remis = (compositions.value ?? const <MaComposition>[])
        .where((c) => c.remise)
        .map((c) => c.devoirId)
        .toSet();

    final listeAbsences = absences.value ?? const <Absence>[];
    final listePermissions = permissions.value ?? const <Permission>[];

    return ListView(
      children: [
        const SectionHeader(title: 'Mon avancement'),
        const SizedBox(height: 4),
        Text(
          'Ce qui est à votre disposition, et ce que vous avez rendu. '
          'Vos notes ne paraissent pas ici : la correction revient à vos '
          'instructeurs.',
          style: TextStyle(fontSize: 13, color: AppColors.inkMuted),
        ),
        const SizedBox(height: 12),
        LigneCartes(
          cartes: [
            _Compteur(
              libelle: 'Cours',
              valeur: toutes
                  .where((r) => r.type == TypeRessource.cours)
                  .length,
              icone: Icons.menu_book_rounded,
            ),
            _Compteur(
              libelle: "Exercices d'application",
              valeur: toutes
                  .where((r) => r.type == TypeRessource.exercice)
                  .length,
              icone: Icons.assignment_turned_in_outlined,
            ),
          ],
        ),
        const SizedBox(height: 12),
        LigneCartes(
          cartes: [
            _Compteur(
              libelle: 'Devoirs remis',
              valeur: devoirs.where((d) => remis.contains(d.id)).length,
              icone: Icons.task_alt_rounded,
              couleur: AppColors.success,
            ),
            _Compteur(
              libelle: 'Devoirs à rendre',
              valeur: devoirs.where((d) => !remis.contains(d.id)).length,
              icone: Icons.pending_actions_rounded,
              couleur: AppColors.warning,
            ),
          ],
        ),
        const SizedBox(height: 24),
        const SectionHeader(title: 'Mon assiduité'),
        const SizedBox(height: 4),
        Text(
          'Ce qui est porté à votre compte. Une erreur se signale au bureau '
          'de la scolarité, qui seul peut la corriger.',
          style: TextStyle(fontSize: 13, color: AppColors.inkMuted),
        ),
        const SizedBox(height: 12),
        LigneCartes(
          cartes: [
            _Compteur(
              libelle: 'Absences',
              valeur: listeAbsences.length,
              icone: Icons.event_busy_rounded,
            ),
            _Compteur(
              libelle: 'Permissions',
              valeur: listePermissions.length,
              icone: Icons.flight_takeoff_rounded,
            ),
          ],
        ),
        if (listeAbsences.isNotEmpty) ...[
          const SizedBox(height: 12),
          _ListeFaits(
            titre: 'Mes absences',
            lignes: [
              for (final a in listeAbsences)
                _Fait(
                  principal: _periode(a.dateDebut, a.dateFin),
                  secondaire: a.motif,
                  marque: a.justifiee ? 'Justifiée' : 'Non justifiée',
                  marqueNiveau: a.justifiee
                      ? AlertLevel.success
                      : AlertLevel.warning,
                ),
            ],
          ),
        ],
        if (listePermissions.isNotEmpty) ...[
          const SizedBox(height: 12),
          _ListeFaits(
            titre: 'Mes permissions',
            lignes: [
              for (final p in listePermissions)
                _Fait(
                  principal: _periode(p.dateDepart, p.dateRetour),
                  secondaire: [
                    p.localite,
                    p.motif,
                  ].whereType<String>().where((t) => t.isNotEmpty).join(' — '),
                ),
            ],
          ),
        ],
        const SizedBox(height: 24),
        const SectionHeader(title: 'Ma fiche'),
        const SizedBox(height: 4),
        Text(
          'Ce qui vous identifie et vous situe dans l\'école. '
          'Une correction se demande au bureau de la scolarité.',
          style: TextStyle(fontSize: 13, color: AppColors.inkMuted),
        ),
        const SizedBox(height: 12),
        _Fiche(apprenant: apprenant),
        const SizedBox(height: 24),
      ],
    );
  }
}

/// Une période, écrite comme on la lit : un jour, ou du tel au tel.
///
/// Une absence sans date de fin est une absence du jour, pas une absence
/// ouverte : l'écrire « du 12/03 au … » laisserait croire qu'elle court.
String _periode(DateTime debut, DateTime? fin) {
  final d = _dateFmt.format(debut);
  if (fin == null) return d;
  final f = _dateFmt.format(fin);
  return d == f ? d : 'Du $d au $f';
}

// ---------------------------------------------------------------------------
// Ma fiche
// ---------------------------------------------------------------------------

class _Fiche extends ConsumerWidget {
  const _Fiche({required this.apprenant});

  final Apprenant apprenant;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final divisions = ref.watch(divisionsProvider).value ?? const <Division>[];
    final classes = ref.watch(classesListProvider).value ?? const <Classe>[];
    final division = divisions
        .where((d) => d.id == apprenant.divisionId)
        .firstOrNull;
    final classe = classes
        .where((c) => c.id == apprenant.classeId)
        .firstOrNull;

    final photoPath = apprenant.photoPath;
    final photo = photoPath == null
        ? const AsyncValue<String?>.data(null)
        : ref.watch(apprenantPhotoUrlProvider(photoPath));

    final naissance = apprenant.dateNaissance;
    final lieu = apprenant.lieuNaissance;
    final neLe = switch ((naissance, lieu)) {
      (null, null) => null,
      (final DateTime d, null) => 'Le ${_dateFmt.format(d)}',
      (null, final String l) => 'À $l',
      (final DateTime d, final String l) => 'Le ${_dateFmt.format(d)} à $l',
    };

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _Portrait(url: photo.value),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${apprenant.nom} ${apprenant.prenom}'.trim(),
                        style: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      if (apprenant.grade != null) ...[
                        const SizedBox(height: 2),
                        Text(
                          apprenant.grade!,
                          style: TextStyle(
                            fontSize: 13,
                            color: AppColors.inkMuted,
                          ),
                        ),
                      ],
                      const SizedBox(height: 8),
                      StatusChip(
                        label: apprenant.statut.label,
                        level: apprenant.statut == ApprenantStatut.actif
                            ? AlertLevel.success
                            : AlertLevel.warning,
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            const Divider(height: 1),
            const SizedBox(height: 12),
            _Champ(libelle: 'Matricule', valeur: apprenant.matricule),
            _Champ(libelle: 'Né(e)', valeur: neLe),
            _Champ(libelle: 'Sexe', valeur: apprenant.sexe),
            _Champ(libelle: 'Division', valeur: division?.nom),
            _Champ(
              libelle: classe?.type == ClasseType.stage ? 'Stage' : 'Phase',
              valeur: classe?.nom,
            ),
            _Champ(libelle: 'Téléphone', valeur: apprenant.telephone),
            _Champ(libelle: 'Courriel', valeur: apprenant.email),
          ],
        ),
      ),
    );
  }
}

/// Le portrait, ou son absence — jamais une case vide sans explication.
class _Portrait extends StatelessWidget {
  const _Portrait({required this.url});

  final String? url;

  @override
  Widget build(BuildContext context) {
    final adresse = url;
    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: SizedBox(
        width: 72,
        height: 90,
        child: adresse == null
            ? ColoredBox(
                color: AppColors.navy.withValues(alpha: 0.06),
                child: Icon(
                  Icons.person_outline,
                  color: AppColors.inkMuted,
                  size: 32,
                ),
              )
            : Image.network(
                adresse,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => ColoredBox(
                  color: AppColors.navy.withValues(alpha: 0.06),
                  child: Icon(
                    Icons.person_outline,
                    color: AppColors.inkMuted,
                    size: 32,
                  ),
                ),
              ),
      ),
    );
  }
}

/// Un champ de la fiche. **Un champ vide ne s'affiche pas** : une liste de
/// tirets donne l'impression d'un dossier mal tenu, alors que l'école ne
/// renseigne pas tout pour tout le monde.
class _Champ extends StatelessWidget {
  const _Champ({required this.libelle, required this.valeur});

  final String libelle;
  final String? valeur;

  @override
  Widget build(BuildContext context) {
    final texte = valeur?.trim();
    if (texte == null || texte.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 110,
            child: Text(
              libelle,
              style: TextStyle(fontSize: 12, color: AppColors.inkMuted),
            ),
          ),
          Expanded(
            child: Text(
              texte,
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Listes de faits (absences, permissions)
// ---------------------------------------------------------------------------

class _Fait {
  const _Fait({
    required this.principal,
    this.secondaire,
    this.marque,
    this.marqueNiveau = AlertLevel.info,
  });

  final String principal;
  final String? secondaire;
  final String? marque;
  final AlertLevel marqueNiveau;
}

class _ListeFaits extends StatelessWidget {
  const _ListeFaits({required this.titre, required this.lignes});

  final String titre;
  final List<_Fait> lignes;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              titre,
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 10),
            for (final ligne in lignes)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            ligne.principal,
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          if (ligne.secondaire != null &&
                              ligne.secondaire!.isNotEmpty) ...[
                            const SizedBox(height: 2),
                            Text(
                              ligne.secondaire!,
                              style: TextStyle(
                                fontSize: 12,
                                color: AppColors.inkMuted,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    if (ligne.marque != null) ...[
                      const SizedBox(width: 8),
                      StatusChip(
                        label: ligne.marque!,
                        level: ligne.marqueNiveau,
                      ),
                    ],
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Compteur
// ---------------------------------------------------------------------------

class _Compteur extends StatelessWidget {
  const _Compteur({
    required this.libelle,
    required this.valeur,
    required this.icone,
    this.couleur = AppColors.navy,
  });

  final String libelle;
  final int valeur;
  final IconData icone;
  final Color couleur;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icone, size: 20, color: couleur),
            const SizedBox(height: 10),
            Text(
              '$valeur',
              style: TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.w800,
                color: couleur,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              libelle,
              style: TextStyle(fontSize: 12, color: AppColors.inkMuted),
            ),
          ],
        ),
      ),
    );
  }
}
