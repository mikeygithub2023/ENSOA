// Le repli des rôles, et ce qu'il ouvre.
//
// POURQUOI CES ÉPREUVES EXISTENT. Le 2026-12-01, l'écran Administration ›
// Espaces élèves affichait dix « comptes élèves sans fiche ». Les noms
// étaient ceux de cadres : Adjudant ABBAS, CNE BENIE, Capitaine Narcisse TIA,
// LTN TRAORE. Le bouton proposait de les fermer.
//
// La cause : `socle.app_role` compte SEPT valeurs, `_valeursScolarite` n'en
// connaissait que SIX. `instructeur` manquait — or c'est la valeur PAR DÉFAUT
// de `socle.profiles`, posée par le déclencheur `handle_new_user` à chaque
// création de compte. Et `appRoleFromString` faisait retomber tout rôle non
// reconnu sur `eleveStagiaire`.
//
// Donc : tout compte resté sur la valeur par défaut était lu comme un élève.
// Il en portait les permissions — `suivreCours`, `voirSonEspaceEleve` — et
// paraissait être un compte élève orphelin, puisqu'aucune fiche d'apprenant
// ne lui était rattachée.
//
// Le repli avait déjà été faux dans l'autre sens : il menait à `instructeur`,
// qui ouvrait alors les fiches des élèves. On l'a corrigé vers
// `eleveStagiaire` en le croyant « le plus fermé de tous ». Il ne l'était
// pas. **Deux erreurs successives sur la même ligne, en sens contraires :
// c'est ce qui justifie d'éprouver ce repli plutôt que de le relire.**
//
// CE QUE CES ÉPREUVES NE SONT PAS. Une barrière de sécurité. La vraie
// frontière est la RLS, côté serveur, et elle n'a jamais laissé un
// instructeur lire la fiche d'un élève. Ce qui se jouait ici est l'écran :
// ce qui s'ouvre, ce qui s'affiche, et ce qu'un administrateur croit voir
// quand on lui propose d'effacer dix comptes.

import 'package:flutter_test/flutter_test.dart';

import 'package:sig_ensoa/core/roles.dart';
import 'package:sig_ensoa/modules/scolarite/compat.dart';

void main() {
  group('l’énumération reflète la base', () {
    // Les sept valeurs de `socle.app_role`, relevées dans les migrations.
    // Si la base en gagne une, cette liste doit la gagner aussi — et
    // l'épreuve suivante dira que l'application ne sait pas la lire.
    const valeursEnBase = {
      'admin',
      'chef_division',
      'commandant_promotion',
      'commandant_brigade',
      'eleve_stagiaire',
      'medecin',
      'instructeur',
    };

    test('chaque valeur de socle.app_role est reconnue', () {
      for (final valeur in valeursEnBase) {
        expect(
          roleScolariteDepuisDb(valeur),
          isNotNull,
          reason:
              '« $valeur » existe dans socle.app_role mais pas dans '
              '_valeursScolarite. Les comptes qui la portent tomberont dans '
              'le repli, et prendront les droits d’un autre poste sans que '
              'rien ne le signale.',
        );
      }
    });

    test('et aucune de plus', () {
      for (final role in RoleScolarite.values) {
        expect(
          valeursEnBase,
          contains(role.valeurDb),
          reason:
              '« ${role.valeurDb} » est déclaré dans l’application mais '
              'n’existe pas dans socle.app_role : la base refuserait de '
              'l’enregistrer.',
        );
      }
    });
  });

  group('le repli n’ouvre rien', () {
    test('un rôle inconnu ne donne aucune permission', () {
      final role = appRoleFromString('un_poste_invente_plus_tard');
      expect(permissionsDe(scolarite: role), isEmpty);
    });

    test('un rôle nul non plus', () {
      expect(permissionsDe(scolarite: appRoleFromString(null)), isEmpty);
    });

    // L'épreuve qui dit le défaut du 2026-12-01, dans ses propres termes.
    test('un rôle inconnu n’ouvre PAS l’espace élève', () {
      final droits = permissionsDe(
        scolarite: appRoleFromString('un_poste_invente_plus_tard'),
      );
      expect(droits, isNot(contains(Permission.voirSonEspaceEleve)));
      expect(droits, isNot(contains(Permission.suivreCours)));
    });
  });

  group('instructeur', () {
    test('est lu comme lui-même, et non comme un élève', () {
      expect(roleScolariteDepuisDb('instructeur'), RoleScolarite.instructeur);
      expect(
        appRoleFromString('instructeur'),
        isNot(RoleScolarite.eleveStagiaire),
        reason:
            'C’est exactement le défaut du 2026-12-01 : dix cadres lus comme '
            'des élèves, et proposés à l’effacement comme comptes orphelins.',
      );
    });

    test('n’ouvre rien — ni l’espace élève, ni autre chose', () {
      final droits = permissionsDe(scolarite: RoleScolarite.instructeur);
      expect(
        droits,
        isEmpty,
        reason:
            'Un compte resté sur la valeur par défaut n’a reçu aucun poste. '
            'Lui ouvrir quoi que ce soit serait décider à sa place.',
      );
    });

    // La garde. Un instructeur qui tient aussi l'armurerie garde ses droits
    // de logistique : c'est le rôle de scolarité qui est vide, pas le compte.
    test('mais il n’efface pas le second rôle d’un profil', () {
      final droits = permissionsDe(
        scolarite: RoleScolarite.instructeur,
        logistique: RoleLogistique.armurerie,
      );
      expect(droits, isNotEmpty);
    });
  });

  // La garde de l'ensemble : si `eleveStagiaire` perdait ces permissions, les
  // épreuves ci-dessus passeraient au vert sans rien prouver.
  test('l’élève, lui, garde bien son espace', () {
    final droits = permissionsDe(scolarite: RoleScolarite.eleveStagiaire);
    expect(droits, contains(Permission.voirSonEspaceEleve));
    expect(droits, contains(Permission.suivreCours));
  });
}
