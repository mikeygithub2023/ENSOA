import 'package:flutter/material.dart';

import 'package:sig_ensoa/core/theme.dart' hide AlertLevel, AlertLevelColor;
import '../../models/classe.dart';
import '../../models/division.dart';
import 'appreciations_tab_view.dart';
import 'absences_tab_view.dart';
import 'bureaux.dart';
import 'consultations_medicales_tab_view.dart';
import 'controles_tab_view.dart';
import 'decorations_tab_view.dart';
import 'dossier_pension_tab_view.dart';
import 'locaux_disciplinaires_tab_view.dart';
import 'permissions_tab_view.dart';
import 'situation_prise_armes_tab_view.dart';
import 'statistiques_classe_tab_view.dart';

/// Les onglets que peut porter l'écran d'un effectif, tous bureaux confondus.
enum OngletEffectif {
  priseArmes,
  effectif,
  resultats,
  statistiques,
  controles,
  consultations,
  permissions,
  absences,
  locauxDisciplinaires,
  appreciations,
  dossierPension,
  decorations,
}

/// Les onglets d'un bureau, dans l'ordre où ils se présentent.
///
/// Deux d'entre eux ne paraissent que sur une phase ou un stage précis — les
/// résultats et les contrôles côté instruction, les statistiques côté
/// ressources humaines : sous « toutes phases / stages », ces rubriques
/// n'auraient pas de portée définie. Les autres se cumulent sans peine sur une
/// promotion ou une division entière.
///
/// « Effectif » — la liste nominative — figure dans les deux : c'est par elle
/// qu'on ouvre la fiche d'un élève, et les deux bureaux en ont besoin.
///
/// [notesSeulement] : l'onglet « Notes » de la rubrique Instruction (demande
/// de l'école, 29/12/2026) ne garde que la notation — le contrôle continu et
/// les examens, puis les résultats. La liste nominative, par laquelle on
/// ouvre une fiche, reste à la Scolarité.
List<OngletEffectif> ongletsDuBureau(
  Bureau bureau, {
  required bool avecClasse,
  bool notesSeulement = false,
}) {
  return switch (bureau) {
    // Les appréciations sont passées de la Scolarité à l'Instruction
    // (demande de l'école, 29/12/2026) : elles jugent l'élève en cours
    // d'instruction, à côté de ses notes.
    // Dans la rubrique Instruction, les appréciations ont leur propre onglet
    // (29/12/2026) : « Notes » ne garde que la notation.
    Bureau.instruction when notesSeulement => [
      if (avecClasse) ...[OngletEffectif.controles, OngletEffectif.resultats],
    ],
    Bureau.instruction => [
      OngletEffectif.effectif,
      if (avecClasse) ...[OngletEffectif.resultats, OngletEffectif.controles],
      OngletEffectif.appreciations,
    ],
    // Les mêmes questions aux deux effectifs — présent, absent, en
    // permission, aux locaux —, à deux près : le dossier de pension et les
    // décorations ne regardent que le personnel. Un élève ne part pas à la
    // retraite depuis l'école, et on ne décore pas une promotion en cours
    // d'instruction ; ces deux onglets n'auraient rien à montrer à la
    // scolarité qu'une liste vide.
    Bureau.scolarite || Bureau.personnel => [
      OngletEffectif.priseArmes,
      OngletEffectif.effectif,
      if (avecClasse) OngletEffectif.statistiques,
      OngletEffectif.consultations,
      OngletEffectif.permissions,
      OngletEffectif.absences,
      OngletEffectif.locauxDisciplinaires,
      // Les appréciations reviennent à la Scolarité (demande de l'école,
      // 30/12/2026) : elles ont quitté la rubrique Instruction.
      if (bureau == Bureau.scolarite) OngletEffectif.appreciations,
      // Ces deux rubriques ne sont pas des faits du jour mais l'état d'un
      // dossier : elles ferment la barre, après ce qui se relève au
      // quotidien.
      if (bureau == Bureau.personnel) ...[
        OngletEffectif.dossierPension,
        OngletEffectif.decorations,
      ],
    ],
  };
}

/// Onglets affichés une fois une division (et éventuellement une classe/stage)
/// sélectionnée, sous le bureau où l'on se trouve. Tous sont branchés sur les
/// données réelles.
/// Ce que l'onglet de l'effectif annonce, selon ce qu'on regarde.
///
/// La Division de Commandement et Logistique ne tient que du personnel ; une
/// phase ne tient que des élèves, un stage que des stagiaires. Sous
/// « Toutes », sans division ni phase, la liste réunit tout l'effectif de
/// l'école — le personnel de la DCL compris —, et c'est ce que l'intitulé
/// doit dire. Sous une promotion, en revanche, il n'y a que des élèves.
///
/// [avecPersonnel] : faux au bureau Instruction, qui n'en montre pas.
String intituleDeLEffectif({
  required Division? division,
  required Classe? classe,
  required bool sousPromotion,
  bool avecPersonnel = true,
}) {
  if (division?.tientDuPersonnel ?? false) return 'Personnel';
  // La Formation Continue n'a que des stagiaires, même sous une de ses
  // phases : le mot « élève » n'y a pas cours.
  if (division?.neFormeQueDesStagiaires ?? false) return 'Stagiaires';
  return switch (classe?.type) {
    ClasseType.phase => 'Élèves',
    ClasseType.stage => 'Stagiaires',
    null =>
      sousPromotion
          ? 'Élèves'
          : (division == null && avecPersonnel
                ? 'Personnel / Élèves / Stagiaires'
                : 'Élèves / Stagiaires'),
  };
}

class EntityTabsView extends StatefulWidget {
  const EntityTabsView({
    super.key,
    required this.bureau,
    required this.division,
    required this.classe,
    required this.elevesStagiairesTab,
    this.classesRetenues,
    this.apprenantsRetenus,
    this.sousPromotion = false,
    this.notesSeulement = false,
  });

  /// Voir [ongletsDuBureau].
  final bool notesSeulement;

  /// Le bureau dont on tient l'écran : c'est lui qui décide des onglets.
  final Bureau bureau;

  /// Nulle sous « Toutes » : les onglets cumulent alors les divisions que
  /// l'utilisateur a le droit de voir.
  final Division? division;
  final Classe? classe;
  final Widget elevesStagiairesTab;

  /// Phases retenues quand une promotion est sélectionnée sans phase
  /// précise — nul sous « Toutes promotions », où la portée est la division
  /// entière. Voir `portee_promotion.dart`.
  final Set<String>? classesRetenues;

  /// Les élèves d'une section retenue, nommément — nul sous « toutes les
  /// sections ». Une section traverse les phases de sa promotion : elle ne
  /// se dit pas en classes, mais par ceux qu'elle tient.
  final Set<String>? apprenantsRetenus;

  /// La portée est-elle une promotion ? Une promotion ne contient que des
  /// élèves, un stage que des stagiaires — c'est ce qui décide du mot.
  final bool sousPromotion;

  @override
  State<EntityTabsView> createState() => _EntityTabsViewState();
}

class _EntityTabsViewState extends State<EntityTabsView>
    with TickerProviderStateMixin {
  late TabController _controller;

  List<OngletEffectif> get _onglets => ongletsDuBureau(
    widget.bureau,
    avecClasse: widget.classe != null,
    notesSeulement: widget.notesSeulement,
  );

  /// Le mot suit la portée : une promotion et ses phases ne contiennent
  /// que des élèves, un stage que des stagiaires, et la Division de
  /// Commandement et Logistique du personnel — elle n'instruit personne.
  /// « Élèves / Stagiaires » ne subsiste que sous une division qui forme, ou
  /// sous « Toutes », où les deux se côtoient.
  String get _elevesStagiairesLabel => intituleDeLEffectif(
    division: widget.division,
    classe: widget.classe,
    sousPromotion: widget.sousPromotion,
    avecPersonnel: widget.bureau == Bureau.personnel,
  );

  /// Une phase se note aux cinq natures d'évaluation — activités
  /// sportives, modules interarmes, stages, contrôle continu, examen — : un
  /// seul mot les couvre. Un stage de la Formation Continue n'a que le
  /// contrôle continu et l'examen final.
  String get _controlesTabLabel => switch (widget.classe?.type) {
    ClasseType.phase => 'Évaluations',
    ClasseType.stage => 'Contrôle continu / Examen final',
    null => 'Contrôle continu / Examen',
  };

  String _libelle(OngletEffectif onglet) => switch (onglet) {
    OngletEffectif.priseArmes => 'Situation de Prise d\'Armes',
    OngletEffectif.effectif => _elevesStagiairesLabel,
    OngletEffectif.resultats => 'Résultats',
    OngletEffectif.statistiques => 'Statistiques générales',
    OngletEffectif.controles => _controlesTabLabel,
    OngletEffectif.consultations => 'Consultations médicales',
    OngletEffectif.permissions => 'Permissions',
    OngletEffectif.absences => 'Absences',
    OngletEffectif.locauxDisciplinaires => 'Locaux disciplinaires',
    OngletEffectif.appreciations => 'Appréciations',
    OngletEffectif.dossierPension => 'Dossier pension',
    OngletEffectif.decorations => 'Décorations',
  };

  IconData _icone(OngletEffectif onglet) => switch (onglet) {
    OngletEffectif.priseArmes => Icons.groups_outlined,
    // L'icône suit le mot : on ne coiffe pas le personnel de l'école d'une
    // toque d'étudiant.
    OngletEffectif.effectif =>
      (widget.division?.tientDuPersonnel ?? false)
          ? Icons.badge_outlined
          : Icons.school_outlined,
    OngletEffectif.resultats => Icons.insights_outlined,
    OngletEffectif.statistiques => Icons.bar_chart_outlined,
    OngletEffectif.controles => Icons.grading_outlined,
    OngletEffectif.consultations => Icons.medical_services_outlined,
    OngletEffectif.permissions => Icons.assignment_turned_in_outlined,
    OngletEffectif.absences => Icons.event_busy_outlined,
    OngletEffectif.locauxDisciplinaires => Icons.gavel_outlined,
    OngletEffectif.appreciations => Icons.star_outline_rounded,
    OngletEffectif.dossierPension => Icons.folder_shared_outlined,
    OngletEffectif.decorations => Icons.military_tech_outlined,
  };

  Widget _vue(OngletEffectif onglet) => switch (onglet) {
    OngletEffectif.priseArmes => SituationPriseArmesTabView(
      bureau: widget.bureau,
      division: widget.division,
      classe: widget.classe,
      classesRetenues: widget.classesRetenues,
      apprenantsRetenus: widget.apprenantsRetenus,
    ),
    OngletEffectif.effectif => widget.elevesStagiairesTab,
    // Les deux voient le même écran, chacun son volet : les résultats pour
    // l'instruction, l'effectif et sa disponibilité pour les RH.
    OngletEffectif.resultats => StatistiquesClasseTabView(
      classe: widget.classe!,
      bureau: Bureau.instruction,
      apprenantsRetenus: widget.apprenantsRetenus,
    ),
    OngletEffectif.statistiques => StatistiquesClasseTabView(
      classe: widget.classe!,
      bureau: widget.bureau,
      apprenantsRetenus: widget.apprenantsRetenus,
    ),
    OngletEffectif.controles => ControlesTabView(
      // Une classe est retenue : sa division l'est donc aussi.
      division: widget.division!,
      classe: widget.classe,
    ),
    OngletEffectif.consultations => ConsultationsMedicalesTabView(
      division: widget.division,
      classe: widget.classe,
      classesRetenues: widget.classesRetenues,
      apprenantsRetenus: widget.apprenantsRetenus,
    ),
    OngletEffectif.permissions => PermissionsTabView(
      division: widget.division,
      classe: widget.classe,
      classesRetenues: widget.classesRetenues,
      apprenantsRetenus: widget.apprenantsRetenus,
    ),
    OngletEffectif.absences => AbsencesTabView(
      division: widget.division,
      classe: widget.classe,
      classesRetenues: widget.classesRetenues,
      apprenantsRetenus: widget.apprenantsRetenus,
    ),
    OngletEffectif.locauxDisciplinaires => LocauxDisciplinairesTabView(
      division: widget.division,
      classe: widget.classe,
      classesRetenues: widget.classesRetenues,
      apprenantsRetenus: widget.apprenantsRetenus,
    ),
    OngletEffectif.appreciations => AppreciationsTabView(
      division: widget.division,
      classe: widget.classe,
      classesRetenues: widget.classesRetenues,
      apprenantsRetenus: widget.apprenantsRetenus,
    ),
    OngletEffectif.dossierPension => DossierPensionTabView(
      division: widget.division,
      classe: widget.classe,
      classesRetenues: widget.classesRetenues,
      apprenantsRetenus: widget.apprenantsRetenus,
    ),
    OngletEffectif.decorations => DecorationsTabView(
      division: widget.division,
      classe: widget.classe,
      classesRetenues: widget.classesRetenues,
      apprenantsRetenus: widget.apprenantsRetenus,
    ),
  };

  @override
  void initState() {
    super.initState();
    _controller = TabController(length: _onglets.length, vsync: this);
  }

  @override
  void didUpdateWidget(covariant EntityTabsView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_controller.length != _onglets.length) {
      final oldController = _controller;
      _controller = TabController(length: _onglets.length, vsync: this);
      oldController.dispose();
    } else if (oldWidget.division?.id != widget.division?.id ||
        oldWidget.classe?.id != widget.classe?.id) {
      _controller.index = 0;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final onglets = _onglets;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          decoration: BoxDecoration(
            color: AppColors.cardBg,
            borderRadius: BorderRadius.circular(AppRadii.control),
            border: Border.all(color: AppColors.border),
          ),
          child: TabBar(
            controller: _controller,
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            labelColor: AppColors.navy,
            unselectedLabelColor: AppColors.inkMuted,
            indicatorColor: AppColors.navy,
            indicatorWeight: 3,
            labelStyle: const TextStyle(
              fontWeight: FontWeight.w700,
              fontSize: 13,
            ),
            unselectedLabelStyle: const TextStyle(
              fontWeight: FontWeight.w600,
              fontSize: 13,
            ),
            tabs: [
              for (final onglet in onglets)
                Tab(
                  icon: Icon(_icone(onglet), size: 18),
                  text: _libelle(onglet),
                  iconMargin: const EdgeInsets.only(bottom: 4),
                ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        Expanded(
          child: TabBarView(
            controller: _controller,
            children: [for (final onglet in onglets) _vue(onglet)],
          ),
        ),
      ],
    );
  }
}
