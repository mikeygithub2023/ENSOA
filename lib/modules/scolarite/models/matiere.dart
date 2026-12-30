/// La famille d'un item du catalogue (demande de l'école, 30/12/2026).
///
/// Chaque nature d'évaluation puise dans la sienne : un module interarmes
/// dans les modules interarmes, un stage dans les stages, un contrôle
/// continu ou un examen dans les matières.
enum CategorieMatiere { matiere, moduleInterarmes, stage }

CategorieMatiere categorieMatiereFromString(String? value) => switch (value) {
  'module_interarmes' => CategorieMatiere.moduleInterarmes,
  'stage' => CategorieMatiere.stage,
  _ => CategorieMatiere.matiere,
};

extension CategorieMatiereLabels on CategorieMatiere {
  /// Valeur stockée en base.
  String get value => switch (this) {
    CategorieMatiere.matiere => 'matiere',
    CategorieMatiere.moduleInterarmes => 'module_interarmes',
    CategorieMatiere.stage => 'stage',
  };

  /// L'onglet du catalogue.
  String get onglet => switch (this) {
    CategorieMatiere.matiere => 'Matières',
    CategorieMatiere.moduleInterarmes => 'Modules interarmes',
    CategorieMatiere.stage => 'Stages',
  };

  /// Forme singulière, pour les phrases (« Nouveau module interarmes »).
  String get nom => switch (this) {
    CategorieMatiere.matiere => 'matière',
    CategorieMatiere.moduleInterarmes => 'module interarmes',
    CategorieMatiere.stage => 'stage',
  };

  /// Le catalogue vide de cette famille.
  String get aucun => switch (this) {
    CategorieMatiere.matiere => 'Aucune matière au catalogue.',
    CategorieMatiere.moduleInterarmes =>
      'Aucun module interarmes au catalogue.',
    CategorieMatiere.stage => 'Aucun stage au catalogue.',
  };

  /// « Nouvelle matière », « Nouveau stage ».
  String get nouveau => switch (this) {
    CategorieMatiere.matiere => 'Nouvelle matière',
    CategorieMatiere.moduleInterarmes => 'Nouveau module interarmes',
    CategorieMatiere.stage => 'Nouveau stage',
  };
}

/// Un item du catalogue global (créé par l'administrateur) : une matière,
/// un module interarmes ou un stage, selon [categorie].
class Matiere {
  const Matiere({
    required this.id,
    required this.code,
    required this.nom,
    this.categorie = CategorieMatiere.matiere,
  });

  final String id;
  final String code;
  final String nom;
  final CategorieMatiere categorie;

  factory Matiere.fromJson(Map<String, dynamic> json) {
    return Matiere(
      id: json['id'] as String,
      code: json['code'] as String,
      nom: json['nom'] as String,
      categorie: categorieMatiereFromString(json['categorie'] as String?),
    );
  }
}

/// Une matière portée par un contrôle continu ou un examen, avec le
/// coefficient fixé à la saisie de ce contrôle.
///
/// Depuis le 30/12/2026, le coefficient d'une matière n'est plus celui de
/// la phase (les « affectations par phase » ont disparu) : chaque contrôle
/// pondère ses matières à sa façon.
class ControleMatiere {
  const ControleMatiere({
    required this.controleId,
    required this.matiereId,
    required this.coefficient,
  });

  final String controleId;
  final String matiereId;
  final num coefficient;

  factory ControleMatiere.fromJson(Map<String, dynamic> json) {
    return ControleMatiere(
      controleId: json['controle_id'] as String,
      matiereId: json['matiere_id'] as String,
      coefficient: json['coefficient'] as num,
    );
  }
}
