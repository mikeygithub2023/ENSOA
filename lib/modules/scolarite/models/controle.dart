import 'classe.dart';
import 'matiere.dart';

/// Les cinq natures d'évaluation (demande de l'école, 30/12/2026) :
/// activités sportives ([sport]), modules interarmes ([module]), stages
/// ([stage]), contrôle continu ([continu]) et examen ([examen]).
///
/// [module], [stage] et [sport] ne concernent que les phases (élèves) ;
/// [continu] et [examen] concernent aussi les stages de la Formation
/// Continue, avec un libellé qui varie (voir [ControleTypeLabels]).
enum ControleType { sport, module, stage, continu, examen }

ControleType controleTypeFromString(String value) {
  return switch (value) {
    'module' => ControleType.module,
    'sport' => ControleType.sport,
    'stage' => ControleType.stage,
    'intermediaire' => ControleType.examen,
    _ => ControleType.continu,
  };
}

extension ControleTypeLabels on ControleType {
  /// Valeur stockée en base — inchangée pour ne pas nécessiter de migration
  /// de données malgré le renommage d'affichage ('examen' reste
  /// 'intermediaire' en base).
  String get value => switch (this) {
    ControleType.module => 'module',
    ControleType.sport => 'sport',
    ControleType.stage => 'stage',
    ControleType.continu => 'continu',
    ControleType.examen => 'intermediaire',
  };

  /// Libellé de section/onglet ("Modules", "Contrôle continu", "Examen
  /// final" pour un stage ou "Examen" pour une classe).
  String sectionLabel(ClasseType classeType) => switch (this) {
    ControleType.module => 'Modules interarmes',
    ControleType.sport => 'Activités sportives',
    ControleType.stage => 'Stages',
    ControleType.continu => 'Contrôle continu',
    ControleType.examen =>
      classeType == ClasseType.stage ? 'Examen final' : 'Examen',
  };

  /// Forme nominale singulière, pour les phrases ("Enregistrer un module",
  /// "Aucun examen enregistré.").
  String noun(ClasseType classeType) => switch (this) {
    ControleType.module => 'module interarmes',
    ControleType.sport => 'séance sportive',
    ControleType.stage => 'stage',
    ControleType.continu => 'contrôle continu',
    ControleType.examen =>
      classeType == ClasseType.stage ? 'examen final' : 'examen',
  };

  /// La famille du catalogue où cette évaluation puise ses items — `null`
  /// pour le sport, qui puise dans les activités sportives.
  CategorieMatiere? get categorie => switch (this) {
    ControleType.module => CategorieMatiere.moduleInterarmes,
    ControleType.stage => CategorieMatiere.stage,
    ControleType.continu || ControleType.examen => CategorieMatiere.matiere,
    ControleType.sport => null,
  };

  /// Une évaluation sur un seul item, noté directement : module interarmes
  /// ou stage. Ni sous-modules, ni matières multiples.
  bool get surUnItem =>
      this == ControleType.module || this == ControleType.stage;
}

/// Évaluation d'une classe/stage, avec son propre coefficient, fixé à la
/// saisie. [type] détermine à la fois la valeur stockée et, combiné au type
/// de classe/stage, le libellé affiché (voir [ControleTypeLabels]).
///
/// Un module interarmes ou un stage porte un seul item du catalogue :
/// [matiereId] l'identifie et [libelle] reprend son nom. Un contrôle
/// continu ou un examen porte plusieurs matières, chacune avec son
/// coefficient (`ControleMatiere`) : [matiereId] y est nul.
class Controle {
  const Controle({
    required this.id,
    required this.divisionId,
    required this.classeId,
    required this.type,
    required this.libelle,
    required this.coefficient,
    this.matiereId,
    this.inclusBulletin = false,
  });

  final String id;
  final String divisionId;
  final String classeId;
  final ControleType type;
  final String libelle;
  final num coefficient;
  final String? matiereId;

  /// Coché par l'administrateur (menu "Bulletins") pour que ce contrôle
  /// entre dans le calcul des bulletins — voir [ControlesRepository.setInclusBulletin].
  final bool inclusBulletin;

  factory Controle.fromJson(Map<String, dynamic> json) {
    return Controle(
      id: json['id'] as String,
      divisionId: json['division_id'] as String,
      classeId: json['classe_id'] as String,
      type: controleTypeFromString(json['type'] as String? ?? 'continu'),
      libelle: json['libelle'] as String? ?? '',
      coefficient: json['coefficient'] as num,
      matiereId: json['matiere_id'] as String?,
      inclusBulletin: json['inclus_bulletin'] as bool? ?? false,
    );
  }
}

extension ControleLibelleQualifie on Controle {
  /// Le libellé de l'évaluation, suivi de sa nature quand celle-ci ne se
  /// devine pas au nom.
  ///
  /// Sans cette mention, une liste d'évaluations mêle sans les distinguer
  /// une note de module interarmes ou de stage — un seul item — et une
  /// note de contrôle ou d'examen, portée par plusieurs matières. Or les
  /// deux ne se forment pas de la même façon. Un module reprend le nom de
  /// son item, « Topographie » ne dit donc pas de quelle nature il s'agit.
  ///
  /// Le Sport n'a pas besoin de la mention : il ne porte pas de nom de
  /// matière et ne se confond avec rien.
  String get libelleQualifie => switch (type) {
    ControleType.module => '$libelle (module interarmes)',
    ControleType.stage => '$libelle (stage)',
    ControleType.sport ||
    ControleType.continu ||
    ControleType.examen => libelle,
  };
}
