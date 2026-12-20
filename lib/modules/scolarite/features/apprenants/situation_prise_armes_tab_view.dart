import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:sig_ensoa/core/erreurs.dart';
import 'package:sig_ensoa/core/theme.dart' hide AlertLevel, AlertLevelColor;
import '../../models/absence.dart';
import '../../models/apprenant.dart';
import '../../models/classe.dart';
import '../../models/consultation_medicale.dart';
import '../../models/division.dart';
import '../../models/local_disciplinaire.dart';
import '../../models/permission.dart';
import '../../shared/widgets/common.dart';
import '../matieres/providers/matieres_providers.dart';
import 'arrivees_et_departs_vue.dart';
import 'bureaux.dart';
import 'portee_promotion.dart';
import 'situation_du_jour.dart';
import 'providers/absences_providers.dart';
import 'providers/apprenants_providers.dart';
import 'providers/consultations_medicales_providers.dart';
import 'providers/locaux_disciplinaires_providers.dart';
import 'providers/permissions_providers.dart';

extension _CategorieStyle on CategorieSpa {
  String get label => switch (this) {
    CategorieSpa.present => 'Présents',
    CategorieSpa.permissionnaire => 'Permissionnaires',
    CategorieSpa.consultant => 'Consultants',
    CategorieSpa.malade => 'Malades',
    CategorieSpa.auxArrets => 'Aux arrêts',
    CategorieSpa.absent => 'Absents',
  };

  IconData get icone => switch (this) {
    CategorieSpa.present => Icons.check_circle_outline,
    CategorieSpa.permissionnaire => Icons.assignment_turned_in_outlined,
    CategorieSpa.consultant => Icons.medical_services_outlined,
    CategorieSpa.malade => Icons.local_hospital_outlined,
    CategorieSpa.auxArrets => Icons.gavel_outlined,
    CategorieSpa.absent => Icons.event_busy_outlined,
  };

  Color get couleur => switch (this) {
    CategorieSpa.present => AppColors.success,
    CategorieSpa.permissionnaire => AppColors.blueDeep,
    CategorieSpa.consultant => AppColors.blue,
    CategorieSpa.malade => AppColors.danger,
    CategorieSpa.auxArrets => AppColors.navy,
    CategorieSpa.absent => AppColors.warning,
  };
}

/// Les deux sous-rubriques de la prise d'armes.
///
/// Elles répondent à deux questions différentes, et c'est pourquoi elles ne
/// tiennent pas dans un même tableau : la première demande QUI EST LÀ CE
/// MATIN, la seconde QUI EST ARRIVÉ ET QUI EST PARTI. L'une se recalcule
/// chaque jour, l'autre est un historique.
enum _Rubrique { duJour, mouvements }

extension _RubriqueStyle on _Rubrique {
  String get label => switch (this) {
    _Rubrique.duJour => 'Situation du jour',
    _Rubrique.mouvements => 'Arrivées et départs',
  };

  IconData get icone => switch (this) {
    _Rubrique.duJour => Icons.groups_outlined,
    _Rubrique.mouvements => Icons.swap_horiz_rounded,
  };
}

/// Situation de Prise d'Armes (SPA).
///
/// Deux sous-rubriques sous un même en-tête, mais pas pour tout le monde :
///
///  - « Situation du jour » — l'effectif ventilé par rubrique (présents,
///    permissionnaires, consultants, malades, aux arrêts, absents), calculé
///    à partir de ce qui est déjà enregistré, sans nouvelle saisie. Les deux
///    bureaux la tiennent, chacun pour son effectif.
///  - « Arrivées et départs » — les nouveaux affectés que l'école vient de
///    recevoir, et ceux qu'elle a rendus à une autre unité. **Aux ressources
///    humaines seulement** : un nouvel affecté, un reversé sont des
///    mouvements de PERSONNEL, et les deux SPA sont séparées — la Scolarité
///    ne suit que les élèves et les stagiaires. Offerte sous la Scolarité,
///    la sous-rubrique y montrait le travail d'un autre bureau.
///
/// ⚠ UN REVERSÉ N'EST PLUS UN PRÉSENT. Il a quitté l'école : il sort de la
/// première sous-rubrique et passe dans la seconde. La règle est écrite une
/// fois, dans `situation_du_jour.dart` (`presentsALEcole`), pour que les
/// deux sous-rubriques ne puissent pas se contredire.
class SituationPriseArmesTabView extends StatefulWidget {
  const SituationPriseArmesTabView({
    super.key,
    required this.bureau,
    required this.division,
    required this.classe,
    this.classesRetenues,
    this.apprenantsRetenus,
  });

  /// Le bureau d'où l'on regarde. Lui seul décide s'il y a une seconde
  /// sous-rubrique : les mouvements du personnel sont l'affaire des
  /// ressources humaines.
  final Bureau bureau;

  /// Nulle sous « Toutes » : la vue cumule alors ce que l'utilisateur a le
  /// droit de voir, divisions confondues.
  final Division? division;
  final Classe? classe;

  /// Phases d'une promotion sélectionnée sans phase précise, nul sinon.
  final Set<String>? classesRetenues;

  /// Les élèves d'une section retenue, nommément — nul sous « toutes les
  /// sections ».
  final Set<String>? apprenantsRetenus;

  @override
  State<SituationPriseArmesTabView> createState() =>
      _SituationPriseArmesTabViewState();
}

class _SituationPriseArmesTabViewState
    extends State<SituationPriseArmesTabView> {
  _Rubrique _rubrique = _Rubrique.duJour;

  @override
  Widget build(BuildContext context) {
    // Sous la Scolarité, il n'y a qu'une sous-rubrique : le sélecteur
    // disparaît avec la seconde, plutôt que de rester seul avec un unique
    // choix — un bouton qui ne choisit rien.
    final avecMouvements = widget.bureau == Bureau.personnel;
    final rubrique = avecMouvements ? _rubrique : _Rubrique.duJour;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionHeader(title: 'Situation de Prise d\'Armes'),
        const SizedBox(height: 4),
        Text(
          switch (rubrique) {
            _Rubrique.duJour => 'Effectif du jour — ${dateDuJour()}',
            _Rubrique.mouvements =>
              'Ce que l\'école a reçu et ce qu\'elle a rendu',
          },
          style: const TextStyle(color: AppColors.inkMuted, fontSize: 13),
        ),
        if (avecMouvements) ...[
          const SizedBox(height: 12),
          SegmentedButton<_Rubrique>(
            segments: [
              for (final r in _Rubrique.values)
                ButtonSegment(
                  value: r,
                  label: Text(r.label),
                  icon: Icon(r.icone, size: 18),
                ),
            ],
            selected: {rubrique},
            showSelectedIcon: false,
            onSelectionChanged: (choix) =>
                setState(() => _rubrique = choix.first),
          ),
        ],
        const SizedBox(height: 16),
        Expanded(
          child: switch (rubrique) {
            _Rubrique.duJour => _SituationDuJourVue(
              division: widget.division,
              classe: widget.classe,
              classesRetenues: widget.classesRetenues,
              apprenantsRetenus: widget.apprenantsRetenus,
            ),
            _Rubrique.mouvements => ArriveesEtDepartsVue(
              division: widget.division,
              classesRetenues: widget.classesRetenues,
              apprenantsRetenus: widget.apprenantsRetenus,
            ),
          },
        ),
      ],
    );
  }
}

/// Situation de Prise d'Armes (SPA) — effectif du jour ventilé par
/// rubrique (présents, permissionnaires, consultants, malades, aux arrêts,
/// absents), calculée à partir des Permissions/Absences/Consultations
/// médicales/Locaux disciplinaires déjà enregistrés, sans nouvelle saisie.
/// Les repos médicaux se déduisent des jours de repos prescrits par le
/// médecin en fin de consultation : leur bénéficiaire n'est pas attendu sur
/// les rangs tant que le repos court, et compte parmi les malades au même
/// titre qu'un hospitalisé. Toujours relative à aujourd'hui.
///
/// Le classement lui-même est dans `situation_du_jour.dart`, où il se
/// vérifie sans monter d'écran.
class _SituationDuJourVue extends ConsumerWidget {
  const _SituationDuJourVue({
    required this.division,
    required this.classe,
    this.classesRetenues,
    this.apprenantsRetenus,
  });

  /// Nulle sous « Toutes » : la vue cumule alors ce que l'utilisateur a le
  /// droit de voir, divisions confondues.
  final Division? division;
  final Classe? classe;

  /// Phases d'une promotion sélectionnée sans phase précise, nul sinon.
  final Set<String>? classesRetenues;

  /// Les élèves d'une section retenue, nommément — nul sous « toutes les
  /// sections ». Une section traverse les phases de sa promotion : elle ne
  /// se dit pas en classes, mais par ceux qu'elle tient.
  final Set<String>? apprenantsRetenus;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final classe = this.classe;
    final portee = classe == null ? classesRetenues : null;
    final division = this.division;
    final apprenantsAsync =
        (classe != null
                ? ref.watch(apprenantsByClasseProvider(classe.id))
                : division != null
                ? ref.watch(apprenantsByDivisionProvider(division.id))
                : ref.watch(apprenantsListProvider))
            .dansLesClasses(portee, (a) => a.classeId)
            .pourLesApprenants(apprenantsRetenus, (a) => a.id);
    final permissionsAsync =
        (classe != null
                ? ref.watch(permissionsByClasseProvider(classe.id))
                : division != null
                ? ref.watch(permissionsByDivisionProvider(division.id))
                : ref.watch(permissionsToutesProvider))
            .dansLesClasses(portee, (p) => p.classeId)
            .pourLesApprenants(apprenantsRetenus, (p) => p.apprenantId);
    final absencesAsync =
        (classe != null
                ? ref.watch(absencesByClasseProvider(classe.id))
                : division != null
                ? ref.watch(absencesByDivisionProvider(division.id))
                : ref.watch(absencesToutesProvider))
            .dansLesClasses(portee, (a) => a.classeId)
            .pourLesApprenants(apprenantsRetenus, (a) => a.apprenantId);
    final consultationsAsync =
        (classe != null
                ? ref.watch(consultationsMedicalesByClasseProvider(classe.id))
                : division != null
                ? ref.watch(
                    consultationsMedicalesByDivisionProvider(division.id),
                  )
                : ref.watch(consultationsMedicalesToutesProvider))
            .dansLesClasses(portee, (c) => c.classeId)
            .pourLesApprenants(apprenantsRetenus, (c) => c.apprenantId);
    final locauxAsync =
        (classe != null
                ? ref.watch(locauxDisciplinairesByClasseProvider(classe.id))
                : division != null
                ? ref.watch(locauxDisciplinairesByDivisionProvider(division.id))
                : ref.watch(locauxDisciplinairesTousProvider))
            .dansLesClasses(portee, (l) => l.classeId)
            .pourLesApprenants(apprenantsRetenus, (l) => l.apprenantId);
    // Sous "Toutes phases / stages", l'effectif mélange les classes : on
    // rappelle celle de chaque apprenant entre parenthèses.
    final classesById = classe != null
        ? const <String, Classe>{}
        : <String, Classe>{
            for (final c
                in ref.watch(classesListProvider).value ?? const <Classe>[])
              c.id: c,
          };

    final loading =
        apprenantsAsync.isLoading ||
        permissionsAsync.isLoading ||
        absencesAsync.isLoading ||
        consultationsAsync.isLoading ||
        locauxAsync.isLoading;
    final error =
        apprenantsAsync.error ??
        permissionsAsync.error ??
        absencesAsync.error ??
        consultationsAsync.error ??
        locauxAsync.error;

    if (loading) return const Center(child: CircularProgressIndicator());
    if (error != null) {
      return EmptyState(
        message: 'Erreur de chargement : ${messageErreur(error)}',
        icon: Icons.error_outline,
      );
    }
    return _Contenu(
      // Un reversé a quitté l'école : il ne se ventile pas. La règle est
      // appliquée ici, une fois, avant que quoi que ce soit ne compte.
      apprenants: presentsALEcole(apprenantsAsync.value ?? const []),
      permissions: permissionsAsync.value ?? const [],
      absences: absencesAsync.value ?? const [],
      consultations: consultationsAsync.value ?? const [],
      locaux: locauxAsync.value ?? const [],
      classesById: classesById,
    );
  }
}

/// « samedi 5 decembre 2026 ». Hors de toute classe : les deux
/// sous-rubriques la lisent, et l'une d'elles n'est plus la meme classe.
String dateDuJour() {
  const jours = [
    'lundi',
    'mardi',
    'mercredi',
    'jeudi',
    'vendredi',
    'samedi',
    'dimanche',
  ];
  const mois = [
    'janvier',
    'février',
    'mars',
    'avril',
    'mai',
    'juin',
    'juillet',
    'août',
    'septembre',
    'octobre',
    'novembre',
    'décembre',
  ];
  final now = DateTime.now();
  final jour = jours[now.weekday - 1];
  return '$jour ${now.day} ${mois[now.month - 1]} ${now.year}';
}

class _Contenu extends StatefulWidget {
  const _Contenu({
    required this.apprenants,
    required this.permissions,
    required this.absences,
    required this.consultations,
    required this.locaux,
    required this.classesById,
  });

  final List<Apprenant> apprenants;
  final List<Permission> permissions;
  final List<Absence> absences;
  final List<ConsultationMedicale> consultations;
  final List<LocalDisciplinaire> locaux;

  /// Vide quand une classe/stage précis(e) est déjà sélectionné(e) — la
  /// provenance n'est alors plus ambiguë.
  final Map<String, Classe> classesById;

  @override
  State<_Contenu> createState() => _ContenuState();
}

/// Un nom dans une rubrique dépliée, précédé de ce qui l'y met.
///
/// Le détail n'est pas un ornement : depuis que le repos médical et
/// l'hospitalisation comptent ensemble, c'est lui — et lui seul — qui dit
/// lequel des deux retient l'intéressé.
class _Ligne {
  const _Ligne({required this.nom, this.detail});

  final String nom;
  final String? detail;
}

class _ContenuState extends State<_Contenu> {
  CategorieSpa? _expanded;

  @override
  Widget build(BuildContext context) {
    if (widget.apprenants.isEmpty) {
      return const EmptyState(
        message: 'Aucun apprenant pour cette phase ou ce stage.',
        icon: Icons.groups_outlined,
      );
    }

    final jour = DateTime.now();
    final parCategorie = <CategorieSpa, List<_Ligne>>{
      for (final c in CategorieSpa.values) c: [],
    };
    for (final apprenant in widget.apprenants) {
      final situation = situationDuJour(
        apprenantId: apprenant.id,
        permissions: widget.permissions,
        absences: widget.absences,
        consultations: widget.consultations,
        locaux: widget.locaux,
        jour: jour,
      );
      parCategorie[situation.categorie]!.add(
        _Ligne(nom: _libelleApprenant(apprenant), detail: situation.detail),
      );
    }

    // Les cartes se partagent toute la largeur disponible : autant de
    // colonnes que la largeur le permet (une par catégorie, plus
    // l'effectif total, quand l'écran est assez large), jamais plus
    // étroites que [largeurMinimale].
    const espacement = 12.0;
    const largeurMinimale = 150.0;
    final nbCartes = CategorieSpa.values.length + 1;

    return LayoutBuilder(
      builder: (context, constraints) {
        final colonnes =
            ((constraints.maxWidth + espacement) ~/
                    (largeurMinimale + espacement))
                .clamp(1, nbCartes);
        final largeur =
            (constraints.maxWidth - espacement * (colonnes - 1)) / colonnes;

        return SingleChildScrollView(
          child: Wrap(
            spacing: espacement,
            runSpacing: espacement,
            children: [
              _EffectifTotalCard(
                total: widget.apprenants.length,
                largeur: largeur,
              ),
              for (final categorie in CategorieSpa.values)
                _CategorieCard(
                  categorie: categorie,
                  lignes: parCategorie[categorie]!,
                  largeur: largeur,
                  expanded: _expanded == categorie,
                  onTap: () => setState(
                    () => _expanded = _expanded == categorie ? null : categorie,
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  /// Nom de l'apprenant, suivi de sa classe/stage entre parenthèses quand
  /// l'effectif affiché en mélange plusieurs.
  String _libelleApprenant(Apprenant apprenant) {
    final classe = widget.classesById[apprenant.classeId];
    if (classe == null) return apprenant.nomComplet;
    return '${apprenant.nomComplet} (${classe.nom})';
  }
}

class _EffectifTotalCard extends StatelessWidget {
  const _EffectifTotalCard({required this.total, required this.largeur});

  final int total;
  final double largeur;

  @override
  Widget build(BuildContext context) {
    // Même gabarit qu'une carte de catégorie — icône dans une pastille de
    // même taille et bordure de la couleur du fond — pour que les deux
    // types de cartes s'alignent exactement sur une rangée.
    return Container(
      width: largeur,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.navy,
        borderRadius: BorderRadius.circular(AppRadii.card),
        border: Border.all(color: AppColors.navy),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(14),
            ),
            child: const Icon(
              Icons.groups_outlined,
              color: Colors.white,
              size: 22,
            ),
          ),
          const SizedBox(height: 16),
          Text(
            '$total',
            style: const TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w800,
              color: Colors.white,
            ),
          ),
          const SizedBox(height: 4),
          const Text(
            'Effectif total',
            style: TextStyle(color: AppColors.blueSoft, fontSize: 13),
          ),
        ],
      ),
    );
  }
}

class _CategorieCard extends StatelessWidget {
  const _CategorieCard({
    required this.categorie,
    required this.lignes,
    required this.largeur,
    required this.expanded,
    required this.onTap,
  });

  final CategorieSpa categorie;
  final List<_Ligne> lignes;
  final double largeur;
  final bool expanded;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.cardBg,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadii.card),
        side: BorderSide(
          color: expanded ? categorie.couleur : AppColors.border,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: lignes.isEmpty ? null : onTap,
        child: Container(
          width: largeur,
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: categorie.couleur.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Icon(
                      categorie.icone,
                      color: categorie.couleur,
                      size: 22,
                    ),
                  ),
                  if (lignes.isNotEmpty)
                    Icon(
                      expanded ? Icons.expand_less : Icons.expand_more,
                      color: AppColors.inkMuted,
                      size: 20,
                    ),
                ],
              ),
              const SizedBox(height: 16),
              Text(
                '${lignes.length}',
                style: const TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                  color: AppColors.ink,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                categorie.label,
                style: const TextStyle(color: AppColors.inkMuted, fontSize: 13),
              ),
              if (expanded) ...[
                const SizedBox(height: 12),
                const Divider(height: 1),
                const SizedBox(height: 8),
                for (final ligne in lignes)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: _LigneNom(
                      ligne: ligne,
                      couleur: categorie.couleur,
                      // La carte, moins ses deux marges de 16 : au-delà,
                      // l'étiquette déborderait du cadre au lieu de se
                      // replier, un `WidgetSpan` n'étant pas tenu par la
                      // largeur du paragraphe.
                      largeurMax: largeur - 32,
                    ),
                  ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Le détail puis le nom, sur la même ligne, le nom repassant sous le
/// détail quand il est trop long.
///
/// Le détail est posé en `WidgetSpan` plutôt qu'en colonne de gauche : une
/// colonne fixe aurait réduit les noms à une bande de quelques caractères
/// dans une carte large de deux cents points, alors qu'ici le nom reprend
/// toute la largeur dès la deuxième ligne.
class _LigneNom extends StatelessWidget {
  const _LigneNom({
    required this.ligne,
    required this.couleur,
    required this.largeurMax,
  });

  final _Ligne ligne;
  final Color couleur;
  final double largeurMax;

  @override
  Widget build(BuildContext context) {
    final detail = ligne.detail;
    return Text.rich(
      TextSpan(
        children: [
          if (detail != null)
            WidgetSpan(
              alignment: PlaceholderAlignment.middle,
              child: Padding(
                padding: const EdgeInsets.only(right: 6),
                child: _Etiquette(
                  texte: detail,
                  couleur: couleur,
                  largeurMax: largeurMax,
                ),
              ),
            )
          else
            // Sans détail (les présents), la puce tient la place de
            // l'étiquette : deux noms l'un sous l'autre se liraient sinon
            // comme un seul nom sur deux lignes.
            const WidgetSpan(
              alignment: PlaceholderAlignment.middle,
              child: Padding(
                padding: EdgeInsets.only(right: 8),
                child: SizedBox(
                  width: 5,
                  height: 5,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: AppColors.inkMuted,
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
              ),
            ),
          TextSpan(text: ligne.nom),
        ],
      ),
      style: const TextStyle(fontSize: 13, color: AppColors.ink, height: 1.4),
    );
  }
}

/// L'étiquette du détail. Elle porte la couleur de la rubrique, mais la
/// couleur ne dit rien à elle seule : le mot est toujours écrit.
class _Etiquette extends StatelessWidget {
  const _Etiquette({
    required this.texte,
    required this.couleur,
    required this.largeurMax,
  });

  final String texte;
  final Color couleur;

  /// Au-delà, l'étiquette se replie sur une deuxième ligne plutôt que de
  /// sortir de la carte.
  final double largeurMax;

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: BoxConstraints(maxWidth: largeurMax.clamp(40.0, 260.0)),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
        decoration: BoxDecoration(
          color: couleur.withValues(alpha: 0.10),
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: couleur.withValues(alpha: 0.30)),
        ),
        child: Text(
          texte,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 11,
            height: 1.35,
            leadingDistribution: TextLeadingDistribution.even,
            fontWeight: FontWeight.w600,
            color: couleur,
          ),
        ),
      ),
    );
  }
}
