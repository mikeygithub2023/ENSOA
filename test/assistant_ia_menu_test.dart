// L'assistant quitte l'« Administration » pour le menu — sans ouvrir une
// porte à personne.
//
// Il était le quatrième onglet d'une rubrique où l'on entre pour ouvrir un
// compte : il n'y était vu de personne. Le déplacer est un geste d'ergonomie,
// et c'est précisément pourquoi il demande des épreuves : un écran rangé
// ailleurs est l'occasion classique de perdre, ou d'élargir, la règle qui
// l'ouvrait.
//
// Ce que l'on vérifie donc :
//
//  - l'entrée existe, se lit, et se tient en haut de la colonne ;
//  - **elle s'ouvre aux mêmes comptes qu'avant, exactement** — on redit ici la
//    condition que portait l'onglet et l'on compare les deux listes, poste par
//    poste, au lieu de relire deux ensembles de permissions à l'œil ;
//  - l'onglet a bien disparu de l'administration : l'assistant doit être à un
//    seul endroit, sans quoi la règle se dédoublerait et dériverait ;
//  - l'entrée s'allume pour sa seule adresse.
//
// Rappel de ce que ces épreuves ne couvrent pas, et n'ont pas à couvrir : ce
// n'est pas le menu qui borne l'assistant. La fonction serveur `assistant-ia`
// relit le rôle de l'appelant et ne rassemble que la scolarité pour
// l'administrateur de l'école, que le soutien technique pour son chef. Un
// compte qui taperait l'adresse à la main obtiendrait son refus du serveur.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:sig_ensoa/core/roles.dart';
import 'package:sig_ensoa/features/administration/administration_screen.dart';
import 'package:sig_ensoa/features/administration/providers/comptes_providers.dart';
import 'package:sig_ensoa/features/administration/providers/profils_personnalises_providers.dart';
import 'package:sig_ensoa/features/auth/providers/auth_providers.dart';
import 'package:sig_ensoa/features/shell/app_shell.dart';
import 'package:sig_ensoa/features/shell/nav_items.dart';
import 'package:sig_ensoa/models/profil.dart';
import 'package:sig_ensoa/models/profil_personnalise.dart';
import 'package:sig_ensoa/modules/logistique/data/models/notification_item.dart';
import 'package:sig_ensoa/modules/logistique/data/repositories/misc_providers.dart';
import 'package:sig_ensoa/modules/scolarite/models/division.dart';

const _chemin = '/assistant';

Profil _profil({RoleScolarite? scolarite, RoleLogistique? logistique}) => Profil(
  id: 'p1',
  nom: 'DJAMA',
  prenom: 'Yannick',
  roleScolarite: scolarite,
  roleLogistique: logistique,
);

/// La condition que portait l'onglet de l'administration, recopiée telle
/// quelle. C'est la référence : si le menu s'en écarte, l'épreuve le dit.
bool _ancienneRegle(Profil profil) =>
    profil.peut(Permission.administrerScolarite) ||
    profil.peut(Permission.administrerPlateforme);

bool _voitLEntree(Profil profil) =>
    elementsPour(profil).any((e) => e.chemin == _chemin);

class _SansNotification extends NotificationsNotifier {
  @override
  Future<void> refresh() async {}

  @override
  List<AppNotification> build() => const [];
}

Future<void> _ouvrirLaBarre(WidgetTester tester, String location) async {
  tester.view.physicalSize = const Size(1600, 1400);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        notificationsProvider.overrideWith(_SansNotification.new),
        profilCourantProvider.overrideWith(
          (ref) async => _profil(logistique: RoleLogistique.administrateur),
        ),
      ],
      child: MaterialApp(
        home: AppShell(location: location, child: const SizedBox.shrink()),
      ),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(seconds: 1));
}

Future<void> _ouvrirLAdministration(WidgetTester tester, Profil moi) async {
  tester.view.physicalSize = const Size(1600, 1400);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        profilCourantProvider.overrideWith((ref) async => moi),
        comptesProvider.overrideWith((ref) async => <Profil>[]),
        divisionsProvider.overrideWith((ref) async => <Division>[]),
        profilsPersonnalisesProvider.overrideWith(
          (ref) async => <ProfilPersonnalise>[],
        ),
      ],
      child: const MaterialApp(home: Scaffold(body: AdministrationScreen())),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 100));
}

void main() {
  group("l'entrée du menu", () {
    ElementNav entree() => elementsNav.firstWhere((e) => e.chemin == _chemin);

    test('existe et porte son nom', () {
      expect(entree().libelle, 'Assistant IA');
      expect(entree().section, SectionNav.commun);
    });

    // L'objet du déplacement : qu'on la voie. Elle se tient donc avec le
    // tableau de bord et les notifications, en haut, et non en bas du menu où
    // l'on ne descend pas.
    test('se tient juste après les notifications', () {
      final chemins = elementsNav.map((e) => e.chemin).toList();
      expect(chemins.indexOf(_chemin), chemins.indexOf('/notifications') + 1);
      expect(chemins.indexOf(_chemin), lessThan(3));
    });

    testWidgets('se lit dans le menu de qui administre', (tester) async {
      await _ouvrirLaBarre(tester, '/');
      expect(find.text('Assistant IA'), findsOneWidget);
    });

    // Le défaut qu'on a déjà connu ailleurs : deux entrées allumées à la
    // fois, ou la bonne qui reste éteinte.
    test("s'allume pour son adresse, et pour elle seule", () {
      final tous = elementsNav.map((e) => e.chemin).toList();
      expect(cheminActif(_chemin, tous), _chemin);
      expect(cheminActif('/administration', tous), '/administration');
    });
  });

  group("les comptes qui l'ouvrent, poste par poste", () {
    // Tous les postes de l'école, et non un échantillon : c'est la seule
    // façon qu'un rôle ajouté demain ne glisse pas à travers l'épreuve.
    test("le menu dit exactement ce que disait l'onglet", () {
      final ecarts = <String>[];
      for (final role in RoleScolarite.values) {
        final profil = _profil(scolarite: role);
        if (_voitLEntree(profil) != _ancienneRegle(profil)) {
          ecarts.add('scolarité ${role.name}');
        }
      }
      for (final role in RoleLogistique.values) {
        final profil = _profil(logistique: role);
        if (_voitLEntree(profil) != _ancienneRegle(profil)) {
          ecarts.add('soutien technique ${role.name}');
        }
      }
      expect(
        ecarts,
        isEmpty,
        reason:
            "ces postes ne voient pas l'assistant comme ils le voyaient sur "
            "l'onglet : $ecarts",
      );
    });

    test("l'administrateur de l'école et celui de la plateforme le voient", () {
      expect(_voitLEntree(_profil(scolarite: RoleScolarite.admin)), isTrue);
      expect(
        _voitLEntree(_profil(logistique: RoleLogistique.administrateur)),
        isTrue,
      );
    });

    // Et surtout : personne de plus. L'assistant lit l'école entière ; une
    // entrée de menu plus accueillante que l'onglet qu'elle remplace serait
    // le défaut à ne pas commettre.
    test('un instructeur, un médecin, un élève ne le voient pas', () {
      for (final role in [
        RoleScolarite.chefDivision,
        RoleScolarite.commandantPromotion,
        RoleScolarite.commandantBrigade,
        RoleScolarite.medecin,
        RoleScolarite.eleveStagiaire,
      ]) {
        expect(
          _voitLEntree(_profil(scolarite: role)),
          isFalse,
          reason: "${role.name} ne doit pas voir l'assistant",
        );
      }
    });

    // Le chef du Soutien Technique est le cas qu'on n'a pas touché : la
    // fonction serveur l'accepte, le menu ne le lui propose pas — c'était
    // déjà vrai de l'onglet. On l'écrit pour que ce soit une décision et non
    // un oubli ; l'ouvrir serait un élargissement, et demande un accord.
    test('le chef du Soutien Technique ne le voit pas, comme avant', () {
      expect(
        _voitLEntree(_profil(logistique: RoleLogistique.chefSoutienTechnique)),
        isFalse,
      );
    });
  });

  group("l'administration ne le porte plus", () {
    testWidgets("l'onglet « Assistant » a disparu", (tester) async {
      await _ouvrirLAdministration(
        tester,
        _profil(logistique: RoleLogistique.administrateur),
      );
      expect(find.text('Assistant'), findsNothing);
    });

    // Ce qui reste doit rester : l'épreuve au-dessus passerait aussi si
    // l'écran s'était cassé et n'affichait plus rien.
    testWidgets('les autres onglets sont intacts', (tester) async {
      await _ouvrirLAdministration(
        tester,
        _profil(
          scolarite: RoleScolarite.admin,
          logistique: RoleLogistique.administrateur,
        ),
      );
      expect(find.text('Comptes du personnel'), findsOneWidget);
      expect(find.text('Services'), findsOneWidget);
      expect(find.text('Espaces élèves'), findsOneWidget);
    });
  });
}
