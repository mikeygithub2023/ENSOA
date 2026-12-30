/// Passerelle entre les écrans repris de la scolarité et le socle commun.
///
/// Comme pour le soutien technique : ces écrans ont été écrits contre un
/// `Profile` à rôle unique et un `currentProfileProvider`. On leur redonne la
/// même forme, alimentée par le profil unifié, plutôt que de retoucher cent
/// quarante fichiers — chaque retouche étant une occasion de casser une règle
/// d'accès. La dette tient en un fichier.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sig_ensoa/core/roles.dart';
import 'package:sig_ensoa/features/auth/providers/auth_providers.dart';
import 'package:sig_ensoa/models/profil.dart';

/// Le rôle « scolarité » sous son ancien nom.
typedef AppRole = RoleScolarite;

extension AppRoleCompat on RoleScolarite {
  String get label => libelle;
  String get dbValue => valeurDb;
}

/// Un rôle inconnu retombe sur celui qui n'ouvre rien.
///
/// Le repli a déjà été faux deux fois, dans les deux sens, et c'est pourquoi
/// ce commentaire est long :
///
///  - Il retombait d'abord sur `instructeur`, qui donnait alors l'accès aux
///    fiches des élèves. La RLS l'aurait refusé, mais l'écran se serait
///    ouvert.
///  - Il est passé sur `eleveStagiaire`, qu'on croyait le plus fermé. Il ne
///    l'était pas : il porte `suivreCours` et `voirSonEspaceEleve`. Et comme
///    `instructeur` — la valeur PAR DÉFAUT de `socle.profiles` — manquait à
///    l'énumération, **tout compte resté sur cette valeur était lu comme un
///    élève**. Dix cadres de l'école en portaient les permissions, et l'écran
///    des espaces élèves proposait de les effacer. Constaté le 2026-12-01.
///
/// `instructeur` est désormais déclaré, et sa table de permissions est vide.
/// Le repli y mène donc, et il est enfin ce qu'il prétendait être : un rôle
/// qu'on ne sait pas lire n'ouvre rien. `test/roles_repli_test.dart` le tient.
AppRole appRoleFromString(String? valeur) =>
    roleScolariteDepuisDb(valeur) ?? RoleScolarite.instructeur;

/// Le profil tel que le connaissent les écrans de la scolarité : un rôle,
/// une division, éventuellement une promotion.
class Profile {
  const Profile({
    required this.id,
    required this.nom,
    required this.prenom,
    required this.role,
    this.grade,
    this.divisionId,
    this.promotionId,
    this.doitChangerMotDePasse = false,
  });

  final String id;
  final String nom;
  final String prenom;
  final AppRole role;
  final String? grade;
  final String? divisionId;

  /// La promotion que commande un Commandant de Brigade — elle borne ce
  /// qu'il voit et note. Nulle pour tous les autres.
  final String? promotionId;

  final bool doitChangerMotDePasse;

  String get nomComplet => '$prenom $nom'.trim();

  /// L'identité telle qu'on désigne un militaire : le grade, puis le nom.
  String get identiteComplete => grade == null || grade!.trim().isEmpty
      ? nomComplet
      : '${grade!.trim()} $nomComplet';

  factory Profile.fromJson(Map<String, dynamic> json) => Profile(
    id: json['id'] as String,
    nom: json['nom'] as String? ?? '',
    prenom: json['prenom'] as String? ?? '',
    role: appRoleFromString(json['role'] as String?),
    grade: json['grade'] as String?,
    divisionId: json['division_id'] as String?,
    promotionId: json['promotion_id'] as String?,
    doitChangerMotDePasse: json['doit_changer_mot_de_passe'] as bool? ?? false,
  );

  /// Depuis le profil unifié. Un agent sans rôle de scolarité n'a rien à
  /// faire dans ces écrans — la navigation les lui masque et la RLS
  /// refuserait ses requêtes — mais le type, lui, exige un rôle : on prend
  /// le moins ouvert.
  factory Profile.depuisProfil(Profil p) => Profile(
    id: p.id,
    nom: p.nom,
    prenom: p.prenom,
    // Un compte qui ne relève pas de la scolarité — un armurier, un
    // soutier — n'y a aucun rôle. Lui en prêter un ouvrirait des écrans qui
    // ne le regardent pas.
    role: p.roleScolarite ?? RoleScolarite.eleveStagiaire,
    grade: p.grade,
    divisionId: p.divisionId,
    promotionId: p.promotionId,
    doitChangerMotDePasse: p.doitChangerMotDePasse,
  );
}

/// Le `currentProfileProvider` d'origine, adossé au profil unifié.
final currentProfileProvider = FutureProvider<Profile?>((ref) async {
  final profil = await ref.watch(profilCourantProvider.future);
  return profil == null ? null : Profile.depuisProfil(profil);
});
