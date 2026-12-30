import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:sig_ensoa/core/format.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import 'package:sig_ensoa/core/erreurs.dart';
import 'package:sig_ensoa/core/lecteur/lecteur_document.dart';
import 'package:sig_ensoa/core/theme.dart' hide AlertLevel, AlertLevelColor;
import '../../models/classe.dart';
import '../../models/cours.dart';
import '../../models/division.dart';
import 'package:sig_ensoa/modules/scolarite/compat.dart';
import '../../shared/widgets/common.dart';
import '../matieres/providers/matieres_providers.dart';
import 'data/cours_repository.dart';
import 'providers/cours_providers.dart';
import 'qcm_editor_dialog.dart';
import 'register_cours_dialog.dart';
import 'resultats_devoir_dialog.dart';

final _dateFmt = DateFormat('dd/MM/yyyy');

/// Les cours, les exercices ou les devoirs — un onglet chacun.
///
/// RÈGLE DU 30/12/2026. Un cours se dépose pour l'un des six publics
/// ([PublicCours]) : ESOA/S pour tous les élèves de la Formation Initiale et
/// des Spécialistes, les cinq autres pour les stagiaires de la Formation
/// Continue selon leur stage. Un exercice ou un devoir se dépose pour une
/// promotion de la Formation Initiale ou des Spécialistes : la phase ne
/// compte plus.
///
/// Chacun ne voit que les onglets des divisions qui lui sont ouvertes ; les
/// policies garantissent le reste, l'interface ne fait que les refléter.
class CoursScreen extends ConsumerStatefulWidget {
  const CoursScreen({super.key, this.seulement = TypeRessource.cours});

  final TypeRessource seulement;

  @override
  ConsumerState<CoursScreen> createState() => _CoursScreenState();
}

class _CoursScreenState extends ConsumerState<CoursScreen> {
  PublicCours? _public;
  String? _divisionFilter;
  String? _promotionFilter;

  @override
  Widget build(BuildContext context) {
    // La Division de Commandement et Logistique n'instruit personne.
    final divisions = (ref.watch(divisionsProvider).value ?? const <Division>[])
        .where((d) => !d.tientDuPersonnel)
        .toList();
    final profil = ref.watch(currentProfileProvider).value;
    final encadrement =
        profil?.role == AppRole.admin ||
        profil?.role == AppRole.chefDivision ||
        profil?.role == AppRole.commandantPromotion ||
        profil?.role == AppRole.commandantBrigade;

    final type = widget.seulement;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionHeader(title: type.label),
        const SizedBox(height: 16),
        Expanded(
          child: type == TypeRessource.cours
              ? _parPublic(divisions, profil, encadrement)
              : _parPromotion(divisions, profil, encadrement),
        ),
      ],
    );
  }

  /// La division qui dépose pour [public] : celle de l'auteur quand elle le
  /// dessert, sinon la première qui le dessert.
  String? _divisionDeposante(
    PublicCours public,
    List<Division> divisions,
    Profile? profil,
  ) {
    final candidates = divisions
        .where((d) => public.codesDivisions.contains(d.code))
        .toList();
    return candidates
            .where((d) => d.id == profil?.divisionId)
            .firstOrNull
            ?.id ??
        candidates.firstOrNull?.id;
  }

  Widget _parPublic(
    List<Division> divisions,
    Profile? profil,
    bool encadrement,
  ) {
    final codes = {for (final d in divisions) d.code};
    final publics = PublicCours.values
        .where((p) => p.codesDivisions.any(codes.contains))
        .toList();
    if (publics.isEmpty) {
      return const EmptyState(
        message: 'Aucun cours ne relève de votre division.',
        icon: Icons.menu_book_outlined,
      );
    }
    final public = publics.contains(_public) ? _public! : publics.first;
    final divisionId = _divisionDeposante(public, divisions, profil);

    // Les stages que touche l'onglet, pour que chacun sache d'un coup d'œil
    // à qui il s'adresse : c'est le nom du stage qui décide.
    final stages = public == PublicCours.esoaS
        ? const <Classe>[]
        : (ref.watch(classesListProvider).value ?? const <Classe>[])
              .where(
                (c) =>
                    c.type == ClasseType.stage &&
                    divisions.any(
                      (d) =>
                          d.id == c.divisionId &&
                          d.code == codeDivisionFormationContinue,
                    ) &&
                    publicDuStage(c.nom) == public,
              )
              .toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final p in publics)
              FilterChipPill(
                label: p.label,
                selected: p == public,
                onTap: () => setState(() => _public = p),
              ),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          public.description,
          style: const TextStyle(color: AppColors.inkMuted, fontSize: 12),
        ),
        if (public != PublicCours.esoaS) ...[
          const SizedBox(height: 2),
          Text(
            stages.isEmpty
                ? 'Aucun stage en cours ne relève de cet onglet.'
                : 'Stages concernés : ${stages.map((c) => c.nom).join(', ')}.',
            style: const TextStyle(color: AppColors.inkMuted, fontSize: 12),
          ),
        ],
        const SizedBox(height: 16),
        Expanded(
          child: divisionId == null
              ? const SizedBox.shrink()
              : _ContenuCible(
                  type: TypeRessource.cours,
                  cible: CibleRessource.public(public, divisionId: divisionId),
                  encadrement: encadrement,
                  profilId: profil?.id,
                ),
        ),
      ],
    );
  }

  Widget _parPromotion(
    List<Division> divisions,
    Profile? profil,
    bool encadrement,
  ) {
    final divisionsOuvertes = divisions
        .where((d) => codesDivisionsExercicesEtDevoirs.contains(d.code))
        .toList();
    if (divisionsOuvertes.isEmpty) {
      return EmptyState(
        message:
            'Les ${widget.seulement.label.toLowerCase()} concernent les '
            'promotions de la Formation Initiale et de la Formation des '
            'Spécialistes.',
        icon: Icons.menu_book_outlined,
      );
    }
    final divisionId = divisionsOuvertes.any((d) => d.id == _divisionFilter)
        ? _divisionFilter!
        : divisionsOuvertes.first.id;
    final promotions = ref.watch(promotionsParDivisionProvider(divisionId));
    // L'écran s'ouvre sur la promotion la plus récente.
    final promotion =
        promotions.where((p) => p.id == _promotionFilter).firstOrNull ??
        promotions.firstOrNull;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (divisionsOuvertes.length > 1) ...[
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final division in divisionsOuvertes)
                FilterChipPill(
                  label: division.nom,
                  selected: division.id == divisionId,
                  onTap: () => setState(() {
                    _divisionFilter = division.id;
                    _promotionFilter = null;
                  }),
                ),
            ],
          ),
          const SizedBox(height: 12),
        ],
        if (promotions.length > 1) ...[
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final p in promotions)
                FilterChipPill(
                  label: p.nom,
                  selected: p.id == promotion?.id,
                  onTap: () => setState(() => _promotionFilter = p.id),
                ),
            ],
          ),
          const SizedBox(height: 12),
        ],
        Text(
          'Toute la promotion les reçoit, quelle que soit sa phase.',
          style: const TextStyle(color: AppColors.inkMuted, fontSize: 12),
        ),
        const SizedBox(height: 16),
        Expanded(
          child: promotion == null
              ? const EmptyState(
                  message: 'Aucune promotion dans cette division.',
                  icon: Icons.menu_book_outlined,
                )
              : _ContenuCible(
                  type: widget.seulement,
                  cible: CibleRessource.promotion(
                    promotionId: promotion.id,
                    nomPromotion: promotion.nom,
                    divisionId: promotion.divisionId,
                  ),
                  encadrement: encadrement,
                  profilId: profil?.id,
                ),
        ),
      ],
    );
  }
}

class _ContenuCible extends ConsumerWidget {
  const _ContenuCible({
    required this.type,
    required this.cible,
    required this.encadrement,
    required this.profilId,
  });

  final TypeRessource type;
  final CibleRessource cible;
  final bool encadrement;
  final String? profilId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ressourcesAsync = ref.watch(ressourcesDeLaCibleProvider(cible.cle));
    final matieres = ref.watch(matieresCatalogueProvider).value ?? const [];
    final matiereNomById = {for (final m in matieres) m.id: m.nom};
    // Un exercice applique un cours ESOA/S : c'est là qu'on cherche son
    // parent.
    final coursParId = type == TypeRessource.cours
        ? const <String, Cours>{}
        : {
            for (final c in ref.watch(coursEsoaSProvider).value ?? const [])
              c.id: c,
          };

    return ressourcesAsync.when(
      data: (toutes) {
        final ressources = toutes.where((r) => r.type == type).toList();
        return ListView(
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    type.description,
                    style: const TextStyle(
                      color: AppColors.inkMuted,
                      fontSize: 12,
                    ),
                  ),
                ),
                if (encadrement)
                  OutlinedButton.icon(
                    onPressed: () => showRegisterCoursDialog(
                      context,
                      cible: cible,
                      typeInitial: type,
                      typeFixe: true,
                    ),
                    icon: const Icon(Icons.add, size: 18),
                    label: const Text('Ajouter'),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            for (final ressource in ressources)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: _RessourceTile(
                  ressource: ressource,
                  cible: cible,
                  matiereNom: ressource.matiereId == null
                      ? null
                      : matiereNomById[ressource.matiereId],
                  coursParent: ressource.coursId == null
                      ? null
                      : coursParId[ressource.coursId],
                  encadrement: encadrement,
                  profilId: profilId,
                  typeFixe: true,
                ),
              ),
            if (ressources.isEmpty)
              Text(
                'Aucun élément enregistré.',
                style: TextStyle(color: AppColors.inkMuted, fontSize: 13),
              ),
          ],
        );
      },
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (error, _) => EmptyState(
        message: 'Erreur de chargement : ${messageErreur(error)}',
        icon: Icons.error_outline,
      ),
    );
  }
}

class _RessourceTile extends ConsumerStatefulWidget {
  const _RessourceTile({
    required this.ressource,
    required this.cible,
    required this.matiereNom,
    required this.coursParent,
    this.typeFixe = false,
    required this.encadrement,
    required this.profilId,
  });

  final Cours ressource;
  final CibleRessource cible;
  final String? matiereNom;
  final Cours? coursParent;

  /// Voir `showRegisterCoursDialog`.
  final bool typeFixe;
  final bool encadrement;
  final String? profilId;

  @override
  ConsumerState<_RessourceTile> createState() => _RessourceTileState();
}

class _RessourceTileState extends ConsumerState<_RessourceTile> {
  bool _telechargement = false;
  bool _ouverture = false;

  /// L'encadrement a la main sur toute sa division ; chacun, sur ce qu'il a
  /// lui-même déposé. Même règle que les policies, reflétée ici pour ne pas
  /// proposer un bouton qui échouerait.
  bool get _peutModifier =>
      widget.encadrement || widget.ressource.createdBy == widget.profilId;

  /// Ouvre le document dans le lecteur de l'application.
  ///
  /// Le même écran que l'élève : un cours mal rendu l'est pour les deux, et
  /// se corrige une fois. L'instructeur vérifie ainsi ce que ses élèves
  /// verront, ce qu'un fichier enregistré sur son poste et ouvert dans Word
  /// ne lui dirait pas.
  ///
  /// Enregistrer reste offert à côté : on ouvre pour lire, on enregistre
  /// pour retravailler le document ou le porter ailleurs.
  Future<void> _ouvrir() async {
    final ressource = widget.ressource;
    final path = ressource.fichierPath;
    if (path == null || _ouverture) return;
    setState(() => _ouverture = true);
    final messenger = ScaffoldMessenger.of(context);
    final navigateur = Navigator.of(context);
    try {
      final octets = await ref
          .read(coursRepositoryProvider)
          .telechargerDocument(path);
      if (!mounted) return;
      await navigateur.push(
        MaterialPageRoute<void>(
          builder: (context) => LecteurDocument(
            nom: ressource.fichierNom ?? 'document',
            octets: octets,
            sousTitre: ressource.titre,
          ),
        ),
      );
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(
          content: Text('Erreur : ${messageErreur(e)}'),
          backgroundColor: AppColors.danger,
        ),
      );
    } finally {
      if (mounted) setState(() => _ouverture = false);
    }
  }

  /// Le bucket étant privé, le document est téléchargé puis proposé à
  /// l'enregistrement sur le poste — pas d'ouverture par URL.
  Future<void> _telecharger() async {
    final ressource = widget.ressource;
    final path = ressource.fichierPath;
    if (path == null || _telechargement) return;
    setState(() => _telechargement = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final bytes = await ref
          .read(coursRepositoryProvider)
          .telechargerDocument(path);
      if (!mounted) return;
      final destination = await FilePicker.platform.saveFile(
        dialogTitle: 'Enregistrer le document',
        fileName: ressource.fichierNom ?? 'document',
        bytes: bytes,
      );
      if (destination == null) return;
      messenger.showSnackBar(
        SnackBar(
          content: Text('Document enregistré : $destination'),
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
    } finally {
      if (mounted) setState(() => _telechargement = false);
    }
  }

  Future<void> _supprimer() async {
    final messenger = ScaffoldMessenger.of(context);
    final confirme = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true,
        title: Text('Supprimer ce ${widget.ressource.type.singulier}'),
        content: Text(
          'Voulez-vous vraiment supprimer « ${widget.ressource.titre} » ? '
          'Cette action est irréversible.',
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
    if (confirme != true) return;
    try {
      await ref.read(coursRepositoryProvider).deleteCours(widget.ressource.id);
      ref.invalidate(ressourcesDeLaCibleProvider(widget.cible.cle));
      messenger.showSnackBar(
        const SnackBar(
          content: Text('Élément supprimé.'),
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
  Widget build(BuildContext context) {
    final ressource = widget.ressource;
    final details = [
      if (widget.matiereNom != null) widget.matiereNom!,
      if (ressource.dateSeance != null)
        '${ressource.type == TypeRessource.cours ? 'Séance du' : 'Remis le'} '
            '${jourEtHeure(ressource.dateSeance!, _dateFmt.format(ressource.dateSeance!))}',
      if (widget.coursParent != null)
        'Suite de « ${widget.coursParent!.titre} »',
    ].join(' · ');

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
                    ressource.titre,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  if (details.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      details,
                      style: const TextStyle(
                        color: AppColors.inkMuted,
                        fontSize: 13,
                      ),
                    ),
                  ],
                  if (ressource.description != null) ...[
                    const SizedBox(height: 2),
                    Text(
                      ressource.description!,
                      style: const TextStyle(
                        color: AppColors.inkMuted,
                        fontSize: 12,
                        fontStyle: FontStyle.italic,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 16),
            if (ressource.dateRemise != null) ...[
              StatusChip(
                label:
                    'À rendre le '
                    '${jourEtHeure(ressource.dateRemise!, _dateFmt.format(ressource.dateRemise!))}',
                level: ressource.echeanceDepassee
                    ? AlertLevel.critical
                    : AlertLevel.warning,
              ),
              const SizedBox(width: 8),
            ],
            if (ressource.aUnDocument) ...[
              OutlinedButton.icon(
                onPressed: _ouverture ? null : _ouvrir,
                icon: const Icon(Icons.menu_book_outlined, size: 18),
                label: Text(_ouverture ? 'Ouverture...' : 'Ouvrir'),
              ),
              const SizedBox(width: 8),
              OutlinedButton.icon(
                onPressed: _telechargement ? null : _telecharger,
                icon: const Icon(Icons.download_outlined, size: 18),
                label: Text(
                  _telechargement ? 'Téléchargement...' : 'Enregistrer',
                ),
              ),
            ] else
              const Text(
                'Sans document',
                style: TextStyle(color: AppColors.inkMuted, fontSize: 12),
              ),
            if (ressource.type == TypeRessource.devoir) ...[
              const SizedBox(width: 8),
              OutlinedButton.icon(
                onPressed: () => showQcmEditorDialog(
                  context,
                  devoir: ressource,
                  modifiable: _peutModifier,
                ),
                icon: const Icon(Icons.quiz_outlined, size: 18),
                label: const Text('QCM'),
              ),
              if (widget.encadrement) ...[
                const SizedBox(width: 8),
                OutlinedButton.icon(
                  onPressed: () => showResultatsDevoirDialog(
                    context,
                    devoir: ressource,
                    cible: widget.cible,
                  ),
                  icon: const Icon(Icons.leaderboard_outlined, size: 18),
                  label: const Text('Résultats'),
                ),
              ],
            ],
            if (_peutModifier) ...[
              IconButton(
                icon: const Icon(Icons.edit_outlined, size: 20),
                tooltip: 'Modifier',
                onPressed: () => showRegisterCoursDialog(
                  context,
                  cible: widget.cible,
                  cours: ressource,
                  typeFixe: widget.typeFixe,
                ),
              ),
              IconButton(
                icon: const Icon(
                  Icons.delete_outline,
                  size: 20,
                  color: AppColors.danger,
                ),
                tooltip: 'Supprimer',
                onPressed: _supprimer,
              ),
            ],
          ],
        ),
      ),
    );
  }
}
