// Le poste « Division de Commandement et Logistique ».
//
// La base ne connaît qu'un rôle `chef_division`, et soixante-dix-neuf règles
// d'accès le nomment : en créer un second aurait voulu dire les rouvrir
// toutes. Ce poste pose donc exactement les mêmes rôles qu'un commandant de
// division — ce qui le distingue est sa division, qui n'instruit personne.
//
// Ce qu'on garde sous contrôle ici : que les deux postes se séparent par la
// division et non par les droits, que le doute rende le poste ordinaire, et
// que le serveur continue de recevoir le seul nom qu'il connaisse — sans
// quoi la fonction de création devrait être redéployée.
import 'package:flutter_test/flutter_test.dart';

import 'package:sig_ensoa/core/postes.dart';
import 'package:sig_ensoa/core/roles.dart';
import 'package:sig_ensoa/features/administration/regroupement_comptes.dart';
import 'package:sig_ensoa/models/profil.dart';
import 'package:sig_ensoa/modules/scolarite/models/division.dart';

const _dcl = Division(
  id: 'd-dcl',
  code: codeDivisionCommandement,
  nom: 'Commandement et Logistique',
);
const _dfi = Division(id: 'd-dfi', code: 'formation_initiale', nom: 'DFI');
const _toutes = [_dcl, _dfi];

Profil _commandant(String id, String? divisionId) => Profil(
  id: id,
  nom: 'KOUAME',
  prenom: 'Jean Eudes',
  roleScolarite: RoleScolarite.chefDivision,
  divisionId: divisionId,
);

void main() {
  group('le poste et ses droits', () {
    test('il porte exactement les rôles du commandant de division', () {
      expect(
        Poste.ressourcesHumaines.roleScolarite,
        RoleScolarite.chefDivision,
      );
      expect(Poste.ressourcesHumaines.roleLogistique, isNull);
    });

    // C'est tout l'intérêt : aucun droit nouveau, donc aucune politique à
    // rouvrir côté base.
    test('il ne donne pas un droit de plus', () {
      expect(
        Poste.ressourcesHumaines.permissions,
        Poste.chefDivision.permissions,
      );
    });

    test('il se nomme par son métier, non par son unité', () {
      // Renommé le 20/12/2026. « Division de Commandement et Logistique »
      // désignait l'unité et ne disait pas à l'administrateur ce que le
      // compte allait pouvoir faire. La division, elle, garde son nom.
      expect(Poste.ressourcesHumaines.libelle, 'Ressources humaines');
    });

    test("l'administrateur peut l'ouvrir, le chef du soutien non", () {
      expect(
        postesCreables[Poste.administrateur],
        contains(Poste.ressourcesHumaines),
      );
      expect(
        postesCreables[Poste.chefSoutienTechnique],
        isNot(contains(Poste.ressourcesHumaines)),
      );
    });

    test('le titre proposé reste « Chef du bureau RH »', () {
      expect(
        titreDUsage(Poste.ressourcesHumaines),
        'Chef du bureau RH',
      );
    });
  });

  group('deux postes, un seul couple de rôles', () {
    test("la division qui n'instruit pas désigne celui de la DCL", () {
      expect(
        posteDepuisRoles(
          RoleScolarite.chefDivision,
          null,
          divisionInstruit: false,
        ),
        Poste.ressourcesHumaines,
      );
    });

    test('une division qui instruit désigne le commandant de division', () {
      expect(
        posteDepuisRoles(
          RoleScolarite.chefDivision,
          null,
          divisionInstruit: true,
        ),
        Poste.chefDivision,
      );
    });

    // Le doute rend le poste le plus courant : mieux vaut un libellé banal
    // qu'un poste inventé sur une liste pas encore lue.
    test('tant qu’on ne sait pas, c’est le poste ordinaire', () {
      expect(
        posteDepuisRoles(RoleScolarite.chefDivision, null),
        Poste.chefDivision,
      );
    });

    test('les autres postes ne bougent pas, quelle que soit la division', () {
      for (final instruit in <bool?>[true, false, null]) {
        expect(
          posteDepuisRoles(
            RoleScolarite.admin,
            RoleLogistique.administrateur,
            divisionInstruit: instruit,
          ),
          Poste.administrateur,
        );
        expect(
          posteDepuisRoles(
            RoleScolarite.medecin,
            RoleLogistique.sante,
            divisionInstruit: instruit,
          ),
          Poste.infirmerie,
        );
      }
    });
  });

  group('le nom que reçoit le serveur', () {
    // La fonction de création ne pose que des rôles, et ils sont les mêmes :
    // elle n'a pas à connaître ce poste, ni à être redéployée.
    test('la DCL se présente au serveur en commandant de division', () {
      expect(Poste.ressourcesHumaines.nomServeur, 'chef_division');
      expect(Poste.chefDivision.nomServeur, 'chef_division');
    });

    test('les autres postes gardent leur nom en serpent', () {
      expect(Poste.chefSoutienTechnique.nomServeur, 'chef_soutien_technique');
      expect(Poste.commandantPromotion.nomServeur, 'commandant_promotion');
      expect(Poste.administrateur.nomServeur, 'administrateur');
      expect(Poste.profilPersonnalise.nomServeur, 'profil_personnalise');
    });
  });

  group('la division de commandement se retrouve seule', () {
    test('on la reconnaît à son code', () {
      expect(divisionDeCommandement(_toutes)?.id, 'd-dcl');
    });

    test('rien à rendre si elle manque, ou si la liste n’est pas lue', () {
      expect(divisionDeCommandement(const [_dfi]), isNull);
      expect(divisionDeCommandement(null), isNull);
    });
  });

  group('les comptes rangés par cellule', () {
    test('celui de la DCL a sa propre cellule', () {
      final groupes = regrouperComptes(
        [_commandant('c-1', 'd-dcl')],
        const {},
        divisions: _toutes,
      );
      expect(groupes.single.$1, 'Ressources humaines');
    });

    test('celui d’une division qui instruit reste commandant de division', () {
      final groupes = regrouperComptes(
        [_commandant('c-2', 'd-dfi')],
        const {},
        divisions: _toutes,
      );
      expect(groupes.single.$1, 'Commandants de division');
    });

    // Sans les divisions, on ne peut pas les séparer : ils se rangent
    // ensemble, ce qu'ils sont de toute façon tous les deux.
    test('sans les divisions, ils se rangent ensemble', () {
      final groupes = regrouperComptes([
        _commandant('c-1', 'd-dcl'),
        _commandant('c-2', 'd-dfi'),
      ], const {});
      expect(groupes.single.$1, 'Commandants de division');
      expect(groupes.single.$2, hasLength(2));
    });

    test('le poste d’un compte se lit de ses rôles et de sa division', () {
      expect(
        posteDuCompte(_commandant('c-1', 'd-dcl'), _toutes),
        Poste.ressourcesHumaines,
      );
      expect(
        posteDuCompte(_commandant('c-2', 'd-dfi'), _toutes),
        Poste.chefDivision,
      );
      expect(
        posteDuCompte(_commandant('c-3', null), _toutes),
        Poste.chefDivision,
      );
    });
  });
}
