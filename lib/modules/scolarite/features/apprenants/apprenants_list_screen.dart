import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:sig_ensoa/core/erreurs.dart';
import 'package:sig_ensoa/core/theme.dart' hide AlertLevel, AlertLevelColor;
import '../../models/apprenant.dart';
import '../../models/classe.dart';
import '../../models/division.dart';
import '../../models/promotion.dart';
import '../../models/section.dart';
import 'package:sig_ensoa/modules/scolarite/compat.dart';
import '../../shared/widgets/common.dart';
import '../../shared/widgets/filtres_scolarite.dart';
import '../../shared/widgets/pdf_preview_dialog.dart';
import '../matieres/providers/matieres_providers.dart';
import 'bureaux.dart';
import 'appreciations_tab_view.dart';
import 'entity_tabs.dart';
import 'import_apprenants_dialog.dart';
import 'liste_apprenants_pdf.dart';
import 'pdf_fonts.dart';
import 'providers/apprenants_providers.dart';
import 'register_apprenant_dialog.dart';
import 'sections_dialog.dart';

/// L'effectif, et autour de lui les onglets du bureau où l'on se trouve.
///
/// Un seul écran pour les deux bureaux : le choix de la portée — division,
/// promotion, phase ou stage — est le même travail, et la liste nominative
/// leur sert à tous les deux. Seuls les onglets diffèrent, et c'est
/// `bureaux.dart` qui en décide.
class ApprenantsListScreen extends ConsumerStatefulWidget {
  const ApprenantsListScreen({
    super.key,
    this.bureau = Bureau.instruction,
    this.notesSeulement = false,
    this.appreciationsSeulement = false,
  });

  final Bureau bureau;

  /// L'onglet « Notes » de la rubrique Instruction : les mêmes filtres, mais
  /// seulement le contrôle continu, les examens et les résultats — pas la
  /// liste nominative. Voir `ongletsDuBureau`.
  final bool notesSeulement;

  /// L'onglet « Appréciations » de la rubrique Instruction (29/12/2026) :
  /// les mêmes filtres, et les seules appréciations de la phase retenue.
  final bool appreciationsSeulement;

  @override
  ConsumerState<ApprenantsListScreen> createState() =>
      _ApprenantsListScreenState();
}

class _ApprenantsListScreenState extends ConsumerState<ApprenantsListScreen> {
  /// Notes et appréciations portent sur une phase précise : ni « Toutes »
  /// les divisions, ni « Toutes les promotions » n'y ont de sens.
  bool get _portePrecise =>
      widget.notesSeulement || widget.appreciationsSeulement;

  String? _divisionFilter;
  String? _classeFilter;
  String? _promotionFilter;
  String? _stageFilter;

  /// La section regardée au sein de la promotion retenue. Nulle : toute la
  /// promotion, sections confondues.
  String? _sectionFilter;
  final _nomSearchCtrl = TextEditingController();
  final _matriculeSearchCtrl = TextEditingController();
  final Set<String> _selectedIds = {};
  bool _selectionMode = false;

  @override
  void dispose() {
    _nomSearchCtrl.dispose();
    _matriculeSearchCtrl.dispose();
    super.dispose();
  }

  Future<void> _deleteOne(Apprenant apprenant) async {
    final messenger = ScaffoldMessenger.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true,
        title: Text(
          apprenant.suppressionDemandee
              ? 'Confirmer la suppression'
              : 'Supprimer cet apprenant',
        ),
        content: Text(
          apprenant.suppressionDemandee
              ? 'Une suppression a été demandée pour la fiche de ${apprenant.nomComplet}. Confirmer la suppression définitive ?'
              : 'Voulez-vous vraiment supprimer la fiche de ${apprenant.nomComplet} ? Cette action est irréversible.',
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
      setState(() => _selectedIds.remove(apprenant.id));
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

  /// Un non-administrateur ne peut pas supprimer directement (RLS) : il
  /// déclenche une demande, qui notifie tous les administrateurs.
  Future<void> _requestDeletion(Apprenant apprenant) async {
    final messenger = ScaffoldMessenger.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true,
        title: const Text('Demander la suppression'),
        content: const Text(
          'La suppression de cette fiche sera soumise à un administrateur pour validation. Continuer ?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Annuler'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Demander'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    try {
      await ref
          .read(apprenantsRepositoryProvider)
          .requestApprenantDeletion(apprenant.id);
      ref.invalidate(apprenantsListProvider);
      messenger.showSnackBar(
        const SnackBar(
          content: Text('Demande de suppression envoyée à l\'administrateur.'),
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

  /// L'administrateur rejette une demande de suppression : la fiche est
  /// conservée, la demande annulée.
  Future<void> _rejectDeletion(Apprenant apprenant) async {
    final messenger = ScaffoldMessenger.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true,
        title: const Text('Rejeter la demande'),
        content: const Text(
          'La fiche sera conservée et la demande de suppression annulée. Continuer ?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Annuler'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Rejeter'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    try {
      await ref
          .read(apprenantsRepositoryProvider)
          .rejectApprenantDeletion(apprenant.id);
      ref.invalidate(apprenantsListProvider);
      messenger.showSnackBar(
        const SnackBar(
          content: Text('Demande de suppression rejetée.'),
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

  Future<void> _deleteSelected(List<Apprenant> apprenants) async {
    final messenger = ScaffoldMessenger.of(context);
    final toDelete = apprenants
        .where((a) => _selectedIds.contains(a.id))
        .toList();
    if (toDelete.isEmpty) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true,
        title: const Text('Supprimer les apprenants sélectionnés'),
        content: Text(
          'Voulez-vous vraiment supprimer ${toDelete.length} fiche(s) apprenant ? Cette action est irréversible.',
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
    if (!mounted) return;

    final progress = ValueNotifier<int>(0);
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (context) => PopScope(
        canPop: false,
        child: AlertDialog(
          scrollable: true,
          title: const Text('Suppression en cours'),
          content: ValueListenableBuilder<int>(
            valueListenable: progress,
            builder: (context, value, _) => Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                LinearProgressIndicator(value: value / toDelete.length),
                const SizedBox(height: 12),
                Text('$value / ${toDelete.length} fiche(s) supprimée(s)'),
              ],
            ),
          ),
        ),
      ),
    );

    var failures = 0;
    for (final apprenant in toDelete) {
      try {
        await ref
            .read(apprenantsRepositoryProvider)
            .deleteApprenant(apprenant.id);
      } catch (_) {
        failures++;
      }
      progress.value++;
    }
    progress.dispose();
    if (!mounted) return;
    Navigator.of(context, rootNavigator: true).pop();

    ref.invalidate(apprenantsListProvider);
    setState(() {
      _selectedIds.clear();
      _selectionMode = false;
    });
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          failures == 0
              ? '${toDelete.length} apprenant(s) supprimé(s).'
              : '${toDelete.length - failures} apprenant(s) supprimé(s), $failures échec(s).',
        ),
        backgroundColor: failures == 0 ? AppColors.success : AppColors.danger,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final apprenantsAsync = ref.watch(apprenantsListProvider);
    final divisionsAsync = ref.watch(divisionsProvider);
    final classesAsync = ref.watch(classesListProvider);
    final isAdmin =
        ref.watch(currentProfileProvider).value?.role == AppRole.admin;

    // La Division de Commandement et Logistique n'instruit personne : elle
    // ne tient que du personnel, et n'a donc sa place qu'aux ressources
    // humaines. L'instruction ne la propose pas — un bureau qui note des
    // élèves n'a rien à y chercher.
    final divisions = divisionsDuBureau(
      divisionsAsync.value ?? const <Division>[],
      widget.bureau,
    );
    // Une seule division visible — c'est le cas d'un commandant de division
    // ou d'un commandant de promotion, cloisonnés sur la leur : il n'y a rien
    // à choisir,
    // on entre directement dans cette division et l'écran s'ouvre sur ses
    // classes et stages.
    final divisionUnique = divisions.length == 1 ? divisions.first : null;
    // Les notes portent sur une phase précise : ni « Toutes » les
    // divisions, ni « Toutes les promotions » n'y ont de sens (demande de
    // l'école, 29/12/2026). L'onglet s'ouvre donc sur la première division,
    // puis sur sa promotion la plus récente.
    final divisionFilter =
        divisionUnique?.id ??
        _divisionFilter ??
        (_portePrecise ? divisions.firstOrNull?.id : null);

    // Sous une division viennent, au même niveau, ses promotions et ses
    // stages — la Division de Formation des Spécialistes a les deux. Une
    // promotion mène ensuite à ses phases ; un stage se suffit à lui-même.
    final promotionsDeLaDivision = divisionFilter == null
        ? const <Promotion>[]
        : ref.watch(promotionsParDivisionProvider(divisionFilter));

    final promotionFilter =
        _promotionFilter ??
        (_portePrecise && _stageFilter == null
            ? promotionsDeLaDivision.firstOrNull?.id
            : null);

    final classesDeLaDivision = divisionFilter == null
        ? const <Classe>[]
        : (classesAsync.value ?? const <Classe>[])
              .where((c) => c.divisionId == divisionFilter)
              .toList();

    final stagesDeLaDivision = classesDeLaDivision
        .where((c) => c.type == ClasseType.stage)
        .toList();

    // Les phases ne se montrent que sous une promotion retenue : sous
    // « toutes », il n'y a pas de rang intermédiaire à afficher.
    final phasesDeLaPromotion = promotionFilter == null
        ? const <Classe>[]
        : classesDeLaDivision
              .where(
                (c) =>
                    c.type == ClasseType.phase &&
                    c.promotionId == promotionFilter,
              )
              .toList();

    // Ce sur quoi porte l'écran : la phase choisie, le stage choisi, ou
    // toutes les phases de la promotion retenue.
    final classesForDivision = _stageFilter != null
        ? classesDeLaDivision.where((c) => c.id == _stageFilter).toList()
        : promotionFilter != null
        ? phasesDeLaPromotion
        : classesDeLaDivision;

    final selectedDivision =
        divisionUnique ??
        (divisionFilter == null
            ? null
            : _findById(divisions, divisionFilter, (d) => d.id));
    // Un stage retenu vaut sélection directe : il n'a pas de phase où
    // descendre.
    //
    // Une promotion qui n'a qu'un groupe — toutes, hors Formation Continue,
    // depuis le 21/12/2026 — le désigne d'elle-même : sans cela, la rangée
    // des phases étant masquée, rien ne retenait de phase, et les contrôles
    // et les résultats ne paraissaient jamais.
    final phaseUnique = phasesDeLaPromotion.length == 1
        ? phasesDeLaPromotion.first
        : null;
    // La phase en cours : la première qui n'est pas close. FCB, CA1 et CA2
    // existent d'avance (29/12/2026) ; c'est dans celle-ci qu'on note et
    // qu'on inscrit, les suivantes attendant sa clôture.
    final phaseEnCours =
        ([...phasesDeLaPromotion]..sort((a, b) => a.ordre.compareTo(b.ordre)))
            .where((c) => !c.estCloturee)
            .firstOrNull;
    // Les notes portent toujours sur une phase : l'onglet s'ouvre sur celle
    // en cours plutôt que sur un écran vide.
    final phaseParDefaut = phaseUnique ?? (_portePrecise ? phaseEnCours : null);
    final selectedClasse = _stageFilter != null
        ? _findById(classesDeLaDivision, _stageFilter, (c) => c.id)
        : _classeFilter == null
        ? phaseParDefaut
        : _findById(classesForDivision, _classeFilter, (c) => c.id);

    // Ce sur quoi porte l'écran. Un élève entre dans une promotion et suit
    // toutes ses phases : choisir une phase ne restreint donc pas
    // l'effectif, c'est la promotion qui le délimite. Un stage a le sien.
    // Nul sous « toutes » — la division entière est alors la portée.
    final promotionInscription = promotionFilter == null
        ? null
        : promotionsDeLaDivision
              .where((p) => p.id == promotionFilter)
              .firstOrNull;
    // La phase où l'élève commence : celle qu'on regarde, sinon la
    // première du cursus — les phases arrivent dans l'ordre où elles ont
    // été créées, donc dans celui où elles se suivent.
    final classeInscription =
        selectedClasse ??
        phaseEnCours ??
        (phasesDeLaPromotion.isEmpty ? null : phasesDeLaPromotion.first);

    final classesRetenues = _stageFilter != null
        ? {_stageFilter!}
        : promotionFilter == null
        ? null
        : {for (final c in phasesDeLaPromotion) c.id};

    final sectionsDeLaPromotion = promotionFilter == null
        ? const <Section>[]
        : ref.watch(sectionsParPromotionProvider(promotionFilter));

    // Ceux que les onglets ont le droit de compter, nommément.
    //
    // Deux règles s'y rejoignent. La première : chacun son effectif, y
    // compris sous « Toutes » — la scolarité ne tient que ceux qui se
    // forment, les ressources humaines que le personnel de l'école. Les
    // onglets de situation ne manient que des identifiants et ne sauraient
    // pas faire ce partage seuls. La seconde : une section ne se dit pas en
    // phases, elle traverse toutes celles de sa promotion, et se transmet
    // donc elle aussi par ceux qu'elle tient.
    //
    // Nul tant que l'effectif se charge : une liste vide ferait afficher un
    // instant zéro partout, ce qui se lirait comme une réponse.
    final apprenantsCharges = apprenantsAsync.value;
    final apprenantsRetenus = apprenantsCharges == null
        ? null
        : apprenantsDuBureau(
            apprenantsCharges,
            bureau: widget.bureau,
            sectionRetenue: _sectionFilter,
          );

    // La Division de Commandement et Logistique n'instruit personne : elle
    // n'a ni promotion ni stage où ouvrir une fiche, et pourtant son
    // personnel s'enregistre et s'importe comme le reste de l'école.
    final tientDuPersonnel = selectedDivision?.tientDuPersonnel ?? false;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionHeader(
          title: widget.appreciationsSeulement
              ? 'Appréciations'
              : widget.notesSeulement
              ? 'Notes'
              : widget.bureau.titreEffectif,
        ),
        const SizedBox(height: 4),
        Text(
          widget.appreciationsSeulement
              ? 'Les appréciations hebdomadaires portées par les cadres sur '
                    'la promotion ou le stage retenu.'
              : widget.notesSeulement
              ? 'Activités sportives, modules interarmes, stages, contrôle '
                    'continu, examens et résultats de la promotion ou du '
                    'stage retenu.'
              : widget.bureau.propos,
          style: const TextStyle(color: AppColors.inkMuted, fontSize: 13),
        ),
        const SizedBox(height: 16),
        if (divisionUnique == null)
          divisionsAsync.when(
            data: (_) => _DivisionFilters(
              avecToutes: !_portePrecise,
              divisions: divisions,
              selected: divisionFilter,
              onSelect: (id) => setState(() {
                _divisionFilter = id;
                _promotionFilter = null;
                _stageFilter = null;
                _classeFilter = null;
                _sectionFilter = null;
              }),
            ),
            loading: () => const SizedBox(height: 40),
            error: (_, _) => const SizedBox.shrink(),
          ),
        if (promotionsDeLaDivision.isNotEmpty ||
            stagesDeLaDivision.isNotEmpty) ...[
          if (divisionUnique == null) const SizedBox(height: 12),
          PromotionsEtStagesFilters(
            promotions: promotionsDeLaDivision,
            stages: stagesDeLaDivision,
            choix: ChoixScolarite(
              promotionId: promotionFilter,
              stageId: _stageFilter,
            ),
            avecToutes: !_portePrecise,
            onChoix: (choix) => setState(() {
              _promotionFilter = choix.promotionId;
              _stageFilter = choix.stageId;
              _classeFilter = null;
              _sectionFilter = null;
            }),
          ),
        ],
        // Le rang des phases ne paraît que là où une promotion se découpe —
        // la Formation Continue, et de nouveau depuis le 29/12/2026 la
        // Formation Initiale et les Spécialistes (FCB, CA1, CA2). Ailleurs
        // la promotion n'a qu'un groupe : une rangée « Toutes les phases /
        // FCB » n'y offrirait aucun choix.
        //
        // `!= false` et non `== true` : tant que la liste des divisions se
        // charge, on ne retire rien.
        if (phasesDeLaPromotion.isNotEmpty &&
            selectedDivision?.decoupeEnPhases != false) ...[
          const SizedBox(height: 12),
          _ClasseFilters(
            // Les notes se lisent par phase : « Toutes les phases » n'y a
            // pas de sens.
            avecToutes: !_portePrecise,
            classes: phasesDeLaPromotion,
            selected: selectedClasse?.id,
            onSelect: (id) => setState(() => _classeFilter = id),
          ),
        ],
        // La répartition en sections ne paraît que sous une promotion : une
        // section n'existe pas ailleurs. Le bouton reste même quand il n'y
        // a encore aucune section — c'est par lui qu'on en crée.
        //
        // Et seulement à la Scolarité (demande de l'école, 29/12/2026) :
        // répartir les élèves est son affaire, non celle de l'Instruction.
        if (promotionInscription != null &&
            widget.bureau == Bureau.scolarite) ...[
          const SizedBox(height: 12),
          _SectionFilters(
            sections: sectionsDeLaPromotion,
            selected: _sectionFilter,
            onSelect: (id) => setState(() => _sectionFilter = id),
            onRepartir: () async {
              await showSectionsDialog(
                context,
                promotion: promotionInscription,
              );
              if (mounted) setState(() {});
            },
          ),
        ],
        if (selectedDivision != null &&
            !tientDuPersonnel &&
            classesAsync.hasValue &&
            promotionsDeLaDivision.isEmpty &&
            stagesDeLaDivision.isEmpty) ...[
          const SizedBox(height: 12),
          const Text(
            'Cette division ne porte encore ni promotion ni stage : il n\'y a '
            'pas où enregistrer un élève. Créez-en dans l\'onglet '
            'Promotions.',
            style: TextStyle(color: AppColors.inkMuted, fontSize: 13),
          ),
        ],
        const SizedBox(height: 16),
        // « Toutes » n'est pas l'absence de portée mais la portée la plus
        // large : l'école entière, ou ce que la RLS en laisse voir. Elle
        // ouvre donc les mêmes onglets qu'une division — situation de prise
        // d'armes, consultations, permissions, absences —, cumulés. Seule la
        // saisie y est fermée : on n'enregistre pas une permission sans dire
        // dans quelle phase.
        Expanded(
          child: _portePrecise && selectedClasse == null
              ? const EmptyState(
                  message:
                      'Choisissez une division, puis une promotion ou un '
                      'stage.',
                  icon: Icons.grading_outlined,
                )
              : widget.appreciationsSeulement
              ? AppreciationsTabView(
                  division: selectedDivision,
                  classe: selectedClasse,
                  classesRetenues: classesRetenues,
                  apprenantsRetenus: apprenantsRetenus,
                )
              : EntityTabsView(
                  notesSeulement: widget.notesSeulement,
                  bureau: widget.bureau,
                  division: selectedDivision,
                  classe: selectedClasse,
                  classesRetenues: classesRetenues,
                  apprenantsRetenus: apprenantsRetenus,
                  sousPromotion: promotionInscription != null,
                  elevesStagiairesTab: _apprenantsList(
                    apprenantsAsync,
                    divisionsAsync,
                    classesAsync,
                    selectedDivision,
                    selectedClasse,
                    isAdmin,
                    classesRetenues,
                    classeInscription,
                    promotionInscription,
                    tientDuPersonnel,
                  ),
                ),
        ),
      ],
    );
  }

  Widget _apprenantsList(
    AsyncValue<List<Apprenant>> apprenantsAsync,
    AsyncValue<List<Division>> divisionsAsync,
    AsyncValue<List<Classe>> classesAsync,
    Division? selectedDivision,
    Classe? selectedClasse,
    bool isAdmin,
    Set<String>? classesRetenues,
    Classe? classeInscription,
    Promotion? promotionInscription,
    bool tientDuPersonnel,
  ) {
    // Sur tablette l'écran est large mais bas : les boutons, la recherche et
    // la sélection prenaient la moitié de la hauteur, et il ne restait à la
    // liste qu'une fente de trois lignes où l'on peinait à faire défiler.
    // Tout tient maintenant dans un seul défilement — l'en-tête s'efface vers
    // le haut et rend sa place aux élèves.
    return CustomScrollView(
      slivers: [
        SliverToBoxAdapter(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // On enregistre dans une promotion, pas dans une phase : il suffit
              // donc qu'une promotion soit retenue. La phase transmise est celle
              // où l'élève commence — la première du cursus à défaut de choix.
              // Le `!= null` fait double emploi avec `ouvreUneFiche`, qui
              // le vérifie aussi ; il est là pour que Dart sache, en
              // dessous, que la division existe.
              if (selectedDivision != null &&
                  ouvreUneFiche(
                    division: selectedDivision,
                    classeInscription: classeInscription,
                  )) ...[
                // Un `Wrap` et non un `Row` : quatre boutons ne tiennent
                // pas sur la largeur d'une tablette, et un débordement
                // coupe le dernier au lieu de le renvoyer à la ligne.
                Wrap(
                  alignment: WrapAlignment.end,
                  spacing: 12,
                  runSpacing: 8,
                  children: [
                    OutlinedButton.icon(
                      onPressed: () => _imprimerListe(
                        apprenants: _filtrer(
                          apprenantsAsync.value ?? const [],
                          classesRetenues,
                        ),
                        division: selectedDivision,
                        promotion: promotionInscription,
                        stage: selectedClasse?.type == ClasseType.stage
                            ? selectedClasse
                            : null,
                      ),
                      icon: const Icon(Icons.print_outlined, size: 18),
                      label: const Text('Imprimer la liste'),
                    ),
                    OutlinedButton.icon(
                      onPressed: () => showImportApprenantsDialog(
                        context,
                        division: selectedDivision,
                        classe: classeInscription,
                      ),
                      icon: const Icon(Icons.upload_file_outlined, size: 18),
                      label: const Text('Importer un fichier Excel'),
                    ),
                    // Deux boutons pleins, et c'est voulu : sous les
                    // ressources humaines, ouvrir la fiche d'un militaire
                    // déjà en place et enregistrer une arrivée sont deux
                    // actes d'égale importance. Celui-ci n'apparaît que
                    // pour le personnel — une promotion ne reçoit pas
                    // d'affectés.
                    if (tientDuPersonnel)
                      FilledButton.icon(
                        onPressed: () => showRegisterApprenantDialog(
                          context,
                          division: selectedDivision,
                          classe: null,
                          nouvelAffecte: true,
                        ),
                        icon: const Icon(
                          Icons.move_to_inbox_outlined,
                          size: 18,
                        ),
                        label: const Text('Nouvel affecté'),
                      ),
                    FilledButton.icon(
                      onPressed: () => showRegisterApprenantDialog(
                        context,
                        division: selectedDivision,
                        classe: classeInscription,
                        promotion: promotionInscription,
                      ),
                      icon: const Icon(Icons.person_add_alt, size: 18),
                      label: const Text('Enregistrement individuel'),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
              ],
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _nomSearchCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Rechercher par nom',
                        prefixIcon: Icon(Icons.search, size: 20),
                        isDense: true,
                      ),
                      onChanged: (_) => setState(() {}),
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: TextField(
                      controller: _matriculeSearchCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Rechercher par matricule',
                        prefixIcon: Icon(Icons.search, size: 20),
                        isDense: true,
                      ),
                      onChanged: (_) => setState(() {}),
                    ),
                  ),
                ],
              ),
              if (isAdmin) ...[
                const SizedBox(height: 12),
                Align(
                  alignment: Alignment.centerRight,
                  child: _selectionMode
                      ? Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            TextButton(
                              onPressed: () => setState(() {
                                _selectionMode = false;
                                _selectedIds.clear();
                              }),
                              child: const Text('Annuler'),
                            ),
                            const SizedBox(width: 8),
                            OutlinedButton.icon(
                              onPressed: _selectedIds.isEmpty
                                  ? null
                                  : () => _deleteSelected(
                                      apprenantsAsync.value ?? const [],
                                    ),
                              icon: const Icon(
                                Icons.delete_outline,
                                size: 18,
                                color: AppColors.danger,
                              ),
                              label: Text(
                                'Supprimer la sélection (${_selectedIds.length})',
                              ),
                              style: OutlinedButton.styleFrom(
                                foregroundColor: AppColors.danger,
                                side: const BorderSide(color: AppColors.danger),
                              ),
                            ),
                          ],
                        )
                      : OutlinedButton.icon(
                          onPressed: () =>
                              setState(() => _selectionMode = true),
                          icon: const Icon(
                            Icons.delete_outline,
                            size: 18,
                            color: AppColors.danger,
                          ),
                          label: const Text('Supprimer'),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppColors.danger,
                            side: const BorderSide(color: AppColors.danger),
                          ),
                        ),
                ),
              ],
              const SizedBox(height: 16),
            ],
          ),
        ),
        apprenantsAsync.when(
          data: (apprenants) {
            final divisionsById = {
              for (final d in divisionsAsync.value ?? <Division>[]) d.id: d,
            };
            final classesById = {
              for (final c in classesAsync.value ?? <Classe>[]) c.id: c,
            };
            final sectionsById = {
              for (final s
                  in ref.watch(sectionsListProvider).value ?? <Section>[])
                s.id: s,
            };
            final filtered = _filtrer(apprenants, classesRetenues);

            if (filtered.isEmpty) {
              // UNE PROMOTION SANS GROUPE EST UN CUL-DE-SAC SILENCIEUX.
              // `ouvreUneFiche` cache l'enregistrement et l'import tant
              // qu'aucune phase n'existe — l'élève doit bien entrer
              // quelque part. Avant, la rangée des phases vide laissait
              // deviner ; elle ne paraît plus là où une promotion ne se
              // découpe pas. Sans ce message, l'écran se contentait de
              // « Aucun apprenant trouvé » devant deux boutons disparus,
              // et rien ne disait quoi faire.
              final promotionSansGroupe =
                  !tientDuPersonnel &&
                  promotionInscription != null &&
                  classeInscription == null;
              return SliverToBoxAdapter(
                child: EmptyState(
                  message: tientDuPersonnel
                      ? 'Aucun membre du personnel enregistré. Utilisez '
                            '« Enregistrement individuel » ou « Importer un '
                            'fichier Excel » ci-dessus.'
                      : promotionSansGroupe
                      ? 'Cette promotion n\'a pas encore de groupe, et un '
                            'élève doit entrer dans l\'un d\'eux. Créez-le '
                            'dans Instruction › Matières, puis revenez '
                            'enregistrer ou importer les élèves.'
                      : 'Aucun apprenant trouvé.',
                  icon: Icons.groups_outlined,
                ),
              );
            }

            final filteredIds = filtered.map((a) => a.id).toSet();
            final allSelected = filteredIds.every(_selectedIds.contains);

            return SliverMainAxisGroup(
              slivers: [
                if (isAdmin && _selectionMode)
                  SliverToBoxAdapter(
                    child: InkWell(
                      onTap: () => setState(() {
                        if (allSelected) {
                          _selectedIds.removeAll(filteredIds);
                        } else {
                          _selectedIds.addAll(filteredIds);
                        }
                      }),
                      child: Row(
                        children: [
                          Checkbox(
                            value: allSelected,
                            onChanged: (value) => setState(() {
                              if (value ?? false) {
                                _selectedIds.addAll(filteredIds);
                              } else {
                                _selectedIds.removeAll(filteredIds);
                              }
                            }),
                          ),
                          const SizedBox(width: 4),
                          Text(
                            allSelected
                                ? 'Tout désélectionner'
                                : 'Tout sélectionner',
                            style: const TextStyle(
                              fontWeight: FontWeight.w600,
                              color: AppColors.inkMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                SliverList.separated(
                  itemCount: filtered.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (context, index) {
                    final apprenant = filtered[index];
                    final division = divisionsById[apprenant.divisionId];
                    final classe = classesById[apprenant.classeId];
                    return _ApprenantTile(
                      apprenant: apprenant,
                      divisionNom: division?.nom ?? '—',
                      classeNom: classe?.nom,
                      sectionNom: sectionsById[apprenant.sectionId]?.nom,
                      isAdmin: isAdmin,
                      showCheckbox: _selectionMode,
                      selected: _selectedIds.contains(apprenant.id),
                      onSelectedChanged: (value) => setState(() {
                        if (value ?? false) {
                          _selectedIds.add(apprenant.id);
                        } else {
                          _selectedIds.remove(apprenant.id);
                        }
                      }),
                      onDelete: () => _deleteOne(apprenant),
                      onRequestDeletion: () => _requestDeletion(apprenant),
                      onRejectDeletion: () => _rejectDeletion(apprenant),
                    );
                  },
                ),
              ],
            );
          },
          loading: () => const SliverToBoxAdapter(
            child: Center(child: CircularProgressIndicator()),
          ),
          error: (error, _) => SliverToBoxAdapter(
            child: EmptyState(
              message: 'Erreur de chargement : ${messageErreur(error)}',
              icon: Icons.error_outline,
            ),
          ),
        ),
      ],
    );
  }
}

T? _findById<T>(List<T> items, String? id, String Function(T) idOf) {
  for (final item in items) {
    if (idOf(item) == id) return item;
  }
  return null;
}

/// Les sections d'une promotion, et le bouton qui ouvre leur répartition.
///
/// « Toutes » est la promotion entière ; « Sans section » n'est pas une
/// absence de filtre mais une question utile — qui reste à répartir.
class _SectionFilters extends StatelessWidget {
  const _SectionFilters({
    required this.sections,
    required this.selected,
    required this.onSelect,
    required this.onRepartir,
  });

  final List<Section> sections;
  final String? selected;
  final ValueChanged<String?> onSelect;
  final VoidCallback onRepartir;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        if (sections.isNotEmpty) ...[
          FilterChipPill(
            label: 'Toutes les sections',
            selected: selected == null,
            onTap: () => onSelect(null),
          ),
          for (final section in sections)
            FilterChipPill(
              label: section.nom,
              selected: selected == section.id,
              onTap: () => onSelect(section.id),
            ),
        ],
        OutlinedButton.icon(
          onPressed: onRepartir,
          icon: const Icon(Icons.account_tree_outlined, size: 18),
          label: Text(
            sections.isEmpty ? 'Répartir en sections' : 'Gérer les sections',
          ),
        ),
      ],
    );
  }
}

class _DivisionFilters extends StatelessWidget {
  const _DivisionFilters({
    required this.divisions,
    required this.selected,
    required this.onSelect,
    this.avecToutes = true,
  });

  final bool avecToutes;

  final List<Division> divisions;
  final String? selected;
  final ValueChanged<String?> onSelect;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        if (avecToutes)
          FilterChipPill(
            label: 'Toutes',
            selected: selected == null,
            onTap: () => onSelect(null),
          ),
        for (final division in divisions)
          FilterChipPill(
            label: division.nom,
            selected: selected == division.id,
            onTap: () => onSelect(division.id),
          ),
      ],
    );
  }
}

/// Les phases d'une promotion retenue — ce rang n'existe que sous une
/// promotion, un stage n'ayant pas de phase où descendre.
class _ClasseFilters extends StatelessWidget {
  const _ClasseFilters({
    required this.classes,
    required this.selected,
    required this.onSelect,
    this.avecToutes = true,
  });

  final bool avecToutes;
  final List<Classe> classes;
  final String? selected;
  final ValueChanged<String?> onSelect;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        if (avecToutes)
          FilterChipPill(
            label: 'Toutes les phases',
            selected: selected == null,
            onTap: () => onSelect(null),
          ),
        for (final classe in classes)
          FilterChipPill(
            label: classe.nom,
            selected: selected == classe.id,
            onTap: () => onSelect(classe.id),
          ),
      ],
    );
  }
}

class _ApprenantTile extends ConsumerWidget {
  const _ApprenantTile({
    required this.apprenant,
    required this.divisionNom,
    this.classeNom,
    this.sectionNom,
    this.isAdmin = false,
    this.showCheckbox = false,
    this.selected = false,
    this.onSelectedChanged,
    this.onDelete,
    this.onRequestDeletion,
    this.onRejectDeletion,
  });

  final Apprenant apprenant;
  final String divisionNom;
  final String? classeNom;
  final String? sectionNom;
  final bool isAdmin;
  final bool showCheckbox;
  final bool selected;
  final ValueChanged<bool?>? onSelectedChanged;
  final VoidCallback? onDelete;
  final VoidCallback? onRequestDeletion;
  final VoidCallback? onRejectDeletion;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pending = apprenant.suppressionDemandee;
    final photoPath = apprenant.photoPath;
    final photoUrl = photoPath == null
        ? null
        : ref.watch(apprenantPhotoUrlProvider(photoPath)).value;
    // Container + InkWell plutôt que Card/ListTile : aucun widget élevé
    // (Material type=card, PhysicalModel) dans l'arbre, donc aucune ombre
    // possible ici, y compris au survol.
    return Material(
      color: AppColors.blueMist,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadii.card),
        side: const BorderSide(color: AppColors.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => context.push('/scolarite/apprenants/${apprenant.id}'),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Row(
            children: [
              if (showCheckbox) ...[
                Checkbox(value: selected, onChanged: onSelectedChanged),
                const SizedBox(width: 4),
              ],
              CircleAvatar(
                backgroundColor: AppColors.cardBg,
                backgroundImage: photoUrl != null
                    ? NetworkImage(photoUrl)
                    : null,
                child: photoUrl != null
                    ? null
                    : Text(
                        // La même lettre que celle qui ouvre la ligne : le
                        // nom, puisque c'est par lui qu'on lit la liste.
                        apprenant.nom.isNotEmpty
                            ? apprenant.nom[0].toUpperCase()
                            : '?',
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          color: AppColors.blueDeep,
                        ),
                      ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      apprenant.nomComplet,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${apprenant.matriculeAffiche ?? "Sans matricule"} · $divisionNom'
                      '${classeNom != null ? ' · $classeNom' : ''}'
                      '${sectionNom != null ? ' · $sectionNom' : ''}',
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
                label: apprenant.statut.label,
                level: apprenant.statut == ApprenantStatut.actif
                    ? AlertLevel.success
                    : AlertLevel.warning,
              ),
              if (pending) ...[
                const SizedBox(width: 8),
                Tooltip(
                  message:
                      'Suppression demandée le '
                      '${apprenant.deletionRequestedAt!.day.toString().padLeft(2, '0')}/'
                      '${apprenant.deletionRequestedAt!.month.toString().padLeft(2, '0')}/'
                      '${apprenant.deletionRequestedAt!.year}',
                  child: const StatusChip(
                    label: 'Suppression demandée',
                    level: AlertLevel.critical,
                  ),
                ),
              ],
              if (isAdmin && pending)
                IconButton(
                  icon: const Icon(
                    Icons.close,
                    size: 20,
                    color: AppColors.inkMuted,
                  ),
                  onPressed: onRejectDeletion,
                  tooltip: 'Rejeter la demande',
                ),
              IconButton(
                icon: Icon(
                  pending && !isAdmin
                      ? Icons.hourglass_empty
                      : Icons.delete_outline,
                  color: pending && !isAdmin
                      ? AppColors.inkMuted
                      : AppColors.danger,
                ),
                onPressed: pending && !isAdmin
                    ? null
                    : (isAdmin ? onDelete : onRequestDeletion),
                tooltip: pending && !isAdmin
                    ? 'Suppression déjà demandée'
                    : (isAdmin ? 'Supprimer' : 'Demander la suppression'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Extension d'écran : le filtre appliqué à la liste, et son impression.
extension _ListeApprenants on _ApprenantsListScreenState {
  /// Ce que l'écran montre : la division, la portée retenue (promotion ou
  /// stage) et les deux recherches. La même règle sert à l'affichage et à
  /// l'impression — imprimer autre chose que ce qu'on voit serait une
  /// surprise.
  /// L'effectif que l'écran délimite : division, phase/stage retenus,
  /// section. Pas les recherches par nom et par matricule, qui ne
  /// restreignent pas la portée mais l'affichage.
  ///
  /// La distinction compte pour l'import des photos : celui qui vient de
  /// chercher un nom dans la barre de recherche ne s'attend pas à ce que
  /// l'import oublie tous les autres.
  List<Apprenant> _dansLaPortee(
    List<Apprenant> apprenants,
    Set<String>? classesRetenues,
  ) {
    return apprenants.where((a) {
      // Chacun son effectif, y compris sous « Toutes » : les ressources
      // humaines ne tiennent que le personnel de l'école, l'instruction et la
      // scolarité ne tiennent que ceux qui s'y forment. Même règle que pour
      // les onglets, écrite une fois dans `bureaux.dart`.
      if (!duBureau(a.type, widget.bureau)) return false;
      if (_divisionFilter != null && a.divisionId != _divisionFilter) {
        return false;
      }
      if (classesRetenues != null && !classesRetenues.contains(a.classeId)) {
        return false;
      }
      if (_sectionFilter != null && a.sectionId != _sectionFilter) {
        return false;
      }
      return true;
    }).toList();
  }

  List<Apprenant> _filtrer(
    List<Apprenant> apprenants,
    Set<String>? classesRetenues,
  ) {
    final nomQuery = _nomSearchCtrl.text.trim().toLowerCase();
    final matriculeQuery = _matriculeSearchCtrl.text.trim().toLowerCase();
    return _dansLaPortee(apprenants, classesRetenues).where((a) {
      if (nomQuery.isNotEmpty &&
          !a.nomComplet.toLowerCase().contains(nomQuery)) {
        return false;
      }
      if (matriculeQuery.isNotEmpty &&
          !(a.matricule ?? '').toLowerCase().contains(matriculeQuery)) {
        return false;
      }
      return true;
    }).toList();
  }

  /// Comment nommer la liste affichée — sur une feuille imprimée comme
  /// dans l'écran d'import des photos, qui doit dire contre quoi il
  /// rapproche les fichiers.
  String _libellePortee({
    required Division? division,
    required Promotion? promotion,
    required Classe? stage,
  }) {
    if (division?.tientDuPersonnel ?? false) return "Personnel de l'école";
    if (stage != null) return 'Stage ${stage.nom}';
    if (promotion == null) return 'Toutes promotions et stages';
    final section = _sectionFilter == null
        ? null
        : (ref.read(sectionsListProvider).value ?? const <Section>[])
              .where((s) => s.id == _sectionFilter)
              .firstOrNull;
    return '${promotion.intitule}'
        '${section == null ? '' : ' · ${section.nom}'}';
  }
}

extension _ImpressionListe on _ApprenantsListScreenState {
  /// Imprime la liste telle qu'elle est affichée. Le titre nomme la portée
  /// pour que la feuille se suffise à elle-même une fois détachée de
  /// l'écran.
  Future<void> _imprimerListe({
    required List<Apprenant> apprenants,
    required Division? division,
    required Promotion? promotion,
    required Classe? stage,
  }) async {
    final messenger = ScaffoldMessenger.of(context);
    if (apprenants.isEmpty) {
      messenger.showSnackBar(
        const SnackBar(
          content: Text('Aucun apprenant à imprimer dans cette liste.'),
          backgroundColor: AppColors.danger,
        ),
      );
      return;
    }
    try {
      final armoiries = (await rootBundle.load(
        'assets/images/armoiries_ci.png',
      )).buffer.asUint8List();

      // La section retenue se lit sur la pièce : une liste d'appel qui ne
      // dit pas de qui elle est la liste ne sert à rien une fois détachée
      // de l'écran. Le libellé est celui de l'écran — voir
      // [_libellePortee].
      final tientDuPersonnel = division?.tientDuPersonnel ?? false;
      final portee = _libellePortee(
        division: division,
        promotion: promotion,
        stage: stage,
      );

      final doc = buildListeApprenantsPdf(
        apprenants,
        titre: tientDuPersonnel
            ? 'Liste du personnel'
            : stage != null
            ? 'Liste des stagiaires'
            : promotion != null
            ? 'Liste des élèves'
            : 'Liste des élèves et stagiaires',
        sousTitre: '$portee · ${division?.nom ?? "Toutes divisions"}',
        armoiries: armoiries,
        theme: await chargerThemePdf(),
      );
      final bytes = await doc.save();
      if (!mounted) return;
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
}
