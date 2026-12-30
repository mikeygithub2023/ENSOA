import 'roles.dart';

/// Le poste qu'occupe un agent — ce qu'on dirait de lui à l'école, et ce que
/// choisit celui qui lui ouvre un compte.
///
/// La base, elle, connaît deux familles de rôles séparées (scolarité et
/// soutien technique), parce que la centaine de politiques RLS reprises des
/// deux applications les interroge séparément. Le poste fait le pont : il dit
/// quel(s) rôle(s) poser, et évite qu'on ait à y penser à chaque création de
/// compte.
///
/// Deux postes portent les deux rôles à la fois :
///
///   - l'infirmerie est UNE seule infirmerie. Elle soigne les élèves
///     (consultations, visites médicales, pharmacie) et relève du soutien
///     technique pour ses tâches de service. Deux rôles, un seul poste.
///   - l'administrateur administre l'école entière, pas la moitié.
enum Poste {
  administrateur,
  // Le nom technique reste `chefDivision` : il voyage jusqu'à la base, où
  // soixante-dix-neuf règles d'accès le nomment. Seul son libellé change.
  chefDivision,

  /// Le bureau des ressources humaines : celui qui commande la Division de
  /// Commandement et Logistique.
  ///
  /// ⚠ IL PORTE LE MÊME RÔLE QU'UN COMMANDANT DE DIVISION, et ce n'est pas
  /// une négligence : `chef_division` est cité dans plus de cent politiques
  /// RLS — pensions, mouvements, décorations, appréciations, état nominatif.
  /// Lui donner un rôle à lui le priverait, en silence, de tout ce qui fait
  /// son métier. Ce qui les sépare est la DIVISION rattachée au compte :
  /// celle du commandement n'instruit personne. Voir `posteDepuisRoles`.
  ///
  /// Il porte les mêmes rôles qu'un commandant de division, et c'est voulu :
  /// la base ne connaît qu'un `chef_division`, et les soixante-dix-neuf
  /// règles d'accès qui le nomment valent pour lui sans être réécrites. Ce
  /// qui le distingue n'est pas un droit, c'est sa division — elle n'instruit
  /// personne, elle tient le personnel de l'école. Il est, de fait, le chef
  /// du bureau des ressources humaines.
  ressourcesHumaines,
  commandantPromotion,
  commandantBrigade,
  infirmerie,
  eleveStagiaire,
  chefSoutienTechnique,
  soutienPetrolier,
  garage,
  armurerie,
  postePolice,
  officierAdjoint,

  /// Un service créé en base plutôt qu'écrit ici. Le poste est unique ; le
  /// service qu'il désigne se choisit à l'ouverture du compte, dans le
  /// catalogue que tient l'administrateur.
  profilPersonnalise,
}

/// Les rôles que pose chaque poste. Un `null` d'un côté veut dire que le
/// poste ne relève pas de ce module — et la RLS ne lui accorde alors rien.
const rolesDuPoste = <Poste, (RoleScolarite?, RoleLogistique?)>{
  Poste.administrateur: (RoleScolarite.admin, RoleLogistique.administrateur),
  Poste.chefDivision: (RoleScolarite.chefDivision, null),
  // Le même couple que ci-dessus, et c'est le seul de la table à être
  // partagé : voir `posteDepuisRoles`, qui dit comment on les sépare.
  Poste.ressourcesHumaines: (RoleScolarite.chefDivision, null),
  Poste.commandantPromotion: (RoleScolarite.commandantPromotion, null),
  Poste.commandantBrigade: (RoleScolarite.commandantBrigade, null),
  Poste.infirmerie: (RoleScolarite.medecin, RoleLogistique.sante),
  Poste.eleveStagiaire: (RoleScolarite.eleveStagiaire, null),
  Poste.chefSoutienTechnique: (null, RoleLogistique.chefSoutienTechnique),
  Poste.soutienPetrolier: (null, RoleLogistique.soutienPetrolier),
  Poste.garage: (null, RoleLogistique.garage),
  Poste.armurerie: (null, RoleLogistique.armurerie),
  Poste.postePolice: (null, RoleLogistique.postePolice),
  Poste.officierAdjoint: (null, RoleLogistique.officierAdjoint),
  Poste.profilPersonnalise: (null, RoleLogistique.profilPersonnalise),
};

extension PosteLibelle on Poste {
  String get libelle => switch (this) {
    Poste.administrateur => 'Administrateur',
    Poste.chefDivision => 'Commandant de division',
    // ⚠ LE POSTE S'APPELLE « RESSOURCES HUMAINES », LA DIVISION GARDE SON
    // NOM. On nomme quelqu'un à un métier, pas à un organigramme : « Division
    // de Commandement et Logistique » désignait l'unité, pas la fonction, et
    // ne disait pas à l'administrateur ce que le compte allait pouvoir
    // faire. La division, elle, s'appelle toujours ainsi — voir
    // `codeDivisionCommandement`.
    Poste.ressourcesHumaines => 'Ressources humaines',
    Poste.commandantPromotion => 'Commandant de promotion',
    Poste.commandantBrigade => 'Commandant de brigade',
    Poste.infirmerie => 'Service de santé',
    Poste.eleveStagiaire => 'Élève / Stagiaire',
    Poste.chefSoutienTechnique => 'Chef Soutien Technique',
    Poste.soutienPetrolier => 'Soutien pétrolier',
    Poste.garage => 'Garage',
    Poste.armurerie => 'Armurerie',
    Poste.postePolice => 'Poste de Police',
    Poste.officierAdjoint => 'Officier Adjoint',
    Poste.profilPersonnalise => 'Profil personnalisé',
  };

  /// Le nom sous lequel la fonction de création connaît ce poste.
  ///
  /// Le serveur ne pose que des rôles, et deux postes posent les mêmes : il
  /// n'a donc pas à les distinguer, et sa table n'a pas à être réécrite ni
  /// redéployée. La différence vit dans la division rattachée au compte, que
  /// le serveur enregistre telle qu'on la lui donne.
  String get nomServeur => switch (this) {
    Poste.ressourcesHumaines => 'chef_division',
    _ => _enSerpent(name),
  };

  RoleScolarite? get roleScolarite => rolesDuPoste[this]!.$1;
  RoleLogistique? get roleLogistique => rolesDuPoste[this]!.$2;

  Set<Permission> get permissions =>
      permissionsDe(scolarite: roleScolarite, logistique: roleLogistique);
}

/// Retrouve le poste d'un profil à partir de ses deux rôles. Sert à afficher
/// « Infirmerie » plutôt que « Médecin + Service Santé ».
/// [divisionInstruit] dit si la division du compte instruit des élèves —
/// `divisionInstruit()` le calcule depuis la liste des divisions. Il ne sert
/// qu'à séparer les deux postes qui partagent le couple
/// (chef de division, aucun rôle logistique) : commander une division qui
/// instruit, ou commander la Division de Commandement et Logistique.
///
/// Laissé nul — la liste des divisions n'est pas encore lue, ou l'appelant ne
/// l'a pas sous la main —, on rend le poste ordinaire. Mieux vaut le libellé
/// le plus courant qu'un poste inventé sur un doute.
Poste? posteDepuisRoles(
  RoleScolarite? scolarite,
  RoleLogistique? logistique, {
  bool? divisionInstruit,
}) {
  // Traité avant la boucle, et non en s'en remettant à l'ordre de la table :
  // deux postes y portent ce couple, et un jour quelqu'un la réordonnera.
  if (scolarite == RoleScolarite.chefDivision && logistique == null) {
    return divisionInstruit == false
        ? Poste.ressourcesHumaines
        : Poste.chefDivision;
  }
  for (final e in rolesDuPoste.entries) {
    if (e.value.$1 == scolarite && e.value.$2 == logistique) return e.key;
  }
  return null;
}

/// `commandantPromotion` -> `commandant_promotion`.
String _enSerpent(String nom) =>
    nom.replaceAllMapped(RegExp('[A-Z]'), (m) => '_${m[0]!.toLowerCase()}');

/// Qui ouvre un compte pour qui, exprimé en postes — la chaîne de
/// commandement plutôt qu'un pouvoir unique : l'administrateur nomme les
/// chefs, et le chef du Soutien Technique arme lui-même son service, parce
/// qu'il sait qui tient le dépôt de carburant.
///
/// Un poste absent de cette table n'ouvre aucun compte. Elle est aussi
/// appliquée côté serveur par l'Edge Function de création : la liste
/// déroulante n'est qu'une commodité, elle ne protège rien.
const postesCreables = <Poste, Set<Poste>>{
  Poste.administrateur: {
    Poste.administrateur,
    Poste.chefDivision,
    Poste.ressourcesHumaines,
    Poste.commandantPromotion,
    Poste.commandantBrigade,
    Poste.infirmerie,
    Poste.chefSoutienTechnique,
    Poste.postePolice,
    Poste.officierAdjoint,
    Poste.profilPersonnalise,

    // Les trois services du soutien technique. Le chef du service les arme
    // lui-même — il sait qui tient le dépôt de carburant —, mais la
    // délégation ne lui en donne pas l'exclusivité : l'école a passé des
    // semaines sans armurier parce que seul le chef pouvait en nommer un.
    Poste.soutienPetrolier,
    Poste.garage,
    Poste.armurerie,
  },
  Poste.chefSoutienTechnique: {
    Poste.soutienPetrolier,
    Poste.garage,
    Poste.armurerie,
  },
};

/// Le titre sous lequel la maison nomme un poste, quand ce n'est pas son
/// libellé administratif : à l'ENSOA, celui qui tient le compte
/// d'administrateur est le Commandant de l'école. Le poste ne change pas —
/// mêmes rôles, mêmes droits — seul le nom qu'on lui donne à l'écran change.
///
/// Ce n'est qu'une proposition, offerte au moment de l'ouverture du compte.
/// Le champ « Titre affiché » reste libre, et laissé vide il rend au compte le
/// libellé de son poste.
///
/// [divisionInstruit] dit si la division retenue instruit des élèves. Celui
/// qui commande une division qui n'en instruit pas — la Division de
/// Commandement et Logistique — ne commande pas des élèves mais le personnel
/// de l'école : « Commandant de division » le nommerait mal. Le poste ne
/// change pas, ni ses droits ; seul le nom qu'on lui donne à l'écran change.
String? titreDUsage(Poste? poste, {bool? divisionInstruit}) => switch (poste) {
  Poste.administrateur => "Commandant de l'école",
  Poste.chefDivision when divisionInstruit == false => 'Chef du bureau RH',
  // Celui-ci n'a pas besoin qu'on lui dise quelle division : son poste la
  // nomme déjà.
  Poste.ressourcesHumaines => 'Chef du bureau RH',
  _ => null,
};
