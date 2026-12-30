import '../../models/controle.dart';
import '../../models/matiere.dart';
import '../../models/note.dart';
import '../../models/sous_module.dart';

/// Règle de calcul des moyennes, partagée par le bulletin imprimé et les
/// statistiques d'une classe/stage : les deux doivent donner le même chiffre
/// pour le même apprenant, sans quoi l'un des deux ment.
///
/// Un apprenant sans note à une évaluation y est « non classé » : cette
/// évaluation est écartée du calcul, jamais comptée comme un zéro.

/// La clé d'un coefficient de matière : le contrôle ET la matière.
///
/// Depuis le 30/12/2026, une matière n'a plus un coefficient par phase mais
/// un par contrôle — fixé à la saisie de ce contrôle. La table des
/// coefficients est donc indexée par le couple.
String cleCoefficient(String controleId, String? matiereId) =>
    '$controleId/$matiereId';

/// Coefficient de chaque matière dans chaque contrôle continu ou examen,
/// indexé par [cleCoefficient].
Map<String, num> coefficientsMatieres(List<ControleMatiere> lignes) {
  return {
    for (final ligne in lignes)
      cleCoefficient(ligne.controleId, ligne.matiereId): ligne.coefficient,
  };
}

/// Note du module Sport : la moyenne pondérée de ses séances.
///
/// Les séances sont des sous-modules du module Sport, chacune avec le
/// coefficient fixé à sa création ; leur note vient d'une performance et
/// d'un barème plutôt que de la main de l'instructeur.
///
/// Un sous-module sans note est écarté du calcul — jamais compté comme un
/// zéro, conformément à la règle de l'école. `null` si aucun n'est noté.
num? moyenneSousModules(
  List<Note> notes,
  String controleId,
  List<SousModule> sousModules,
) {
  final duModule = sousModules.where((s) => s.moduleId == controleId);
  if (duModule.isEmpty) return null;

  num totalCoef = 0;
  num totalPoints = 0;
  for (final sousModule in duModule) {
    final note = _noteDuSousModule(notes, sousModule.id);
    if (note == null) continue;
    totalCoef += sousModule.coefficient;
    totalPoints += note * sousModule.coefficient;
  }
  return totalCoef == 0 ? null : totalPoints / totalCoef;
}

num? _noteDuSousModule(List<Note> notes, String sousModuleId) {
  for (final note in notes) {
    if (note.sousModuleId == sousModuleId) return note.note;
  }
  return null;
}

/// Moyenne des notes par matière d'un contrôle continu/examen, pondérée par
/// le coefficient que ce contrôle donne à chaque matière (1 par défaut).
///
/// [coefMatiereById] est indexé par [cleCoefficient].
num? moyenneMatieres(
  List<Note> notes,
  String controleId,
  Map<String, num> coefMatiereById,
) {
  num totalCoef = 0;
  num totalPoints = 0;
  var trouvee = false;
  for (final note in notes) {
    if (note.controleId != controleId) continue;
    trouvee = true;
    final coef =
        coefMatiereById[cleCoefficient(controleId, note.matiereId)] ?? 1;
    totalCoef += coef;
    totalPoints += note.note * coef;
  }
  if (!trouvee || totalCoef == 0) return null;
  return totalPoints / totalCoef;
}

/// Note d'un apprenant à une évaluation, quelle qu'en soit la nature —
/// `null` s'il n'y est pas classé.
num? noteAuControle(
  Controle controle,
  List<Note> notes,
  Map<String, num> coefMatiereById, {
  List<SousModule> sousModules = const [],
}) {
  return switch (controle.type) {
    // Le Sport : ses séances sont ses sous-modules.
    ControleType.sport => moyenneSousModules(notes, controle.id, sousModules),
    // Un module interarmes ou un stage : une note directe sur son item.
    ControleType.module ||
    ControleType.stage => noteDirecte(notes, controle.id),
    ControleType.continu ||
    ControleType.examen => moyenneMatieres(notes, controle.id, coefMatiereById),
  };
}

/// La note d'un module interarmes ou d'un stage : il n'en porte qu'une par
/// apprenant. `null` s'il n'y est pas noté.
num? noteDirecte(List<Note> notes, String controleId) {
  for (final note in notes) {
    if (note.controleId == controleId && note.sousModuleId == null) {
      return note.note;
    }
  }
  return null;
}

/// Ce qu'une évaluation apporte à la moyenne générale : des couples
/// (coefficient, note), une note absente laissant l'apprenant non classé.
///
/// Une évaluation ordinaire n'en apporte qu'un, à son coefficient. Le
/// module Sport, lui, n'a pas de poids propre (demande de l'école,
/// 30/12/2026 : le coefficient se fixe à l'ajout de chaque note) : chacune
/// de ses séances compte comme une évaluation, à son coefficient.
List<({num coefficient, num? note})> poidsDansLaMoyenne(
  Controle controle,
  List<Note> notes,
  Map<String, num> coefMatiereById, {
  List<SousModule> sousModules = const [],
}) {
  if (controle.type == ControleType.sport) {
    return [
      for (final seance in sousModules)
        if (seance.moduleId == controle.id)
          (
            coefficient: seance.coefficient,
            note: _noteDuSousModule(notes, seance.id),
          ),
    ];
  }
  return [
    (
      coefficient: controle.coefficient,
      note: noteAuControle(
        controle,
        notes,
        coefMatiereById,
        sousModules: sousModules,
      ),
    ),
  ];
}

/// Moyenne pondérée d'un apprenant sur [controles], chaque évaluation — et
/// chaque séance sportive — pesant son propre coefficient. `null` s'il
/// n'est classé nulle part.
///
/// [notes] ne doit contenir que les notes de cet apprenant.
num? moyenneGenerale({
  required List<Controle> controles,
  required List<Note> notes,
  required Map<String, num> coefMatiereById,
  List<SousModule> sousModules = const [],
}) {
  num totalCoef = 0;
  num totalPoints = 0;
  for (final controle in controles) {
    for (final p in poidsDansLaMoyenne(
      controle,
      notes,
      coefMatiereById,
      sousModules: sousModules,
    )) {
      final note = p.note;
      if (note == null) continue;
      totalCoef += p.coefficient;
      totalPoints += note * p.coefficient;
    }
  }
  return totalCoef == 0 ? null : totalPoints / totalCoef;
}
