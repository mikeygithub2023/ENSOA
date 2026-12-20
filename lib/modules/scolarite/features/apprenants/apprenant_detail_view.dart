import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart' show networkImage;

import 'package:sig_ensoa/core/erreurs.dart';
import 'package:sig_ensoa/core/telephone.dart';
import 'package:sig_ensoa/core/theme.dart' hide AlertLevel, AlertLevelColor;
import '../../models/absence.dart';
import '../../models/apprenant.dart';
import '../../models/classe.dart';
import '../../models/consultation_medicale.dart';
import '../../models/controle.dart';
import '../../models/decoration.dart';
import '../../models/diplome_personnel.dart';
import '../../models/division.dart';
import '../../models/local_disciplinaire.dart';
import '../../models/matiere.dart';
import '../../models/note.dart';
import '../../models/pension.dart';
import '../../models/permission.dart';
import 'package:sig_ensoa/modules/scolarite/compat.dart';
import '../../models/section.dart';
import '../../models/sous_module.dart';
import '../../shared/widgets/common.dart';
import '../../shared/widgets/pdf_preview_dialog.dart';
import '../matieres/providers/matieres_providers.dart';
import 'antecedents_medicaux_dialog.dart';
import 'appreciations_section.dart';
import 'fiche_apprenant_pdf.dart';
import 'import_photos.dart';
import 'pdf_fonts.dart';
import 'moyennes.dart';
import 'pension_bilan.dart';
import 'register_decoration_dialog.dart';
import 'register_mouvement_dialog.dart';
import 'verifier_dossier_pension_dialog.dart';
import 'providers/absences_providers.dart';
import 'providers/apprenants_providers.dart';
import 'providers/decorations_providers.dart';
import 'providers/mouvements_providers.dart';
import 'providers/pension_providers.dart';
import 'providers/locaux_disciplinaires_providers.dart';
import 'providers/consultations_medicales_providers.dart';
import 'providers/controles_providers.dart';
import 'providers/permissions_providers.dart';
import 'providers/sous_modules_providers.dart';
import 'providers/sport_providers.dart';
import 'register_apprenant_dialog.dart';
import 'statistiques_apprenant_section.dart';

/// Le sexe tel qu'on le lit sur une fiche, plutôt que la lettre stockée.
/// Il décide du barème appliqué aux épreuves sportives, d'où sa place en
/// tête de l'identité.
String _libelleSexe(String? valeur) => switch (valeur) {
  'M' => 'Masculin',
  'F' => 'Féminin',
  _ => '—',
};

/// Une date telle qu'on la lit sur une fiche, ou un tiret.
String _dateCourte(DateTime? date) =>
    date == null ? '—' : DateFormat('dd/MM/yyyy').format(date);

/// La date de naissance, suivie de l'âge que l'état nominatif porte en
/// colonne AGE. L'âge est recalculé ici même : il n'est pas rangé en base.
String _naissanceEtAge(DateTime? naissance) {
  if (naissance == null) return '—';
  final jour = DateFormat('dd/MM/yyyy').format(naissance);
  final ans = ageEnAnnees(naissance);
  return ans == null ? jour : '$jour ($ans ans)';
}

/// Regroupe les chiffres d'un numéro par paires ("0908070405" ->
/// "09 08 07 04 05") pour l'affichage. Les caractères non numériques
/// (espaces déjà présents, "RAS", etc.) sont laissés tels quels.
/// Panneau d'identité/carrière d'un apprenant — reprend toutes les rubriques
/// de la fiche signalétique saisies à l'enregistrement, avec les actions
/// Modifier/Supprimer, puis ses statistiques personnelles et le détail de
/// ses permissions, absences, consultations et notes.
class ApprenantDetailView extends ConsumerWidget {
  const ApprenantDetailView({
    super.key,
    required this.apprenant,
    required this.division,
    required this.classe,
    this.showActions = true,
  });

  final Apprenant apprenant;
  final Division division;

  /// Hors Formation Continue, une promotion ne se découpe pas : son groupe
  /// unique porte le nom de la promotion et n'est qu'un détail de la base
  /// (migration du 21/12/2026). L'élève y est donc dit de sa promotion.
  String get _libelleClasse =>
      division.decoupeEnPhases ? 'Classe' : 'Promotion';

  /// La phase ou le stage où il se trouve. Nulle pour le personnel de
  /// l'école : il n'est pas en formation, et tout ce qui relève du cursus
  /// — notes, contrôles, statistiques de promotion — disparaît alors de la
  /// fiche plutôt que de s'y afficher vide.
  final Classe? classe;
  final bool showActions;

  /// Imprime la fiche : mêmes informations qu'à l'écran, sur une feuille.
  ///
  /// La PHOTO N'EST PAS BLOQUANTE. Elle vient du réseau, et le réseau de
  /// l'école tombe ; une fiche qui refuserait de s'imprimer parce qu'un
  /// portrait n'a pas pu être téléchargé serait une mauvaise fiche. En cas
  /// d'échec, le document garde le cadre vide, prêt à recevoir une photo
  /// collée.
  ///
  /// Les DIPLÔMES sont pris à l'état déjà chargé par la fiche, sans nouvelle
  /// requête : s'ils ne sont pas encore là, on imprime sans plutôt que de
  /// faire attendre devant un bouton qui ne répond pas.
  Future<void> _imprimerLaFiche(
    BuildContext context,
    WidgetRef ref, {
    String? classeNom,
    String? sectionNom,
    String? photoUrl,
  }) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final armoiries = pw.MemoryImage(
        (await rootBundle.load(
          'assets/images/armoiries_ci.png',
        )).buffer.asUint8List(),
      );

      pw.ImageProvider? photo;
      if (photoUrl != null) {
        try {
          photo = await networkImage(photoUrl);
        } catch (_) {
          // Voir le commentaire ci-dessus : on imprime sans la photo.
        }
      }

      final diplomes = apprenant.aUnEtatNominatif
          ? (ref.read(diplomesPersonnelProvider(apprenant.id)).value ??
                const <DiplomePersonnel>[])
          : const <DiplomePersonnel>[];

      final doc = buildFicheApprenantPdf(
        apprenant,
        armoiries: armoiries,
        theme: await chargerThemePdf(),
        diplomes: diplomes,
        classeNom: classeNom,
        libelleClasse: _libelleClasse,
        sectionNom: sectionNom,
        divisionNom: division.nom,
        photo: photo,
      );
      final bytes = await doc.save();
      if (!context.mounted) return;
      await showPdfPreviewDialog(context, bytes);
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(
          content: Text('Erreur : ${messageErreur(e)}'),
          backgroundColor: AppColors.danger,
        ),
      );
    }
  }

  /// Pose une photo sur cette fiche, directement.
  ///
  /// Le formulaire de modification sait le faire, mais il faut l'ouvrir,
  /// traverser ses cinq étapes et tout réenregistrer pour un seul visage.
  /// Ici, on choisit le fichier et c'est fait.
  Future<void> _importerLaPhoto(BuildContext context, WidgetRef ref) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final choix = await FilePicker.platform.pickFiles(
        type: FileType.image,
        withData: true,
      );
      if (choix == null) return;
      final fichier = choix.files.single;
      final octets = fichier.bytes;
      if (octets == null) return;
      // Même limite que l'import en masse : le dépôt de l'école est le
      // même, et une photo de fiche n'a pas besoin de plus.
      if (octets.lengthInBytes > poidsMaxPhoto) {
        messenger.showSnackBar(
          SnackBar(
            content: Text(
              'Photo trop lourde (${formatPoids(octets.lengthInBytes)}) : '
              '${formatPoids(poidsMaxPhoto)} au plus.',
            ),
            backgroundColor: AppColors.danger,
          ),
        );
        return;
      }
      await ref
          .read(apprenantsRepositoryProvider)
          .poserPhoto(
            apprenantId: apprenant.id,
            bytes: octets,
            fileName: fichier.name,
          );
      // Le chemin ne change pas quand l'extension est la même : c'est
      // l'URL signée qu'il faut refaire, sinon l'écran garde l'ancienne.
      ref.invalidate(apprenantsListProvider);
      ref.invalidate(apprenantByIdProvider(apprenant.id));
      ref.invalidate(apprenantPhotoUrlProvider);
      messenger.showSnackBar(
        const SnackBar(
          content: Text('Photo posée.'),
          backgroundColor: AppColors.success,
        ),
      );
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(
          content: Text('Photo refusée : ${messageErreur(e)}'),
          backgroundColor: AppColors.danger,
        ),
      );
    }
  }

  Future<void> _confirmDelete(BuildContext context, WidgetRef ref) async {
    final messenger = ScaffoldMessenger.of(context);
    final router = GoRouter.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true,
        title: const Text('Supprimer cet apprenant'),
        content: Text(
          'Voulez-vous vraiment supprimer la fiche de ${apprenant.nomComplet} ? Cette action est irréversible.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Annuler'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text(
              'Supprimer',
              style: TextStyle(color: AppColors.danger),
            ),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    try {
      await ref
          .read(apprenantsRepositoryProvider)
          .deleteApprenant(apprenant.id);
      ref.invalidate(apprenantsListProvider);
      if (router.canPop()) {
        router.pop();
      } else {
        router.go('/apprenants');
      }
      messenger.showSnackBar(
        const SnackBar(
          content: Text('Apprenant supprimé.'),
          backgroundColor: AppColors.success,
        ),
      );
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(
          content: Text('Erreur : ${messageErreur(e)}'),
          backgroundColor: AppColors.danger,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final diplomesAsync = ref.watch(apprenantDiplomesProvider(apprenant.id));
    // Les diplômes militaires et civils, autant qu'il en a — seulement pour
    // une fiche qui tient un état nominatif.
    final diplomesPersonnel = apprenant.aUnEtatNominatif
        ? ref.watch(diplomesPersonnelProvider(apprenant.id))
        : null;
    final permissionsAsync = ref.watch(
      permissionsByApprenantProvider(apprenant.id),
    );
    final absencesAsync = ref.watch(absencesByApprenantProvider(apprenant.id));
    final locauxAsync = ref.watch(
      locauxDisciplinairesByApprenantProvider(apprenant.id),
    );
    final consultationsAsync = ref.watch(
      consultationsMedicalesByApprenantProvider(apprenant.id),
    );
    final notesAsync = ref.watch(notesByApprenantProvider(apprenant.id));
    // Le personnel n'a ni phase ni notes : on ne va pas chercher pour lui
    // ce qui n'existe pas.
    final classe = this.classe;
    final controlesAsync = classe == null
        ? null
        : ref.watch(controlesByClasseProvider(classe.id));
    final matieresAsync = ref.watch(matieresCatalogueProvider);
    final sousModulesAsync = classe == null
        ? null
        : ref.watch(sousModulesByClasseProvider(classe.id));
    final sectionNom = apprenant.sectionId == null
        ? null
        : (ref.watch(sectionsListProvider).value ?? const <Section>[])
              .where((s) => s.id == apprenant.sectionId)
              .firstOrNull
              ?.nom;
    final performancesAsync = ref.watch(
      performancesApprenantProvider(apprenant.id),
    );
    final photoPath = apprenant.photoPath;
    final photoUrlAsync = photoPath == null
        ? null
        : ref.watch(apprenantPhotoUrlProvider(photoPath));
    final role = ref.watch(currentProfileProvider).value?.role;
    final canSeeAntecedents = role == AppRole.admin || role == AppRole.medecin;

    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              IconButton(
                icon: const Icon(Icons.arrow_back),
                tooltip: 'Retour',
                onPressed: () => context.canPop()
                    ? context.pop()
                    : context.go('/scolarite/apprenants'),
              ),
              const SizedBox(width: 8),
              CircleAvatar(
                radius: 28,
                backgroundColor: AppColors.blueMist,
                backgroundImage: photoUrlAsync?.value != null
                    ? NetworkImage(photoUrlAsync!.value!)
                    : null,
                child: photoUrlAsync?.value != null
                    ? null
                    : const Icon(
                        Icons.person_outline,
                        color: AppColors.blueDeep,
                        size: 26,
                      ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      apprenant.nomComplet,
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                        color: AppColors.ink,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _Matricule(
                          apprenant: apprenant,
                          siAbsent: 'Sans matricule',
                          style: const TextStyle(
                            color: AppColors.inkMuted,
                            fontSize: 13,
                          ),
                        ),
                        Flexible(
                          child: Text(
                            ' · ${division.nom}',
                            style: const TextStyle(
                              color: AppColors.inkMuted,
                              fontSize: 13,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              StatusChip(
                label: apprenant.statut.label,
                level: apprenant.statut == ApprenantStatut.actif
                    ? AlertLevel.success
                    : AlertLevel.warning,
              ),
              const SizedBox(width: 8),
              IconButton(
                icon: const Icon(Icons.print_outlined),
                tooltip: 'Imprimer la fiche',
                onPressed: () => _imprimerLaFiche(
                  context,
                  ref,
                  classeNom: classe?.nom,
                  sectionNom: sectionNom,
                  photoUrl: photoUrlAsync?.value,
                ),
              ),
              if (canSeeAntecedents) ...[
                const SizedBox(width: 8),
                IconButton(
                  icon: const Icon(Icons.assignment_outlined),
                  tooltip: 'Antécédents médicaux',
                  onPressed: () => showAntecedentsMedicauxDialog(
                    context,
                    apprenant: apprenant,
                  ),
                ),
              ],
              if (showActions) ...[
                const SizedBox(width: 8),
                IconButton(
                  icon: const Icon(Icons.add_a_photo_outlined),
                  tooltip: apprenant.photoPath == null
                      ? 'Importer la photo'
                      : 'Remplacer la photo',
                  onPressed: () => _importerLaPhoto(context, ref),
                ),
                IconButton(
                  icon: const Icon(Icons.edit_outlined),
                  tooltip: 'Modifier',
                  onPressed: () => showRegisterApprenantDialog(
                    context,
                    division: division,
                    classe: classe,
                    existing: apprenant,
                  ),
                ),
                IconButton(
                  icon: const Icon(
                    Icons.delete_outline,
                    color: AppColors.danger,
                  ),
                  tooltip: 'Supprimer',
                  onPressed: () => _confirmDelete(context, ref),
                ),
              ],
            ],
          ),
          const SizedBox(height: 24),
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: Card(
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const SectionHeader(title: 'Carrière'),
                          const SizedBox(height: 10),
                          _InfoRow(label: 'Type', value: apprenant.type.label),
                          if (classe != null)
                            _InfoRow(
                              label: apprenant.type == ApprenantType.eleve
                                  ? _libelleClasse
                                  : 'Stage',
                              value: classe.nom,
                            ),
                          // La section ne concerne que les élèves : ni le
                          // stagiaire ni le personnel n'en ont une, et la
                          // ligne resterait vide pour eux.
                          if (apprenant.type == ApprenantType.eleve)
                            _InfoRow(
                              label: 'Section',
                              value: sectionNom ?? 'Non affecté',
                            ),
                          _InfoRow(
                            label: 'Grade',
                            value: apprenant.grade ?? '—',
                          ),
                          // L'état nominatif de la DORH. Il ne paraît que
                          // sur les fiches qui en relèvent : une fiche
                          // d'élève n'a pas à montrer quinze tirets.
                          if (apprenant.aUnEtatNominatif) ...[
                            _InfoRow(
                              label: 'Catégorie',
                              value:
                                  libelleCategorie(apprenant.categorie) ?? '—',
                            ),
                            _InfoRow(
                              label: 'Code grade DORH',
                              value: apprenant.codeGrade?.toString() ?? '—',
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 20),
                Expanded(
                  child: Card(
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const SectionHeader(title: 'Identité'),
                          const SizedBox(height: 10),
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              _PhotoField(photoUrl: photoUrlAsync?.value),
                              const SizedBox(width: 16),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    _InfoRow(
                                      label: 'Téléphone',
                                      value: telephoneLisible(
                                        apprenant.telephone,
                                      ),
                                    ),
                                    _InfoRow(
                                      label: 'Sexe',
                                      value: _libelleSexe(apprenant.sexe),
                                    ),
                                    _InfoRow(
                                      label: 'Né(e) le',
                                      value: _naissanceEtAge(
                                        apprenant.dateNaissance,
                                      ),
                                    ),
                                    _InfoRow(
                                      label: 'Lieu de naissance',
                                      value: apprenant.lieuNaissance ?? '—',
                                    ),
                                    _InfoRow(
                                      label: 'E-mail',
                                      value: apprenant.email ?? '—',
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          // Ce que la DORH tient d'un militaire : où il sert, et depuis
          // quand. Absent des fiches qui n'en relèvent pas.
          if (apprenant.aUnEtatNominatif) ...[
            const SizedBox(height: 20),
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    child: Card(
                      child: Padding(
                        padding: const EdgeInsets.all(20),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const SectionHeader(title: 'Affectation'),
                            const SizedBox(height: 16),
                            _InfoRow(
                              label: 'Unité d\'appartenance',
                              value: apprenant.unite ?? '—',
                            ),
                            _InfoRow(
                              label: 'Position statutaire',
                              value: apprenant.positionStatutaire ?? '—',
                            ),
                            _InfoRow(
                              label: 'Service d\'affectation',
                              value: apprenant.serviceAffectation ?? '—',
                            ),
                            _InfoRow(
                              label: 'Emploi tenu',
                              value: apprenant.emploiTenu ?? '—',
                            ),
                            _InfoRow(
                              label: 'Arrivée dans l\'unité',
                              value: _dateCourte(apprenant.dateArriveeUnite),
                            ),
                            // La colonne DUREE EN UNITE, recalculée à
                            // l'ouverture comme l'âge.
                            _InfoRow(
                              label: 'Durée en unité',
                              value:
                                  dureeEnUnite(apprenant.dateArriveeUnite) ??
                                  '—',
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 20),
                  Expanded(
                    child: Card(
                      child: Padding(
                        padding: const EdgeInsets.all(20),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const SectionHeader(title: 'Carrière militaire'),
                            const SizedBox(height: 16),
                            _InfoRow(
                              label: 'Mécano',
                              value: apprenant.numeroMecano ?? '—',
                            ),
                            _InfoRow(
                              label: 'Matricule',
                              value: '',
                              enfant: _Matricule(
                                apprenant: apprenant,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            _InfoRow(
                              label: 'Début de service',
                              value: _dateCourte(apprenant.dateDebutService),
                            ),
                            _InfoRow(
                              label: 'Nomination au grade',
                              value: _dateCourte(apprenant.dateNomination),
                            ),
                            _InfoRow(
                              label: 'Départ à la retraite',
                              value: _dateCourte(apprenant.dateRetraite),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 20),
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: Card(
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const SectionHeader(title: 'Filiation'),
                          const SizedBox(height: 16),
                          _InfoRow(
                            label: 'Ethnie',
                            value: apprenant.ethnie ?? '—',
                          ),
                          _InfoRow(
                            label: 'Situation matrimoniale',
                            value: apprenant.situationMatrimoniale ?? '—',
                          ),
                          _InfoRow(
                            label: 'Enfant(s)',
                            value: apprenant.nombreEnfants?.toString() ?? '—',
                          ),
                          _InfoRow(
                            label: 'Nom et prénoms du père',
                            value: apprenant.nomPere ?? '—',
                          ),
                          _InfoRow(
                            label: 'Nom et prénoms de la mère',
                            value: apprenant.nomMere ?? '—',
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 20),
                Expanded(
                  child: Card(
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const SectionHeader(title: 'Urgence & santé'),
                          const SizedBox(height: 16),
                          _InfoRow(
                            label: 'Contact d\'urgence',
                            value: apprenant.urgenceNom ?? '—',
                          ),
                          _InfoRow(
                            label: 'Lien de parenté',
                            value: apprenant.urgenceLien ?? '—',
                          ),
                          _InfoRow(
                            label: 'Contact(s)',
                            value: telephoneLisible(apprenant.urgenceContact),
                          ),
                          _InfoRow(
                            label: 'Taille / Poids',
                            value:
                                '${apprenant.tailleCm != null ? "${apprenant.tailleCm} cm" : "—"} / '
                                '${apprenant.poidsKg != null ? "${apprenant.poidsKg} kg" : "—"}',
                          ),
                          _InfoRow(
                            label: 'Groupe sanguin',
                            value: apprenant.groupeSanguin ?? '—',
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          // Le brevet militaire et la régie qui paie : deux rubriques de
          // l'état nominatif que la fiche d'école ne connaissait pas.
          if (apprenant.aUnEtatNominatif) ...[
            const SizedBox(height: 20),
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    child: Card(
                      child: Padding(
                        padding: const EdgeInsets.all(20),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const SectionHeader(title: 'Formation militaire'),
                            const SizedBox(height: 16),
                            _ListeDeDiplomes(
                              diplomes: diplomesPersonnel,
                              nature: NatureDiplome.militaire,
                              libelle: 'Diplôme militaire',
                            ),
                            _InfoRow(
                              label: 'Domaine de spécialité',
                              value: apprenant.domaine ?? '—',
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 20),
                  Expanded(
                    child: Card(
                      child: Padding(
                        padding: const EdgeInsets.all(20),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const SectionHeader(title: 'Solde et régie'),
                            const SizedBox(height: 16),
                            _InfoRow(
                              label: 'Matricule solde',
                              value: apprenant.matriculeSolde ?? '—',
                            ),
                            _InfoRow(
                              label: 'Régie DORH',
                              value: apprenant.regieDorh ?? '—',
                            ),
                            _InfoRow(
                              label: 'Régie solde',
                              value: apprenant.regieSolde ?? '—',
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 20),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const SectionHeader(title: 'Formation civile'),
                  const SizedBox(height: 16),
                  if (diplomesPersonnel != null) ...[
                    _ListeDeDiplomes(
                      diplomes: diplomesPersonnel,
                      nature: NatureDiplome.civil,
                      libelle: 'Diplôme civil',
                    ),
                    const SizedBox(height: 8),
                  ],
                  diplomesAsync.when(
                    // Sans pastille, la carte annonçait « Aucun diplôme
                    // renseigné » — au-dessus d'une ligne qui en nommait un.
                    // Le message ne paraît plus que si rien n'est renseigné
                    // nulle part ; autrement les lignes parlent seules.
                    data: (diplomes) => diplomes.isEmpty
                        ? (apprenant.aUneFormationCivile ||
                                  diplomesPersonnel != null
                              ? const SizedBox.shrink()
                              : const Text(
                                  'Aucun diplôme renseigné.',
                                  style: TextStyle(color: AppColors.inkMuted),
                                ))
                        : Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              for (final d in diplomes)
                                StatusChip(label: d, level: AlertLevel.info),
                            ],
                          ),
                    loading: () => const SizedBox(
                      height: 20,
                      width: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                    error: (_, _) => const Text(
                      '—',
                      style: TextStyle(color: AppColors.inkMuted),
                    ),
                  ),
                  const SizedBox(height: 12),
                  _InfoRow(
                    label: 'Qualification',
                    value: apprenant.qualification ?? '—',
                  ),
                  _InfoRow(
                    label: 'Permis de conduire',
                    value: apprenant.permisConduire ?? '—',
                  ),
                ],
              ),
            ),
          ),
          // La colonne OBS de l'état nominatif. Elle est vide neuf fois sur
          // dix : une carte qui ne dirait rien ne mérite pas sa place.
          // Sur une fiche de personnel, elle paraît toujours : l'école veut
          // voir chaque colonne de l'état, même vide.
          if (apprenant.aUnEtatNominatif ||
              (apprenant.observations ?? '').trim().isNotEmpty) ...[
            const SizedBox(height: 20),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const SectionHeader(title: 'Observations'),
                    const SizedBox(height: 16),
                    Text(
                      (apprenant.observations ?? '').trim().isEmpty
                          ? '—'
                          : apprenant.observations!.trim(),
                    ),
                  ],
                ),
              ),
            ),
          ],
          const SizedBox(height: 20),
          if (classe != null) ...[
            const SectionHeader(title: 'Statistiques personnelles'),
            const SizedBox(height: 4),
            const Text(
              'Situation de l\'apprenant dans sa promotion — les listes qui '
              'suivent en donnent le détail.',
              style: TextStyle(color: AppColors.inkMuted, fontSize: 13),
            ),
            const SizedBox(height: 12),
            StatistiquesApprenantSection(apprenant: apprenant, classe: classe),
          ],
          const SizedBox(height: 20),
          const SectionHeader(title: 'Permissions'),
          const SizedBox(height: 12),
          permissionsAsync.when(
            data: (permissions) => permissions.isEmpty
                ? const EmptyState(
                    message: 'Aucune permission enregistrée.',
                    icon: Icons.assignment_turned_in_outlined,
                  )
                : Column(
                    children: [
                      for (final p in permissions) ...[
                        _PermissionTile(permission: p),
                        const SizedBox(height: 8),
                      ],
                    ],
                  ),
            loading: () => const Center(
              child: Padding(
                padding: EdgeInsets.all(12),
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            ),
            error: (error, _) => EmptyState(
              message: 'Erreur de chargement : ${messageErreur(error)}',
              icon: Icons.error_outline,
            ),
          ),
          const SizedBox(height: 20),
          const SectionHeader(title: 'Absences'),
          const SizedBox(height: 12),
          absencesAsync.when(
            data: (absences) => absences.isEmpty
                ? const EmptyState(
                    message: 'Aucune absence enregistrée.',
                    icon: Icons.event_busy_outlined,
                  )
                : Column(
                    children: [
                      for (final a in absences) ...[
                        _AbsenceTile(absence: a),
                        const SizedBox(height: 8),
                      ],
                    ],
                  ),
            loading: () => const Center(
              child: Padding(
                padding: EdgeInsets.all(12),
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            ),
            error: (error, _) => EmptyState(
              message: 'Erreur de chargement : ${messageErreur(error)}',
              icon: Icons.error_outline,
            ),
          ),
          const SizedBox(height: 20),
          // Les punitions tiennent leur propre rubrique : une faute punie
          // n'est pas une absence constatée, et la confondre avec elle
          // efface ce qui distingue les deux.
          const SectionHeader(title: 'Locaux disciplinaires'),
          const SizedBox(height: 12),
          locauxAsync.when(
            data: (sejours) => sejours.isEmpty
                ? const EmptyState(
                    message: 'Aucune punition enregistrée.',
                    icon: Icons.gavel_outlined,
                  )
                : Column(
                    children: [
                      for (final s in sejours) ...[
                        _LocalDisciplinaireTile(sejour: s),
                        const SizedBox(height: 8),
                      ],
                    ],
                  ),
            loading: () => const Center(
              child: Padding(
                padding: EdgeInsets.all(12),
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            ),
            error: (error, _) => EmptyState(
              message: 'Erreur de chargement : ${messageErreur(error)}',
              icon: Icons.error_outline,
            ),
          ),
          const SizedBox(height: 20),
          const SectionHeader(title: 'Consultations médicales'),
          const SizedBox(height: 12),
          consultationsAsync.when(
            data: (consultations) => consultations.isEmpty
                ? const EmptyState(
                    message: 'Aucune consultation enregistrée.',
                    icon: Icons.medical_services_outlined,
                  )
                : Column(
                    children: [
                      for (final c in consultations) ...[
                        _ConsultationTile(consultation: c),
                        const SizedBox(height: 8),
                      ],
                    ],
                  ),
            loading: () => const Center(
              child: Padding(
                padding: EdgeInsets.all(12),
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            ),
            error: (error, _) => EmptyState(
              message: 'Erreur de chargement : ${messageErreur(error)}',
              icon: Icons.error_outline,
            ),
          ),
          // Trois rubriques du personnel, et de lui seul.
          //
          // Le dossier de pension et les décorations relèvent des ressources
          // humaines, comme leurs onglets : un élève ne part pas à la
          // retraite depuis l'école, et on ne décore pas une promotion en
          // cours d'instruction. Le journal des mouvements suit la même
          // règle — un élève change de phase, pas de service.
          if (apprenant.tientDeLaCarriere) ...[
            const SizedBox(height: 20),
            const SectionHeader(title: 'Dossier de pension'),
            const SizedBox(height: 12),
            _DossierPensionSection(apprenant: apprenant),
            const SizedBox(height: 20),
            const SectionHeader(title: 'Décorations'),
            const SizedBox(height: 12),
            _DecorationsSection(apprenant: apprenant, peutEcrire: showActions),
            const SizedBox(height: 20),
            const SectionHeader(title: 'Mouvements'),
            const SizedBox(height: 12),
            _MouvementsSection(apprenant: apprenant, peutEcrire: showActions),
          ],
          // Les appréciations hebdomadaires suivent une scolarité : elles
          // sont à l'élève et au stagiaire, et le personnel n'en a pas.
          // C'est l'exact envers des trois rubriques de carrière.
          if (!apprenant.tientDeLaCarriere) ...[
            const SizedBox(height: 20),
            const SectionHeader(title: 'Appréciations'),
            const SizedBox(height: 4),
            Text(
              "Ce que les notes ne disent pas : la tenue, la discipline, "
              "l'esprit de corps, semaine après semaine.",
              style: TextStyle(color: AppColors.inkMuted),
            ),
            const SizedBox(height: 12),
            AppreciationsSection(apprenant: apprenant, peutEcrire: showActions),
          ],
          if (classe != null) ...[
            const SizedBox(height: 20),
            const SectionHeader(title: 'Notes'),
            const SizedBox(height: 12),
            controlesAsync!.when(
              data: (controles) => notesAsync.when(
                data: (notes) => matieresAsync.when(
                  data: (matieres) => _NotesSummary(
                    classe: classe,
                    controles: controles,
                    notes: notes,
                    matieres: matieres,
                    sousModules: sousModulesAsync?.value ?? const [],
                    performances: performancesAsync.value ?? const {},
                  ),
                  loading: () => const Center(
                    child: Padding(
                      padding: EdgeInsets.all(12),
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  ),
                  error: (error, _) => EmptyState(
                    message: 'Erreur de chargement : ${messageErreur(error)}',
                    icon: Icons.error_outline,
                  ),
                ),
                loading: () => const Center(
                  child: Padding(
                    padding: EdgeInsets.all(12),
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                ),
                error: (error, _) => EmptyState(
                  message: 'Erreur de chargement : ${messageErreur(error)}',
                  icon: Icons.error_outline,
                ),
              ),
              loading: () => const Center(
                child: Padding(
                  padding: EdgeInsets.all(12),
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ),
              error: (error, _) => EmptyState(
                message: 'Erreur de chargement : ${messageErreur(error)}',
                icon: Icons.error_outline,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Champ dédié à l'affichage de la photo — cadre visible même sans photo,
/// pour que l'emplacement soit clair dans la fiche.
class _PhotoField extends StatelessWidget {
  const _PhotoField({required this.photoUrl});

  final String? photoUrl;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 148,
      height: 148,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        border: Border.all(color: AppColors.border),
        borderRadius: BorderRadius.circular(AppRadii.control),
        color: AppColors.blueMist,
      ),
      child: photoUrl != null
          ? Image.network(
              photoUrl!,
              fit: BoxFit.cover,
              alignment: Alignment.center,
              width: 148,
              height: 148,
            )
          : const Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.person_outline,
                    color: AppColors.inkMuted,
                    size: 28,
                  ),
                  SizedBox(height: 4),
                  Text(
                    'Photo',
                    style: TextStyle(color: AppColors.inkMuted, fontSize: 11),
                  ),
                ],
              ),
            ),
    );
  }
}

/// Les diplômes d'une nature, un par ligne avec sa date d'obtention.
class _ListeDeDiplomes extends StatelessWidget {
  const _ListeDeDiplomes({
    required this.diplomes,
    required this.nature,
    required this.libelle,
  });

  final AsyncValue<List<DiplomePersonnel>>? diplomes;
  final NatureDiplome nature;
  final String libelle;

  @override
  Widget build(BuildContext context) {
    final etat = diplomes;
    if (etat == null) return const SizedBox.shrink();
    return etat.when(
      loading: () => const SizedBox(
        height: 20,
        width: 20,
        child: CircularProgressIndicator(strokeWidth: 2),
      ),
      error: (_, _) => _InfoRow(label: libelle, value: '—'),
      data: (tous) {
        final liste = diplomesDeNature(tous, nature);
        if (liste.isEmpty) return _InfoRow(label: libelle, value: '—');
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (var i = 0; i < liste.length; i++)
              _InfoRow(
                label: i == 0
                    ? (liste.length > 1 ? '${libelle}s' : libelle)
                    : '',
                value: liste[i].obtenuLe == null
                    ? liste[i].intitule
                    : '${liste[i].intitule} — obtenu le '
                          '${_dateCourte(liste[i].obtenuLe)}',
              ),
          ],
        );
      },
    );
  }
}

/// Le matricule, ou « S/M » pour un officier, avec un œil qui le montre le
/// temps qu'on en a besoin. Rien n'est gardé : rouvrir la fiche le remasque.
class _Matricule extends StatefulWidget {
  const _Matricule({required this.apprenant, this.style, this.siAbsent = '—'});

  final Apprenant apprenant;
  final TextStyle? style;
  final String siAbsent;

  @override
  State<_Matricule> createState() => _MatriculeState();
}

class _MatriculeState extends State<_Matricule> {
  bool _visible = false;

  @override
  Widget build(BuildContext context) {
    final a = widget.apprenant;
    if (!a.matriculeSecret) {
      return Text(a.matricule ?? widget.siAbsent, style: widget.style);
    }
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          _visible ? a.matricule! : mentionMatriculeSecret,
          style: widget.style,
        ),
        const SizedBox(width: 4),
        InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () => setState(() => _visible = !_visible),
          child: Tooltip(
            message: _visible ? 'Masquer le matricule' : 'Voir le matricule',
            child: Padding(
              padding: const EdgeInsets.all(2),
              child: Icon(
                _visible
                    ? Icons.visibility_off_outlined
                    : Icons.visibility_outlined,
                size: 16,
                color: AppColors.inkMuted,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.label, required this.value, this.enfant});

  final String label;
  final String value;

  /// Remplace [value] quand la valeur ne se dit pas en texte seul.
  final Widget? enfant;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 215,
            child: Text(
              label,
              style: const TextStyle(color: AppColors.inkMuted),
            ),
          ),
          Expanded(
            child:
                enfant ??
                Text(
                  value,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
          ),
        ],
      ),
    );
  }
}

/// Le journal des mouvements de ce militaire : d'où il vient, où il est.
class _MouvementsSection extends ConsumerWidget {
  const _MouvementsSection({required this.apprenant, required this.peutEcrire});

  final Apprenant apprenant;
  final bool peutEcrire;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final mouvementsAsync = ref.watch(
      mouvementsByApprenantProvider(apprenant.id),
    );
    final fmt = DateFormat('dd/MM/yyyy');

    return mouvementsAsync.when(
      data: (mouvements) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (apprenant.statut == ApprenantStatut.reverse)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(
                'Reversé${(apprenant.unite ?? '').isEmpty ? '' : ' à ${apprenant.unite}'}'
                ' : ne compte plus dans l\'effectif de l\'école.',
                style: const TextStyle(
                  color: AppColors.warning,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          if (mouvements.isEmpty)
            const EmptyState(
              message: 'Aucun mouvement inscrit.',
              icon: Icons.swap_horiz_rounded,
            )
          else
            for (final m in mouvements) ...[
              Card(
                child: ListTile(
                  dense: true,
                  leading: const Icon(
                    Icons.swap_horiz_rounded,
                    color: AppColors.blueDeep,
                  ),
                  title: Text(
                    '${m.nature.libelle} — le ${fmt.format(m.dateEffet)}',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  subtitle: Text(
                    [
                      ?m.trajet,
                      if ((m.reference ?? '').trim().isNotEmpty)
                        m.reference!.trim(),
                      if ((m.observation ?? '').trim().isNotEmpty)
                        m.observation!.trim(),
                    ].join(' · '),
                    style: const TextStyle(fontSize: 12),
                  ),
                ),
              ),
              const SizedBox(height: 8),
            ],
          if (peutEcrire)
            Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton.icon(
                onPressed: () =>
                    showRegisterMouvementDialog(context, apprenant: apprenant),
                icon: const Icon(Icons.swap_horiz_rounded, size: 18),
                label: const Text('Enregistrer un mouvement'),
              ),
            ),
        ],
      ),
      loading: () => const Center(
        child: Padding(
          padding: EdgeInsets.all(12),
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
      ),
      error: (error, _) => EmptyState(
        message: 'Erreur de chargement : ${messageErreur(error)}',
        icon: Icons.error_outline,
      ),
    );
  }
}

class _PermissionTile extends StatelessWidget {
  const _PermissionTile({required this.permission});

  final Permission permission;

  @override
  Widget build(BuildContext context) {
    final fmt = DateFormat('dd/MM/yyyy');
    final statut = permission.statut;
    final level = switch (statut) {
      PermissionStatut.aVenir => AlertLevel.info,
      PermissionStatut.enCours => AlertLevel.success,
      PermissionStatut.terminee => AlertLevel.warning,
    };

    return Material(
      color: AppColors.blueMist,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadii.card),
        side: const BorderSide(color: AppColors.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${fmt.format(permission.dateDepart)} → ${fmt.format(permission.dateRetour)}'
                    '${permission.localite != null ? ' · ${permission.localite}' : ''}'
                    '${permission.motif != null ? ' · ${permission.motif}' : ''}',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  if (permission.personneContact != null) ...[
                    const SizedBox(height: 2),
                    Text(
                      'Personne à prévenir : ${permission.personneContact}',
                      style: const TextStyle(
                        color: AppColors.inkMuted,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 16),
            StatusChip(label: statut.label, level: level),
          ],
        ),
      ),
    );
  }
}

class _LocalDisciplinaireTile extends StatelessWidget {
  const _LocalDisciplinaireTile({required this.sejour});

  final LocalDisciplinaire sejour;

  @override
  Widget build(BuildContext context) {
    final fmt = DateFormat('dd/MM/yyyy');
    final fin = sejour.dateSortie ?? sejour.dateFinPrevue;

    return Material(
      color: AppColors.blueMist,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadii.card),
        side: const BorderSide(color: AppColors.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${fmt.format(sejour.dateDebut)} → ${fmt.format(fin)} · '
                    '${sejour.jours} jour${sejour.jours > 1 ? 's' : ''}',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    sejour.motif +
                        (sejour.autorite != null
                            ? ' · ${sejour.autorite}'
                            : ''),
                    style: const TextStyle(
                      color: AppColors.inkMuted,
                      fontSize: 13,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 16),
            StatusChip(
              label: sejour.enCours ? 'Aux arrêts' : 'Sorti',
              level: sejour.enCours ? AlertLevel.warning : AlertLevel.info,
            ),
          ],
        ),
      ),
    );
  }
}

class _AbsenceTile extends StatelessWidget {
  const _AbsenceTile({required this.absence});

  final Absence absence;

  @override
  Widget build(BuildContext context) {
    final fmt = DateFormat('dd/MM/yyyy');

    return Material(
      color: AppColors.blueMist,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadii.card),
        side: const BorderSide(color: AppColors.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          children: [
            Expanded(
              child: Text(
                (absence.enCours
                        ? 'Depuis le ${fmt.format(absence.dateDebut)}'
                        : '${fmt.format(absence.dateDebut)} → ${fmt.format(absence.dateFin!)}') +
                    (absence.motif != null ? ' · ${absence.motif}' : ''),
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
            const SizedBox(width: 16),
            if (absence.enCours)
              const StatusChip(label: 'En cours', level: AlertLevel.warning)
            else ...[
              const StatusChip(label: 'Terminée', level: AlertLevel.info),
              const SizedBox(width: 8),
              StatusChip(
                label: absence.justifiee ? 'Justifiée' : 'Non justifiée',
                level: absence.justifiee
                    ? AlertLevel.success
                    : AlertLevel.critical,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _ConsultationTile extends StatelessWidget {
  const _ConsultationTile({required this.consultation});

  final ConsultationMedicale consultation;

  @override
  Widget build(BuildContext context) {
    final fmt = DateFormat('dd/MM/yyyy');
    final level = switch (consultation.statut) {
      ConsultationStatut.enAttente => AlertLevel.warning,
      ConsultationStatut.enCours => AlertLevel.info,
      ConsultationStatut.terminee => AlertLevel.success,
    };

    return Material(
      color: AppColors.blueMist,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadii.card),
        side: const BorderSide(color: AppColors.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          children: [
            Expanded(
              child: Text(
                'Date souhaitée : ${fmt.format(consultation.dateSouhaitee)}',
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
            const SizedBox(width: 16),
            StatusChip(label: consultation.statut.label, level: level),
          ],
        ),
      ),
    );
  }
}

String _formatNote(num value) {
  return value == value.roundToDouble()
      ? value.toStringAsFixed(0)
      : value.toString();
}

/// Récapitulatif des notes de l'apprenant, en conservant la même hiérarchie
/// que la rubrique Modules/Contrôle continu/Examen : les modules d'abord
/// (une note par sous-module, et la moyenne pondérée qui en fait la note du
/// module), puis pour chaque contrôle continu et chaque examen, les notes
/// rangées par matière.
class _NotesSummary extends StatelessWidget {
  const _NotesSummary({
    required this.classe,
    required this.controles,
    required this.notes,
    required this.matieres,
    required this.sousModules,
    required this.performances,
  });

  final Classe classe;
  final List<Controle> controles;
  final List<Note> notes;
  final List<Matiere> matieres;
  final List<SousModule> sousModules;

  /// Ce que l'apprenant a réalisé à chaque séance sportive, mis en forme,
  /// par sous-module. Vide tant que le module Sport n'a rien pour lui.
  final Map<String, String> performances;

  @override
  Widget build(BuildContext context) {
    final matieresById = {for (final m in matieres) m.id: m};
    final notesByControle = <String, List<Note>>{};
    for (final note in notes) {
      notesByControle.putIfAbsent(note.controleId, () => []).add(note);
    }

    // Le Sport est un module : sa note se forme comme celle des autres, à
    // partir de ses séances. L'omettre ici le rendait invisible sur la
    // fiche alors qu'il compte dans la moyenne.
    final modules = classe.type == ClasseType.phase
        ? controles
              .where(
                (c) =>
                    (c.type == ControleType.module ||
                        c.type == ControleType.sport) &&
                    notesByControle.containsKey(c.id),
              )
              .toList()
        : const <Controle>[];
    final continus = controles
        .where(
          (c) =>
              c.type == ControleType.continu &&
              notesByControle.containsKey(c.id),
        )
        .toList();
    final examens = controles
        .where(
          (c) =>
              c.type == ControleType.examen &&
              notesByControle.containsKey(c.id),
        )
        .toList();

    if (modules.isEmpty && continus.isEmpty && examens.isEmpty) {
      return const EmptyState(
        message: 'Aucune note enregistrée.',
        icon: Icons.grading_outlined,
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (modules.isNotEmpty) ...[
          const SectionHeader(title: 'Modules'),
          const SizedBox(height: 8),
          for (final controle in modules) ...[
            _ModuleNotesGroup(
              module: controle,
              notes: notesByControle[controle.id]!,
              sousModules: sousModules
                  .where((s) => s.moduleId == controle.id)
                  .toList(),
              performances: performances,
            ),
            const SizedBox(height: 12),
          ],
          const SizedBox(height: 4),
        ],
        if (continus.isNotEmpty) ...[
          const SectionHeader(title: 'Contrôle continu'),
          const SizedBox(height: 8),
          for (final controle in continus) ...[
            _ControleNotesGroup(
              controle: controle,
              notes: notesByControle[controle.id]!,
              matieresById: matieresById,
            ),
            const SizedBox(height: 12),
          ],
          const SizedBox(height: 4),
        ],
        if (examens.isNotEmpty) ...[
          const SectionHeader(title: 'Examen'),
          const SizedBox(height: 8),
          for (final controle in examens) ...[
            _ControleNotesGroup(
              controle: controle,
              notes: notesByControle[controle.id]!,
              matieresById: matieresById,
            ),
            const SizedBox(height: 12),
          ],
        ],
      ],
    );
  }
}

/// Notes d'un module, rangées par sous-module, précédées de la note du
/// module — qui n'est pas saisie mais calculée : c'est la moyenne pondérée
/// des sous-modules notés (voir `moyennes.dart`). Un sous-module non noté
/// n'entre pas dans le calcul : l'apprenant n'y est pas classé, il n'y a
/// pas zéro.
class _ModuleNotesGroup extends StatelessWidget {
  const _ModuleNotesGroup({
    required this.module,
    required this.notes,
    required this.sousModules,
    this.performances = const {},
  });

  final Controle module;
  final List<Note> notes;
  final List<SousModule> sousModules;

  /// Renseigné pour le module Sport : la performance réalisée à chaque
  /// séance, à lire sous son nom.
  final Map<String, String> performances;

  @override
  Widget build(BuildContext context) {
    final sousModulesById = {for (final s in sousModules) s.id: s};
    final sortedNotes = [...notes]
      ..sort((a, b) {
        final nomA = sousModulesById[a.sousModuleId]?.nom ?? '';
        final nomB = sousModulesById[b.sousModuleId]?.nom ?? '';
        return nomA.toLowerCase().compareTo(nomB.toLowerCase());
      });
    final moyenne = moyenneSousModules(notes, module.id, sousModules);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                '${module.libelle} · Coefficient ${module.coefficient}',
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 13,
                  color: AppColors.ink,
                ),
              ),
            ),
            StatusChip(
              label: moyenne == null
                  ? 'Non classé'
                  : 'Moyenne ${_formatNote(moyenne)} / 20',
              level: moyenne == null ? AlertLevel.warning : AlertLevel.info,
            ),
          ],
        ),
        const SizedBox(height: 8),
        Column(
          children: [
            for (final note in sortedNotes) ...[
              _NoteTile(
                label:
                    sousModulesById[note.sousModuleId]?.nom ??
                    'Sous-module inconnu',
                note: note,
                detail: performances[note.sousModuleId],
              ),
              const SizedBox(height: 8),
            ],
          ],
        ),
      ],
    );
  }
}

/// Notes d'un contrôle continu/examen précis, rangées par matière — un même
/// contrôle peut couvrir plusieurs matières.
class _ControleNotesGroup extends StatelessWidget {
  const _ControleNotesGroup({
    required this.controle,
    required this.notes,
    required this.matieresById,
  });

  final Controle controle;
  final List<Note> notes;
  final Map<String, Matiere> matieresById;

  @override
  Widget build(BuildContext context) {
    final sortedNotes = [...notes]
      ..sort((a, b) {
        final nomA = matieresById[a.matiereId]?.nom ?? '';
        final nomB = matieresById[b.matiereId]?.nom ?? '';
        return nomA.toLowerCase().compareTo(nomB.toLowerCase());
      });

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '${controle.libelle} · Coefficient ${controle.coefficient}',
          style: const TextStyle(
            fontWeight: FontWeight.w700,
            fontSize: 13,
            color: AppColors.ink,
          ),
        ),
        const SizedBox(height: 8),
        Column(
          children: [
            for (final note in sortedNotes) ...[
              _NoteTile(
                label: matieresById[note.matiereId]?.nom ?? 'Matière inconnue',
                note: note,
              ),
              const SizedBox(height: 8),
            ],
          ],
        ),
      ],
    );
  }
}

class _NoteTile extends StatelessWidget {
  const _NoteTile({required this.label, required this.note, this.detail});

  final String label;
  final Note note;

  /// Une ligne sous le nom : pour une séance sportive, la performance
  /// réalisée. La note en est tirée par le barème, elle ne la remplace pas.
  final String? detail;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.blueMist,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadii.card),
        side: const BorderSide(color: AppColors.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  if (detail != null) ...[
                    const SizedBox(height: 2),
                    Text(
                      detail!,
                      style: const TextStyle(
                        color: AppColors.inkMuted,
                        fontSize: 13,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 16),
            StatusChip(
              label: '${_formatNote(note.note)} / 20',
              level: AlertLevel.info,
            ),
          ],
        ),
      ),
    );
  }
}

/// Où en est le dossier de pension de ce militaire, et par quoi l'ouvrir.
///
/// La fiche ne refait pas la liste des pièces — c'est l'écran de
/// vérification qui la tient. Elle dit l'essentiel : ce qui manque, et
/// quand l'intéressé part.
class _DossierPensionSection extends ConsumerWidget {
  const _DossierPensionSection({required this.apprenant});

  final Apprenant apprenant;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final piecesAsync = ref.watch(piecesPensionProvider);
    final lignesAsync = ref.watch(
      lignesPensionByApprenantProvider(apprenant.id),
    );
    final profil = ref.watch(currentProfileProvider).value;
    final peutEcrire =
        profil?.role == AppRole.admin || profil?.role == AppRole.chefDivision;

    final pieces = piecesPour(
      piecesAsync.value ?? const <PiecePension>[],
      situationMatrimoniale: apprenant.situationMatrimoniale,
      nombreEnfants: apprenant.nombreEnfants,
    );
    final lignes = lignesAsync.value ?? const <LignePension>[];
    if (piecesAsync.isLoading || lignesAsync.isLoading) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(12),
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
      );
    }
    final bilan = bilanDuDossier(pieces: pieces, lignes: lignes);

    return Card(
      child: ListTile(
        onTap: () => showVerifierDossierPensionDialog(
          context,
          apprenant: apprenant,
          peutEcrire: peutEcrire,
        ),
        leading: const Icon(
          Icons.folder_shared_outlined,
          color: AppColors.blueDeep,
        ),
        title: Text(bilan.libelle),
        subtitle: Text(
          [
            if (bilan.etat != EtatDossier.sansCatalogue)
              '${bilan.verifiees} pièce(s) vérifiée(s) sur '
                  '${bilan.piecesActives}',
            apprenant.dateRetraite == null
                ? 'Retraite non renseignée'
                : 'Retraite le '
                      '${DateFormat('dd/MM/yyyy').format(apprenant.dateRetraite!)}',
          ].join(' · '),
          style: const TextStyle(fontSize: 12),
        ),
        trailing: const Icon(Icons.chevron_right, color: AppColors.inkMuted),
      ),
    );
  }
}

/// Ce que porte ce militaire.
class _DecorationsSection extends ConsumerWidget {
  const _DecorationsSection({
    required this.apprenant,
    required this.peutEcrire,
  });

  final Apprenant apprenant;
  final bool peutEcrire;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final recuesAsync = ref.watch(
      decorationsRecuesByApprenantProvider(apprenant.id),
    );
    final catalogue = {
      for (final d
          in ref.watch(catalogueDecorationsProvider).value ??
              const <TypeDecoration>[])
        d.id: d,
    };

    return recuesAsync.when(
      data: (recues) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (recues.isEmpty)
            const EmptyState(
              message: 'Aucune décoration inscrite.',
              icon: Icons.military_tech_outlined,
            )
          else
            for (final r in recues) ...[
              Card(
                child: ListTile(
                  dense: true,
                  leading: const Icon(
                    Icons.military_tech_outlined,
                    color: AppColors.blueDeep,
                  ),
                  title: Text(
                    catalogue[r.decorationId]?.libelle ??
                        'Décoration retirée du catalogue',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  subtitle: Text(
                    [
                      r.dateAttribution == null
                          ? 'Date non renseignée'
                          : 'Le '
                                '${DateFormat('dd/MM/yyyy').format(r.dateAttribution!)}',
                      if (r.echelon != null && r.echelon!.trim().isNotEmpty)
                        r.echelon!.trim(),
                      if (r.reference != null && r.reference!.trim().isNotEmpty)
                        r.reference!.trim(),
                    ].join(' · '),
                    style: const TextStyle(fontSize: 12),
                  ),
                ),
              ),
              const SizedBox(height: 8),
            ],
          if (peutEcrire)
            Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton.icon(
                onPressed: () =>
                    showRegisterDecorationDialog(context, apprenant: apprenant),
                icon: const Icon(Icons.military_tech_outlined, size: 18),
                label: const Text('Inscrire une décoration'),
              ),
            ),
        ],
      ),
      loading: () => const Center(
        child: Padding(
          padding: EdgeInsets.all(12),
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
      ),
      error: (error, _) => EmptyState(
        message: 'Erreur de chargement : ${messageErreur(error)}',
        icon: Icons.error_outline,
      ),
    );
  }
}
