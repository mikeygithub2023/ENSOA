/// Les rôles de l'école, dans les deux familles que la fusion réunit.
///
/// Un profil porte les deux, chacune facultative : un adjudant peut être
/// instructeur ET tenir l'armurerie. Un rôle nul veut dire « ne relève pas de
/// ce module » — et les politiques RLS, côté serveur, n'accordent alors rien.
///
/// Les deux énumérations sont le reflet exact des types `socle.app_role` et
/// `socle.user_role` en base. Elles restent séparées parce que la centaine de
/// politiques RLS reprises des deux applications les interroge séparément.
library;

// --- Scolarité ---------------------------------------------------------------

enum RoleScolarite {
  admin,
  chefDivision,
  commandantPromotion,
  commandantBrigade,
  eleveStagiaire,
  medecin,

  /// Le rôle PAR DÉFAUT de `socle.profiles`, posé par le déclencheur
  /// `handle_new_user` à chaque création de compte — et qui manquait ici.
  ///
  /// Son absence ne laissait pas un trou : elle envoyait ces comptes dans le
  /// repli de `appRoleFromString`, qui les faisait passer pour des élèves.
  /// Dix cadres de l'école ont ainsi porté les permissions d'un élève —
  /// « Adjudant ABBAS », « Capitaine TIA » —, et l'écran des espaces élèves
  /// proposait de les effacer comme des comptes orphelins. Constaté le
  /// 2026-12-01.
  ///
  /// **Il n'ouvre rien.** Ce n'est pas un oubli : un compte resté sur la
  /// valeur par défaut n'a reçu aucun poste, et l'école doit lui en nommer un
  /// depuis « Comptes du personnel ». Lui donner des droits en attendant
  /// reviendrait à décider à sa place de ce qu'il peut faire.
  instructeur,
}

const _valeursScolarite = {
  RoleScolarite.admin: 'admin',
  RoleScolarite.chefDivision: 'chef_division',
  RoleScolarite.commandantPromotion: 'commandant_promotion',
  RoleScolarite.commandantBrigade: 'commandant_brigade',
  RoleScolarite.eleveStagiaire: 'eleve_stagiaire',
  RoleScolarite.medecin: 'medecin',
  RoleScolarite.instructeur: 'instructeur',
};

extension RoleScolariteDb on RoleScolarite {
  String get valeurDb => _valeursScolarite[this]!;

  String get libelle => switch (this) {
    RoleScolarite.admin => 'Administrateur scolarité',
    RoleScolarite.chefDivision => 'Commandant de division',
    RoleScolarite.commandantPromotion => 'Commandant de promotion',
    RoleScolarite.commandantBrigade => 'Commandant de brigade',
    RoleScolarite.eleveStagiaire => 'Élève / Stagiaire',
    RoleScolarite.medecin => 'Médecin',
    RoleScolarite.instructeur => 'Instructeur (sans poste attribué)',
  };
}

RoleScolarite? roleScolariteDepuisDb(String? valeur) {
  if (valeur == null) return null;
  for (final e in _valeursScolarite.entries) {
    if (e.value == valeur) return e.key;
  }
  return null;
}

// --- Soutien technique -------------------------------------------------------

enum RoleLogistique {
  chefSoutienTechnique,
  soutienPetrolier,
  garage,
  armurerie,
  postePolice,
  officierAdjoint,
  sante,
  administrateur,

  /// Les services que l'école crée elle-même — intendance, sports,
  /// transmissions. Une seule valeur pour tous : le rôle dit la famille,
  /// la table `socle.profil_personnalise` dit lequel. Une valeur par profil
  /// aurait demandé de recompiler l'application à chaque service nouveau,
  /// ce qui est exactement ce qu'on veut éviter.
  profilPersonnalise,
}

const _valeursLogistique = {
  RoleLogistique.chefSoutienTechnique: 'chef_soutien_technique',
  RoleLogistique.soutienPetrolier: 'soutien_petrolier',
  RoleLogistique.garage: 'garage',
  RoleLogistique.armurerie: 'armurerie',
  RoleLogistique.postePolice: 'poste_police',
  RoleLogistique.officierAdjoint: 'officier_adjoint',
  RoleLogistique.sante: 'sante',
  RoleLogistique.administrateur: 'administrateur',
  RoleLogistique.profilPersonnalise: 'profil_personnalise',
};

extension RoleLogistiqueDb on RoleLogistique {
  String get valeurDb => _valeursLogistique[this]!;

  String get libelle => switch (this) {
    RoleLogistique.chefSoutienTechnique => 'Chef Soutien Technique',
    RoleLogistique.soutienPetrolier => 'Soutien pétrolier',
    RoleLogistique.garage => 'Garage',
    RoleLogistique.armurerie => 'Armurerie',
    RoleLogistique.postePolice => 'Poste de Police',
    RoleLogistique.officierAdjoint => 'Officier Adjoint',
    RoleLogistique.sante => 'Service Santé',
    RoleLogistique.administrateur => 'Administrateur plateforme',
    // Le vrai nom du service se lit en base ; celui-ci ne paraît que là où
    // l'on n'a pas encore chargé le catalogue.
    RoleLogistique.profilPersonnalise => 'Profil personnalisé',
  };
}

RoleLogistique? roleLogistiqueDepuisDb(String? valeur) {
  if (valeur == null) return null;
  for (final e in _valeursLogistique.entries) {
    if (e.value == valeur) return e.key;
  }
  return null;
}

// --- Permissions -------------------------------------------------------------

/// Ce qu'un poste a le droit de faire. Un profil cumule les permissions de
/// ses deux rôles : c'est ce cumul qui fait de l'ensemble un seul ERP plutôt
/// que deux applications partageant une base.
///
/// La navigation et les écrans se règlent là-dessus, jamais sur le rôle
/// directement : ajouter un rôle ne doit pas obliger à rouvrir chaque écran.
enum Permission {
  // Scolarité

  // Le tableau de bord réunit les chiffres de toute l'école — effectifs de
  // chaque division, parc, stocks. Il n'est ouvert qu'à l'administrateur :
  // pour les autres, il mêlait ce qu'ils commandent à ce qui ne les regarde
  // pas, et ne voulait plus dire grand-chose. Chacun a son écran d'accueil,
  // borné à son domaine.
  voirTableauBordScolarite,
  consulterApprenants,
  gererApprenants,
  gererCours,
  suivreCours,
  gererMatieres,
  editerBulletins,
  gererConsultations,
  gererVisitesMedicales,
  gererPharmacie,
  gererDepensesSante,
  voirSonEspaceEleve,
  administrerScolarite,

  // Soutien technique
  voirTableauBordLogistique,
  gererParc,
  gererMaintenance,
  gererCarburant,
  validerDistribution,
  gererArmement,
  validerDotationArme,
  gererPostePolice,
  gererActivites,
  voirMesTaches,
  voirTachesEquipe,

  // Commun
  voirJournalAudit,
  gererUtilisateurs,
  administrerPlateforme,
}

const _permissionsScolarite = <RoleScolarite, Set<Permission>>{
  RoleScolarite.admin: {
    Permission.voirTableauBordScolarite,
    Permission.consulterApprenants,
    Permission.gererApprenants,
    Permission.gererCours,
    Permission.gererMatieres,
    Permission.editerBulletins,
    Permission.gererPharmacie,
    Permission.gererDepensesSante,
    Permission.administrerScolarite,
    Permission.gererUtilisateurs,
    Permission.voirJournalAudit,
  },
  RoleScolarite.chefDivision: {
    Permission.consulterApprenants,
    Permission.gererApprenants,
    Permission.gererCours,
    Permission.gererMatieres,
  },
  // Les deux commandants d'une promotion ouvrent les mêmes écrans : la RLS
  // les borne l'un et l'autre aux phases de leur promotion. Ce qui les
  // distingue ne se voit pas ici mais en base — le Commandant de Brigade ne
  // saisit que les notes du module Sport, celui de Promotion les saisit
  // toutes. Une permission de plus ne changerait rien à cette limite, qui
  // porte sur des lignes et non sur des écrans.
  RoleScolarite.commandantPromotion: {
    Permission.consulterApprenants,
    Permission.gererApprenants,
    Permission.gererCours,
    Permission.gererMatieres,
  },
  RoleScolarite.commandantBrigade: {
    Permission.consulterApprenants,
    Permission.gererApprenants,
    Permission.gererCours,
    Permission.gererMatieres,
  },
  RoleScolarite.eleveStagiaire: {
    Permission.suivreCours,
    Permission.voirSonEspaceEleve,
  },
  RoleScolarite.medecin: {
    Permission.gererConsultations,
    Permission.gererVisitesMedicales,
    Permission.gererPharmacie,
    Permission.gererDepensesSante,
  },
  // Aucune. Voir la déclaration du rôle : un compte resté sur la valeur par
  // défaut attend qu'on lui nomme un poste. Surtout pas `suivreCours` ni
  // `voirSonEspaceEleve` — c'est précisément ce qu'il fallait lui retirer.
  // `<Permission>{}` et non `{}`, qui serait une Map vide.
  RoleScolarite.instructeur: <Permission>{},
};

// Le tableau de bord n'est plus le même pour tous.
//
// Il avait été fermé à tout le monde sauf à l'administrateur, et pour une
// bonne raison : il n'en existait qu'un, qui réunissait les chiffres de
// toute l'école. Chaque poste du soutien technique a maintenant le sien,
// borné à son service — l'armurier son armurerie, le garage son parc, le
// soutien pétrolier ses soutes, l'Officier Adjoint ses activités. La raison
// de la fermeture a disparu avec la page unique.
//
// La scolarité, elle, reste fermée : son tableau mêle toujours les
// divisions, et un commandant borné à la sienne y verrait ce qu'il ne
// commande pas.
const _permissionsLogistique = <RoleLogistique, Set<Permission>>{
  RoleLogistique.chefSoutienTechnique: {
    Permission.voirTableauBordLogistique,
    Permission.gererParc,
    Permission.gererMaintenance,
    Permission.gererCarburant,
    Permission.validerDistribution,
    Permission.gererArmement,
    Permission.validerDotationArme,
    Permission.gererUtilisateurs,
    Permission.voirTachesEquipe,
  },
  RoleLogistique.soutienPetrolier: {
    Permission.voirTableauBordLogistique,
    Permission.gererCarburant,
    Permission.validerDistribution,
    Permission.voirMesTaches,
  },
  RoleLogistique.garage: {
    Permission.voirTableauBordLogistique,
    Permission.gererParc,
    Permission.gererMaintenance,
    Permission.voirMesTaches,
  },
  RoleLogistique.armurerie: {
    Permission.voirTableauBordLogistique,
    Permission.gererArmement,
    Permission.validerDotationArme,
    Permission.voirMesTaches,
  },
  RoleLogistique.postePolice: {Permission.gererPostePolice},
  RoleLogistique.officierAdjoint: {
    Permission.voirTableauBordLogistique,
    Permission.gererActivites,
  },
  RoleLogistique.sante: {Permission.voirMesTaches},

  // Un profil personnalisé existe pour recevoir du travail, non pour ouvrir
  // l'ERP : ses tâches, et le tableau qui les présente. Rien d'autre.
  RoleLogistique.profilPersonnalise: {
    Permission.voirMesTaches,
    Permission.voirTableauBordLogistique,
  },
  // L'administrateur voit tout le soutien technique et les activités de
  // l'officier adjoint : ses rubriques figurent dans le menu comme celles
  // d'un chef de service.
  //
  // ⚠ C'est une vue, pas une main. La RLS ne lui accorde que la lecture sur
  // ces domaines (migration 018b, « lecture transversale ») : les écrans
  // s'ouvrent et affichent, mais un enregistrement serait refusé par le
  // serveur. Lui donner la main demanderait d'ajouter des politiques
  // d'écriture — décision d'organisation, pas de code.
  RoleLogistique.administrateur: {
    Permission.administrerPlateforme,
    Permission.voirJournalAudit,
    Permission.gererUtilisateurs,
    Permission.voirTableauBordLogistique,
    Permission.gererParc,
    Permission.gererMaintenance,
    Permission.gererCarburant,
    Permission.gererArmement,
    Permission.gererPostePolice,
    Permission.gererActivites,
    Permission.voirTachesEquipe,
  },
};

/// Tout ce que l'ERP sait faire, moins ce qui n'a de sens que pour un autre.
///
/// L'administrateur commande l'école : il lui faut la main sur chaque
/// rubrique, sans exception. Écrit comme un complément plutôt que comme une
/// liste, pour une raison vérifiée : la liste qu'il fallait tenir à jour
/// l'avait laissé sans accès aux consultations ni aux visites médicales,
/// sans que rien ne le signale. Une permission ajoutée demain lui reviendra
/// d'office.
///
/// Les deux exceptions ne sont pas des rubriques de l'ERP mais des vues
/// personnelles : « Mon espace » montre le dossier d'un élève — il n'en est
/// pas un —, et « Mes tâches » celles qu'un service a reçues de l'Officier
/// Adjoint — il n'en reçoit aucune, et voit déjà toutes celles de l'équipe.
/// Les lui ouvrir n'ajouterait que deux écrans vides.
final Set<Permission> _toutPouvoir = Permission.values.toSet()
  ..removeAll({Permission.voirSonEspaceEleve, Permission.voirMesTaches});

/// Les permissions d'un profil : l'union de ses deux rôles.
Set<Permission> permissionsDe({
  RoleScolarite? scolarite,
  RoleLogistique? logistique,
}) => {
  // L'administrateur passe avant les tables : les siennes ne sont plus
  // qu'un rappel de ce qu'il peut, non la source de son autorité.
  if (scolarite == RoleScolarite.admin ||
      logistique == RoleLogistique.administrateur)
    ..._toutPouvoir,
  if (scolarite != null) ..._permissionsScolarite[scolarite]!,
  if (logistique != null) ..._permissionsLogistique[logistique]!,
};

// Qui ouvre un compte pour qui ne s'exprime pas ici mais dans `postes.dart` :
// on nomme quelqu'un à un poste, pas à un rôle de module. Une seule table,
// une seule vérité.
