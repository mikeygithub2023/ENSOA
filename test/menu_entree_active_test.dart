// Quelle entrée de la barre s'allume.
//
// Ce test est né d'un défaut visible à l'œil : on cliquait sur « Santé » et
// « Scolarité » s'allumait avec, parce que `/scolarite/sante` commence par
// `/scolarite`. La barre allumait toute entrée qui préfixait l'adresse ; il
// y en avait deux.
//
// La règle tenue ici : la plus longue correspondance, et seulement sur une
// frontière de segment.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:sig_ensoa/core/roles.dart';
import 'package:sig_ensoa/features/auth/providers/auth_providers.dart';
import 'package:sig_ensoa/features/shell/app_shell.dart';
import 'package:sig_ensoa/features/shell/nav_items.dart';
import 'package:sig_ensoa/models/profil.dart';
import 'package:sig_ensoa/modules/logistique/data/models/notification_item.dart';
import 'package:sig_ensoa/modules/logistique/data/repositories/misc_providers.dart';

class _SansNotification extends NotificationsNotifier {
  @override
  Future<void> refresh() async {}

  @override
  List<AppNotification> build() => const [];
}

/// Ouvre la barre sur une adresse, en grand écran pour que les noms s'y
/// lisent — c'est le nom en clair qui dit l'entrée allumée.
Future<void> _ouvrirLaBarre(WidgetTester tester, String location) async {
  tester.view.physicalSize = const Size(1600, 1200);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        notificationsProvider.overrideWith(_SansNotification.new),
        profilCourantProvider.overrideWith((ref) async => _commandantEcole),
      ],
      child: MaterialApp(
        home: AppShell(location: location, child: const SizedBox.shrink()),
      ),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(seconds: 1));
}

/// Une entrée allumée s'écrit en clair sur sa pilule foncée.
bool _allumee(WidgetTester tester, String libelle) =>
    tester.widget<Text>(find.text(libelle)).style?.color == Colors.white;

/// Les chemins de la barre, dans l'ordre où elle les présente.
List<String> _chemins(Profil profil) =>
    elementsPour(profil).map((e) => e.chemin).toList();

final _commandantEcole = Profil(
  id: 'p1',
  nom: 'DJAMA',
  prenom: 'Yannick',
  roleLogistique: RoleLogistique.administrateur,
);

void main() {
  group('une seule entrée s’allume', () {
    final barre = _chemins(_commandantEcole);

    test('la santé n’allume pas la scolarité', () {
      expect(cheminActif('/scolarite/sante', barre), '/scolarite/sante');
    });

    test('la scolarité s’allume pour elle-même', () {
      expect(cheminActif('/scolarite', barre), '/scolarite');
    });

    // La fiche d'un élève n'a pas d'entrée à elle : elle relève de la
    // rubrique la plus proche qui soit ouverte à ce compte.
    test('une sous-route relève de son entrée', () {
      expect(
        cheminActif('/scolarite/apprenants/e-9', barre),
        anyOf('/scolarite', '/scolarite/apprenants'),
      );
    });

    test('le tableau de bord ne s’allume que pour lui-même', () {
      expect(cheminActif('/', barre), '/');
      expect(cheminActif('/notifications', barre), '/notifications');
    });

    test('le journal d’audit garde la sienne', () {
      expect(cheminActif('/audit', [...barre, '/audit']), '/audit');
    });
  });

  group('la correspondance s’arrête à la frontière de segment', () {
    test('un mot plus long n’est pas la même rubrique', () {
      expect(cheminActif('/scolarites', ['/scolarite']), isNull);
      expect(cheminActif('/auditeurs', ['/audit']), isNull);
    });

    test('une adresse hors barre n’allume rien', () {
      expect(cheminActif('/login', ['/scolarite', '/audit']), isNull);
    });
  });

  // La preuve par la barre elle-même : c'est là que le défaut se voyait.
  testWidgets('en ouvrant la santé, la scolarité reste éteinte', (
    tester,
  ) async {
    await _ouvrirLaBarre(tester, '/scolarite/sante');
    expect(_allumee(tester, 'Santé'), isTrue);
    expect(
      _allumee(tester, 'Scolarité'),
      isFalse,
      reason: '/scolarite/sante ne relève pas de la rubrique Scolarité',
    );
  });

  testWidgets('en ouvrant la scolarité, la santé reste éteinte', (
    tester,
  ) async {
    await _ouvrirLaBarre(tester, '/scolarite');
    expect(_allumee(tester, 'Scolarité'), isTrue);
    expect(_allumee(tester, 'Santé'), isFalse);
  });

  // Le défaut tenait à une collision de préfixes entre deux entrées
  // déclarées. On vérifie qu'aucune autre ne dort dans le menu sans être
  // couverte par la règle : chaque entrée doit s'allumer pour son propre
  // chemin, et pour elle seule.
  test('chaque entrée du menu s’allume pour son propre chemin', () {
    final tous = elementsNav.map((e) => e.chemin).toList();
    for (final chemin in tous) {
      expect(
        cheminActif(chemin, tous),
        chemin,
        reason: '« $chemin » doit allumer sa propre entrée, pas une autre',
      );
    }
  });
}
