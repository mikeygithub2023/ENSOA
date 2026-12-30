import '../../models/apprenant.dart';
import '../../models/classe.dart';
import '../../models/division.dart';

/// Les trois bureaux qui se partagent l'effectif de l'école.
///
/// L'école ne tient pas « la scolarité » d'un seul tenant, et elle ne tient
/// pas non plus ses élèves et son personnel dans le même mouvement. Trois
/// bureaux s'y partagent le travail :
///
///  - **Instruction** tient la notation : les modules, le contrôle continu,
///    les examens, et les résultats qui s'en déduisent.
///  - **Scolarité** tient la personne de l'élève et du stagiaire : qui est au
///    rang, qui est en permission, qui est absent, qui est à l'infirmerie —
///    sans les notes, qui ne la regardent pas.
///  - **Ressources humaines** tient le personnel de l'école, et lui seul : la
///    Division de Commandement et Logistique n'instruit personne.
///
/// Les deux derniers montrent le même écran et posent les mêmes questions —
/// présent, absent, en permission, aux locaux —, à deux onglets près : le
/// dossier de pension et les décorations ne regardent que le personnel. Un
/// élève ne part pas à la retraite depuis l'école, et on ne décore pas une
/// promotion en cours d'instruction. On ne mêle plus le cadre de l'école à
/// ses élèves sous un même filtre : ni les mêmes personnes, ni tout à fait
/// les mêmes réponses.
///
/// La liste nominative et la fiche de chacun appartiennent aux trois : c'est
/// le même écran, avec autour le jeu d'onglets du bureau où l'on se trouve.
enum Bureau {
  instruction,
  scolarite,
  personnel;

  /// Ce bureau montre-t-il la situation des gens plutôt que leur notation ?
  ///
  /// La scolarité et les ressources humaines posent les mêmes questions —
  /// présent, absent, en permission, aux locaux — à deux effectifs
  /// différents. L'instruction, elle, note.
  bool get tientLaSituation => this != Bureau.instruction;

  /// Le titre de l'écran, et le nom du bureau dans la barre de navigation.
  String get libelle => switch (this) {
    Bureau.instruction => 'Instruction',
    Bureau.scolarite => 'Scolarité',
    Bureau.personnel => 'Ressources humaines',
  };

  /// Le titre de l'écran de l'effectif sous ce bureau.
  ///
  /// L'instruction garde « Élèves & Stagiaires » : son entrée de menu porte
  /// déjà ce nom, et sous la rubrique de l'administrateur c'est l'intitulé de
  /// l'onglet. Les deux autres n'ont qu'un écran, qui porte le nom du bureau.
  String get titreEffectif => switch (this) {
    Bureau.instruction => 'Élèves & Stagiaires',
    Bureau.scolarite => 'Scolarité',
    Bureau.personnel => 'Ressources humaines',
  };

  /// Ce que l'écran annonce sous son titre : de quoi ce bureau répond.
  String get propos => switch (this) {
    Bureau.instruction =>
      "Les activités sportives, les modules interarmes, les stages, le "
          "contrôle continu, les examens et les résultats de l'effectif "
          "retenu.",
    Bureau.scolarite =>
      "La situation des élèves et des stagiaires retenus : prise d'armes, "
          "statistiques, consultations, permissions, absences, locaux "
          "disciplinaires, appréciations.",
    Bureau.personnel =>
      "La situation du personnel de l'école : prise d'armes, consultations, "
          "permissions, absences, locaux disciplinaires, dossier de pension, "
          "décorations.",
  };
}

/// Les divisions que ce bureau propose dans son filtre.
///
/// La Division de Commandement et Logistique n'instruit personne : elle n'a
/// ni promotion, ni phase, ni note, et regroupe le personnel de l'école. Elle
/// est donc tout ce que les ressources humaines proposent, et la seule que
/// les deux autres écartent — un bureau qui suit des élèves n'a rien à y
/// chercher, et le bureau du personnel n'a rien à chercher ailleurs.
List<Division> divisionsDuBureau(List<Division> divisions, Bureau bureau) =>
    switch (bureau) {
      Bureau.instruction ||
      Bureau.scolarite => divisions.where((d) => !d.tientDuPersonnel).toList(),
      Bureau.personnel => divisions.where((d) => d.tientDuPersonnel).toList(),
    };

/// Cet apprenant relève-t-il du bureau où l'on se trouve ?
///
/// La scolarité et l'instruction ne tiennent que ceux qui se forment ; les
/// ressources humaines ne tiennent que le personnel de l'école.
bool duBureau(ApprenantType type, Bureau bureau) {
  final estDuPersonnel = type == ApprenantType.personnel;
  return bureau == Bureau.personnel ? estDuPersonnel : !estDuPersonnel;
}

/// Ceux que ce bureau tient dans la portée affichée, nommément.
///
/// ⚠ LA RÈGLE VAUT SOUS « TOUTES ». « Toutes » n'est pas l'absence de
/// portée mais la plus large de celles du bureau : l'école entière **de ce
/// bureau**. Les onglets de situation — prise d'armes, consultations,
/// permissions, absences, locaux — ne connaissent que des identifiants ; ils
/// ne sauraient pas, seuls, qu'un nom est celui d'un adjudant plutôt que
/// d'un élève. Sans cette liste, la prise d'armes de la Scolarité comptait
/// sous « Toutes » tout le personnel de l'école avec ses élèves et ses
/// stagiaires, et annonçait un effectif que nulle division ne pouvait
/// expliquer.
///
/// [sectionRetenue] restreint encore : une section traverse les phases de sa
/// promotion, elle ne se dit donc pas en classes mais par ceux qu'elle
/// tient.
Set<String> apprenantsDuBureau(
  List<Apprenant> apprenants, {
  required Bureau bureau,
  String? sectionRetenue,
}) {
  return {
    for (final a in apprenants)
      if (duBureau(a.type, bureau) &&
          (sectionRetenue == null || a.sectionId == sectionRetenue))
        a.id,
  };
}

/// Cette portée permet-elle d'ouvrir une fiche — à la main ou par import ?
///
/// Deux cas, et deux seulement : une phase ou un stage où verser un élève,
/// ou bien une division qui tient du personnel, lequel n'est en formation
/// nulle part et s'enregistre donc sans phase. Sous « Toutes », ou sous une
/// division dont aucune promotion n'est retenue, on ne sait pas où écrire :
/// les boutons se taisent plutôt que d'échouer à l'enregistrement.
bool ouvreUneFiche({
  required Division? division,
  required Classe? classeInscription,
}) {
  if (division == null) return false;
  return classeInscription != null || division.tientDuPersonnel;
}
