import 'package:flutter/material.dart';

import '../../core/roles.dart';
import '../../models/profil.dart';

/// Les sections du menu. Un agent ne voit que celles où il a quelque chose à
/// faire : un armurier ne voit pas « Instruction », un instructeur ne voit pas
/// « Soutien technique », et l'administrateur voit tout.
///
/// La scolarité n'en fait plus une mais trois, parce que ce sont trois
/// bureaux distincts à l'école :
///
///  - **Instruction** tient la notation — les cours, les matières, les
///    modules, les contrôles, les examens, les bulletins ;
///  - **Scolarité** tient la personne de l'élève et du stagiaire — la
///    situation de prise d'armes, l'effectif, les consultations, les
///    permissions, les absences ;
///  - **Ressources humaines** tient le personnel de l'école, et lui seul.
///
/// Les deux derniers montrent le même écran : seul l'effectif change. On a
/// longtemps tenu les élèves et le cadre sous un même filtre, et il fallait
/// chaque fois se rappeler laquelle des quatre divisions n'instruisait
/// personne. Ce sont deux métiers, ils ont maintenant deux entrées.
///
/// Le service **Santé** sort du même mouvement : ses quatre écrans étaient
/// rangés sous « Scolarité » faute de section à eux, alors qu'ils ne relèvent
/// d'aucun des trois. L'onglet « Consultations médicales » reste la lecture
/// de ce que le service y a saisi.
enum SectionNav {
  instruction,
  scolarite,
  personnel,
  sante,
  soutienTechnique,
  commun,
}

extension SectionNavLibelle on SectionNav {
  String get libelle => switch (this) {
    SectionNav.instruction => 'Instruction',
    SectionNav.scolarite => 'Scolarité',
    SectionNav.personnel => 'Ressources humaines',
    SectionNav.sante => 'Santé',
    SectionNav.soutienTechnique => 'Soutien technique',
    SectionNav.commun => 'Général',
  };
}

class ElementNav {
  const ElementNav({
    required this.chemin,
    required this.libelle,
    required this.icone,
    required this.section,
    this.permissions = const {},
    this.masqueeSi = const {},
    this.iconeArme = false,
  });

  final String chemin;
  final String libelle;
  final IconData icone;
  final SectionNav section;

  /// Les permissions qui ouvrent cette entrée. Vide = ouverte à tous les
  /// comptes affectés. On ne teste jamais le rôle directement : ajouter un
  /// rôle ne doit pas obliger à rouvrir ce fichier.
  final Set<Permission> permissions;

  /// Les permissions qui, à l'inverse, retirent cette entrée. Sert à regrouper
  /// ailleurs ce qu'un profil voit déjà autrement : le super administrateur
  /// tient le parc, le carburant et l'armement sous une seule rubrique
  /// « Soutien technique », on cache donc pour lui les trois entrées séparées
  /// — sans les ôter au chef de service qui, lui, n'a que la sienne. Toujours
  /// une permission, jamais un rôle.
  final Set<Permission> masqueeSi;

  /// Material Icons ne propose délibérément aucune icône d'arme : l'armement
  /// utilise le dessin fourni avec l'application d'origine.
  final bool iconeArme;

  bool ouvertA(Profil profil) =>
      (permissions.isEmpty || permissions.any(profil.peut)) &&
      !masqueeSi.any(profil.peut);
}

/// Les chemins sont préfixés par module : `/admin`, `/notifications` et
/// `/login` existaient dans les deux applications d'origine et se seraient
/// percutés.
const elementsNav = <ElementNav>[
  ElementNav(
    chemin: '/',
    // Le tableau de bord, unique pour tous les postes : ouvert à tout compte
    // affecté, il ne montre à chacun que ce dont il relève.
    libelle: 'Tableau de bord',
    icone: Icons.grid_view_rounded,
    section: SectionNav.commun,
  ),

  // Juste après l'accueil : ce qui attend une réponse doit se voir dès
  // l'ouverture, sans descendre la colonne. C'est la seule entrée qui porte
  // un compteur.
  ElementNav(
    chemin: '/notifications',
    libelle: 'Notifications',
    icone: Icons.notifications_rounded,
    section: SectionNav.commun,
  ),

  // L'assistant. Il était rangé en quatrième onglet de l'« Administration »,
  // où personne n'allait le chercher : on ouvre cette rubrique pour créer un
  // compte, pas pour interroger l'école. Il tient donc son entrée, en haut de
  // la colonne, là où l'on passe.
  //
  // Les deux permissions sont exactement celles qui ouvraient l'onglet : ni un
  // compte de plus, ni un de moins. Et ce n'est pas le menu qui protège — la
  // fonction serveur relit le rôle de l'appelant et ne rassemble que ce qu'il
  // commande : la scolarité pour l'administrateur de l'école, le soutien
  // technique pour son chef. Déplacer l'entrée ne touche à rien de cela.
  ElementNav(
    chemin: '/assistant',
    libelle: 'Assistant IA',
    icone: Icons.auto_awesome_rounded,
    section: SectionNav.commun,
    permissions: {
      Permission.administrerScolarite,
      Permission.administrerPlateforme,
    },
  ),

  // --- Instruction ---

  // Comme « Soutien technique » plus bas : pour qui administre la plateforme,
  // les quatre rubriques de l'instruction sous une seule entrée à onglets, à la
  // place des quatre entrées séparées, masquées ci-dessous pour ce même profil.
  ElementNav(
    chemin: '/instruction',
    libelle: 'Instruction',
    icone: Icons.school_rounded,
    section: SectionNav.instruction,
    permissions: {Permission.administrerPlateforme},
  ),
  // La liste nominative sert aux deux bureaux : l'instruction y entre pour les
  // notes, les ressources humaines pour le dossier. C'est le même écran et la
  // même liste, avec autour le jeu d'onglets du bureau où l'on se trouve —
  // voir `bureaux.dart`. Le chemin ne change pas : il porte les fiches élèves
  // et les contrôles en sous-routes, et les liens déjà en circulation.
  ElementNav(
    chemin: '/scolarite/apprenants',
    libelle: 'Élèves & Stagiaires',
    icone: Icons.groups_rounded,
    section: SectionNav.instruction,
    permissions: {Permission.consulterApprenants},
    masqueeSi: {Permission.administrerPlateforme},
  ),
  ElementNav(
    chemin: '/scolarite/cours',
    libelle: 'Cours',
    icone: Icons.school_rounded,
    section: SectionNav.instruction,
    // `suivreCours` en est retiré : l'élève a son propre écran, « Mon
    // espace », où ses cours lui sont présentés comme ils le concernent —
    // et non la rubrique de dépôt de l'instructeur, qu'il ouvrait jusqu'ici
    // pour y trouver des boutons sans effet pour lui.
    permissions: {Permission.gererCours},
    masqueeSi: {Permission.administrerPlateforme},
  ),
  ElementNav(
    chemin: '/scolarite/matieres',
    libelle: 'Catalogue',
    icone: Icons.menu_book_rounded,
    section: SectionNav.instruction,
    permissions: {Permission.gererMatieres},
    masqueeSi: {Permission.administrerPlateforme},
  ),
  ElementNav(
    chemin: '/scolarite/bulletins',
    libelle: 'Bulletins',
    icone: Icons.assignment_turned_in_rounded,
    section: SectionNav.instruction,
    permissions: {Permission.editerBulletins},
    masqueeSi: {Permission.administrerPlateforme},
  ),

  // --- Scolarité ---

  // Une seule entrée, parce que le bureau tient un seul écran : l'effectif
  // choisi en haut, et au-dessous ce qui le concerne — prise d'armes,
  // statistiques, consultations, permissions, absences. Elle n'est pas masquée
  // pour l'administrateur : c'est déjà une rubrique à onglets, il n'y a rien à
  // regrouper.
  ElementNav(
    chemin: '/scolarite',
    libelle: 'Scolarité',
    icone: Icons.school_outlined,
    section: SectionNav.scolarite,
    permissions: {Permission.consulterApprenants},
  ),

  // --- Ressources humaines ---

  // Le même écran, le même jeu d'onglets, mais le personnel de l'école au
  // lieu de ses élèves — la Division de Commandement et Logistique, qui
  // n'instruit personne. Elle ne paraît plus dans le filtre de la scolarité :
  // ce sont deux métiers, et on ne les tient plus sous le même entonnoir.
  ElementNav(
    chemin: '/ressources-humaines',
    libelle: 'Ressources humaines',
    icone: Icons.badge_rounded,
    section: SectionNav.personnel,
    permissions: {Permission.consulterApprenants},
  ),

  // --- Santé ---

  // Comme l'instruction : une seule entrée à onglets pour qui administre la
  // plateforme, le médecin gardant les siennes.
  ElementNav(
    chemin: '/scolarite/sante',
    libelle: 'Santé',
    icone: Icons.local_hospital_rounded,
    section: SectionNav.sante,
    permissions: {Permission.administrerPlateforme},
  ),
  ElementNav(
    chemin: '/scolarite/consultations',
    libelle: 'Consultations',
    icone: Icons.medical_services_rounded,
    section: SectionNav.sante,
    permissions: {Permission.gererConsultations},
    masqueeSi: {Permission.administrerPlateforme},
  ),
  ElementNav(
    chemin: '/scolarite/visites-medicales',
    libelle: 'Visites médicales',
    icone: Icons.event_available_rounded,
    section: SectionNav.sante,
    permissions: {Permission.gererVisitesMedicales},
    masqueeSi: {Permission.administrerPlateforme},
  ),
  ElementNav(
    chemin: '/scolarite/pharmacie',
    libelle: 'Pharmacie',
    icone: Icons.medication_rounded,
    section: SectionNav.sante,
    permissions: {Permission.gererPharmacie},
    masqueeSi: {Permission.administrerPlateforme},
  ),
  ElementNav(
    chemin: '/scolarite/depenses',
    libelle: 'Dépenses santé',
    icone: Icons.receipt_long_rounded,
    section: SectionNav.sante,
    permissions: {Permission.gererDepensesSante},
    masqueeSi: {Permission.administrerPlateforme},
  ),

  // Le dossier de l'élève, vu par l'élève. Ce n'est pas une rubrique de
  // l'école mais une vue personnelle, comme « Mes tâches » au soutien
  // technique : elle reste au général.
  ElementNav(
    chemin: '/scolarite/mon-espace',
    libelle: 'Mon espace',
    icone: Icons.account_box_rounded,
    section: SectionNav.commun,
    permissions: {Permission.voirSonEspaceEleve},
  ),

  // --- Soutien technique ---

  // Le regroupement du super administrateur : les trois dashboards — garage,
  // soutien pétrolier, armurerie — sous une seule entrée à trois onglets. Il
  // ne paraît que pour qui administre la plateforme, et prend la place des
  // trois entrées séparées, masquées ci-dessous pour ce même profil.
  ElementNav(
    chemin: '/logistique/soutien-technique',
    libelle: 'Soutien technique',
    icone: Icons.engineering_rounded,
    section: SectionNav.soutienTechnique,
    permissions: {Permission.administrerPlateforme},
  ),
  // Le Garage : son tableau de bord, la liste des véhicules et, bientôt, les
  // ordres de mission, réunis en un espace à onglets. L'entrée garde son chemin
  // `/logistique/parc` — c'est toujours le parc qu'on ouvre, enrichi.
  ElementNav(
    chemin: '/logistique/parc',
    libelle: 'Garage',
    icone: Icons.directions_car_filled_rounded,
    section: SectionNav.soutienTechnique,
    permissions: {Permission.gererParc, Permission.gererMaintenance},
    masqueeSi: {Permission.administrerPlateforme},
  ),
  ElementNav(
    chemin: '/logistique/carburant',
    libelle: 'Carburant',
    icone: Icons.local_gas_station_rounded,
    section: SectionNav.soutienTechnique,
    permissions: {Permission.gererCarburant},
    masqueeSi: {Permission.administrerPlateforme},
  ),
  ElementNav(
    chemin: '/logistique/armement',
    libelle: 'Armement',
    icone: Icons.security_rounded,
    iconeArme: true,
    section: SectionNav.soutienTechnique,
    permissions: {Permission.gererArmement},
    masqueeSi: {Permission.administrerPlateforme},
  ),
  // Les activités de l'école, et les tâches que chacun en tire. Ouvert à tout
  // compte : chacun y tient sa liste. L'élève a son propre espace.
  //
  // L'entrée se tient ici, juste avant le Poste de Police, et non en bas avec
  // le reste du général : c'est au soutien technique qu'elle sert d'abord.
  ElementNav(
    chemin: '/logistique/taches',
    libelle: 'Activités',
    icone: Icons.checklist_rounded,
    section: SectionNav.commun,
    masqueeSi: {Permission.voirSonEspaceEleve},
  ),
  ElementNav(
    chemin: '/logistique/poste-police',
    libelle: 'Poste de Police',
    icone: Icons.local_police_rounded,
    section: SectionNav.soutienTechnique,
    permissions: {Permission.gererPostePolice},
  ),

  ElementNav(
    chemin: '/audit',
    libelle: "Journal d'audit",
    icone: Icons.fact_check_rounded,
    section: SectionNav.commun,
    permissions: {Permission.voirJournalAudit},
  ),
  ElementNav(
    chemin: '/administration',
    libelle: 'Administration',
    icone: Icons.admin_panel_settings_rounded,
    section: SectionNav.commun,
    permissions: {
      Permission.gererUtilisateurs,
      Permission.administrerPlateforme,
      Permission.administrerScolarite,
    },
  ),
];

/// Les entrées visibles pour ce profil, dans l'ordre de déclaration.
///
/// [divisionInstruit] dit si la division où le compte est rattaché instruit
/// des élèves, et la colonne s'en déduit — chacun n'ouvre que des écrans qui
/// ont quelque chose à lui montrer.
///
/// Celui qui commande la Division de Commandement et Logistique ne tient que
/// du personnel : ni l'instruction, ni la scolarité ne lui ouvriraient autre
/// chose que des listes vides, `divisionsDuBureau` écartant déjà sa division
/// de leurs filtres. Celui qui commande une division qui instruit est dans le
/// cas inverse : le personnel de l'école n'est pas le sien, et la RLS le lui
/// refuserait de toute façon.
///
/// ⚠ LAISSÉ NUL, LE PERSONNEL EST RETIRÉ — ET LUI SEUL. Partout ailleurs
/// l'ignorance ouvre : la liste des divisions n'est peut-être pas encore
/// lue, et masquer une rubrique à quelqu'un qui y a droit se signale tout
/// seul, il se plaint. Les ressources humaines sont l'exception, demandée le
/// 20/12/2026 : le registre du personnel de l'école n'est ouvert qu'à
/// l'administrateur et au bureau RH. Un commandant de promotion dont le
/// compte ne porte pas de division voyait l'entrée, faute de pouvoir dire
/// qu'il n'y avait pas droit.
///
/// Ce que cela coûte : le bureau RH ne voit pas sa propre rubrique pendant
/// le court instant où les divisions se chargent. Elle paraît ensuite
/// d'elle-même. C'est le bon sens du compromis — une rubrique qui tarde
/// d'une seconde contre un registre de personnel ouvert à qui n'en répond
/// pas.
List<ElementNav> elementsPour(Profil profil, {bool? divisionInstruit}) {
  final ouvertes = elementsNav.where((e) => e.ouvertA(profil)).toList();

  // Celui qui administre l'école voit toutes les divisions, quelle que soit
  // celle où son compte est rattaché : la règle ne vise que le commandant
  // borné à la sienne.
  final borneASaDivision =
      !profil.peut(Permission.administrerScolarite) &&
      !profil.peut(Permission.administrerPlateforme);
  if (!borneASaDivision) return ouvertes;

  return switch (divisionInstruit) {
    false =>
      ouvertes
          .where(
            (e) =>
                e.section != SectionNav.instruction &&
                e.section != SectionNav.scolarite,
          )
          .toList(),
    // Il commande une division qui instruit : le personnel de l'école n'est
    // pas le sien.
    true => ouvertes.where((e) => e.section != SectionNav.personnel).toList(),
    // On ne sait pas. Pour le personnel, et pour lui seul, on ferme.
    null => ouvertes.where((e) => e.section != SectionNav.personnel).toList(),
  };
}

/// Les sections qu'un profil voit, dans l'ordre où ses entrées se présentent.
///
/// La barre ne les écrit pas : elle est une colonne d'icônes et de noms, pas
/// un organigramme — on a essayé d'y poser des intertitres, et ils hachaient
/// la lecture plus qu'ils n'éclairaient. La section reste la vérité de
/// rangement du menu, et se vérifie ici plutôt qu'à l'œil.
List<SectionNav> sectionsVues(List<ElementNav> entrees) {
  final vues = <SectionNav>[];
  for (final element in entrees) {
    if (!vues.contains(element.section)) vues.add(element.section);
  }
  return vues;
}

/// L'entrée que la barre allume pour une adresse donnée.
///
/// Deux entrées peuvent préfixer la même adresse : « Scolarité » tient
/// `/scolarite`, « Santé » tient `/scolarite/sante`. Un simple `startsWith`
/// les allumait toutes les deux, et l'on cliquait sur Santé en voyant
/// Scolarité s'allumer avec.
///
/// On retient donc **la plus longue qui corresponde**, et seulement sur une
/// frontière de segment : `/scolarite` ne doit rien allumer pour une adresse
/// `/scolarites`, qui est un autre mot.
///
/// Rend le chemin de l'entrée retenue, ou `null` si l'adresse ne relève
/// d'aucune — une sous-route dont l'entrée est masquée pour ce profil, par
/// exemple.
String? cheminActif(String location, Iterable<String> chemins) {
  String? retenu;
  for (final chemin in chemins) {
    final correspond = chemin == '/'
        ? location == '/'
        : location == chemin || location.startsWith('$chemin/');
    if (!correspond) continue;
    if (retenu == null || chemin.length > retenu.length) retenu = chemin;
  }
  return retenu;
}
