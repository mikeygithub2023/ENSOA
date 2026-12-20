/// Le grade que porte un élève du fait de sa PROMOTION.
///
/// ⚠ CE N'EST PAS LA PHASE QUI DONNE LE GRADE. L'école ne dit pas
/// « de première année » ni « de deuxième année » : elle dit
/// « Elève sous-officier d'active de la 37ème promotion ». Le grade est
/// donc stable pendant toute la scolarité — un élève qui passe de FCB en
/// CA 1 puis en CA 2 garde le même. C'est l'inverse de ce que faisait le
/// barrème précédent, qui réécrivait le grade à chaque clôture de phase.
/// Corrigé le 09/12/2026, sur la formule donnée par le commandement.
///
/// La Formation Commune de Base se fait des deux côtés de l'école : la
/// Division de Formation Initiale la fait passer à ses généralistes, la
/// Division de Formation des Spécialistes à ses spécialistes. Le corps
/// d'appartenance tient donc à la division — d'où [divisionCode].
///
/// La même règle vit côté base (`scolarite.grade_de_la_promotion`). Si vous
/// modifiez ce barrème, modifiez aussi celui-là.
library;

/// Le code de la Division de Formation des Spécialistes, tel que
/// `socle.divisions` le porte.
const String codeDivisionSpecialistes = 'formation_specialistes';

/// Le grade proposé à un élève de la promotion [promotionNom].
///
/// Rend `null` quand la promotion n'est pas nommée, ou porte encore le nom
/// d'attente posé par la migration qui a créé les promotions : mieux vaut ne
/// rien proposer qu'inscrire « de la promotion à préciser » sur un bulletin.
String? gradeDeLaPromotion(String? promotionNom, {String? divisionCode}) {
  final nom = promotionNom?.trim() ?? '';
  if (nom.isEmpty) return null;

  final minuscules = nom.toLowerCase();
  if (minuscules.contains('préciser') || minuscules.contains('preciser')) {
    return null;
  }

  // « 37ème promotion » se reprend tel quel ; « 37ème » reçoit le mot
  // qui manque. Les deux façons de nommer une promotion existent dans la
  // base, et l'une comme l'autre doit donner une phrase qui se lit.
  final avecLeMot = minuscules.contains('promotion')
      ? _premiereLettreEnMinuscule(nom)
      : '$nom promotion';

  final corps = divisionCode == codeDivisionSpecialistes
      ? "Elève sous-officier spécialiste"
      : "Elève sous-officier d'active";

  return '$corps de la $avecLeMot';
}

/// « Promotion 37 » au milieu d'une phrase s'écrit « promotion 37 ».
String _premiereLettreEnMinuscule(String nom) =>
    nom.isEmpty ? nom : nom[0].toLowerCase() + nom.substring(1);
