// Quitter l'épreuve ferme la copie — avec dix secondes de grâce.
//
// POURQUOI CES ÉPREUVES EXISTENT. Cette règle sanctionne un élève sans
// qu'aucun adulte n'intervienne. Chaque erreur a donc un coût direct et
// difficile à rattraper :
//
//  - fermer trop tôt punit un élève qui n'a rien fait — une notification,
//    une fausse manœuvre, un changement d'orientation du téléphone ;
//  - ne pas fermer du tout rend la mesure décorative : il suffirait de
//    sortir consulter son cours ;
//  - fermer sans que le serveur ait les réponses sanctionne l'élève ET lui
//    prend son travail, ce qui est le pire des trois.
//
// Rien de tout cela ne se verrait à la relecture : le cycle de vie d'une
// application ne se lit pas dans le code, il s'éprouve. C'est pour cela que
// chaque transition est jouée ici dans l'ordre exact où Android la produit.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:sig_ensoa/modules/scolarite/features/mon_espace/composer_devoir_screen.dart';
import 'package:sig_ensoa/modules/scolarite/features/mon_espace/data/espace_eleve_repository.dart';
import 'package:sig_ensoa/modules/scolarite/features/mon_espace/providers/espace_eleve_providers.dart';
import 'package:sig_ensoa/modules/scolarite/models/cours.dart';

Cours _devoir() => Cours(
  id: 'd1',
  divisionId: 'div',
  classeId: 'cl',
  type: TypeRessource.devoir,
  titre: 'Topographie — contrôle',
  createdAt: DateTime(2026, 12, 1),
);

const _questions = [
  QuestionSujet(
    id: 'q1',
    enonce: 'Que mesure un azimut ?',
    propositions: [
      PropositionSujet(id: 'p1', texte: 'Un angle'),
      PropositionSujet(id: 'p2', texte: 'Une distance'),
    ],
  ),
];

/// Ce que l'écran a envoyé au serveur, et comment.
class _Envoi {
  _Envoi(this.propositions, this.sortie);
  final List<String> propositions;
  final bool sortie;
}

class _Depot extends EspaceEleveRepository {
  final List<_Envoi> enregistrements = [];
  int fermetures = 0;
  List<String>? remises;

  @override
  Future<OuvertureDevoir> commencer(String devoirId) async =>
      OuvertureDevoir(demarreA: DateTime(2026, 12, 1, 8));

  @override
  Future<List<QuestionSujet>> sujet(String devoirId) async => _questions;

  @override
  Future<void> enregistrer(
    String devoirId,
    Iterable<String> propositions, {
    bool sortie = false,
  }) async {
    enregistrements.add(_Envoi(propositions.toList(), sortie));
  }

  @override
  Future<void> fermerSurSortie(String devoirId) async => fermetures++;

  @override
  Future<void> remettre(String devoirId, Iterable<String> propositions) async {
    remises = propositions.toList();
  }

  @override
  Future<List<MaComposition>> mesCompositions() async => const [];
}

Future<_Depot> _composer(WidgetTester tester) async {
  tester.view.physicalSize = const Size(1200, 2000);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);

  final depot = _Depot();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [espaceEleveRepositoryProvider.overrideWithValue(depot)],
      child: MaterialApp(
        home: Scaffold(body: ComposerDevoirScreen(devoir: _devoir())),
      ),
    ),
  );
  await tester.pump();
  await tester.pump();
  return depot;
}

/// La suite EXACTE qu'Android produit en passant à l'arrière-plan.
///
/// L'ordre n'est pas décoratif : `inactive` et `hidden` arrivent aussi pour
/// un volet de notifications entrouvert, qui ne fait pas sortir de
/// l'épreuve. Les jouer ici prouve que seul `paused` déclenche la sortie.
Future<void> _sortir(WidgetTester tester) async {
  tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
  tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
  tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
  await tester.pump();
}

Future<void> _revenir(WidgetTester tester) async {
  tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
  tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
  tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
  await tester.pump();
}

void main() {
  group('les dix secondes de grâce', () {
    testWidgets('revenir avant dix secondes ne ferme rien', (tester) async {
      final depot = await _composer(tester);

      await _sortir(tester);
      await tester.pump(const Duration(seconds: 5));
      await _revenir(tester);
      await tester.pump();

      expect(
        depot.fermetures,
        0,
        reason:
            'une notification ou une fausse manœuvre ne doit pas '
            'coûter une épreuve',
      );
      expect(find.text('Copie fermée'), findsNothing);
      expect(find.text('Que mesure un azimut ?'), findsOneWidget);
    });

    testWidgets('rester dehors plus de dix secondes ferme la copie', (
      tester,
    ) async {
      final depot = await _composer(tester);

      await _sortir(tester);
      await tester.pump(const Duration(seconds: 11));

      // La copie est close alors que l'élève est encore dehors : il n'a pas
      // besoin de revenir pour que la règle s'applique.
      expect(depot.fermetures, 1);

      // ⚠ L'ÉCRAN NE SE REPEINT QU'AU RETOUR, et ce n'est pas un défaut :
      // Flutter ne produit aucune image tant que l'application est en
      // arrière-plan. Vérifier le texte avant le retour ne prouverait rien.
      await _revenir(tester);
      await tester.pump();

      expect(find.text('Copie fermée'), findsOneWidget);
      expect(
        depot.fermetures,
        1,
        reason: 'revenir sur une copie déjà close ne doit pas la refermer',
      );
    });

    testWidgets('le volet de notifications ne ferme rien', (tester) async {
      final depot = await _composer(tester);

      // `inactive` seul : le volet entrouvert, une boîte système, une
      // rotation. L'élève n'a pas quitté l'épreuve.
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      await tester.pump(const Duration(seconds: 30));

      expect(depot.fermetures, 0);
      expect(find.text('Que mesure un azimut ?'), findsOneWidget);
    });
  });

  group('ce que le serveur reçoit', () {
    testWidgets('LA SORTIE MONTE LES RÉPONSES AVANT TOUT', (tester) async {
      final depot = await _composer(tester);
      await tester.tap(find.text('Un angle'));
      await tester.pump();

      await _sortir(tester);
      await tester.pump();

      expect(
        depot.enregistrements,
        isNotEmpty,
        reason:
            'fermer une copie dont le serveur ignore les réponses '
            'sanctionnerait l’élève ET lui prendrait son travail',
      );
      final dernier = depot.enregistrements.last;
      expect(dernier.sortie, isTrue);
      expect(dernier.propositions, ['p1']);
    });

    testWidgets('le retour à temps efface la marque de sortie', (tester) async {
      final depot = await _composer(tester);

      await _sortir(tester);
      await tester.pump(const Duration(seconds: 3));
      await _revenir(tester);
      await tester.pump();

      expect(depot.enregistrements.last.sortie, isFalse);
    });

    testWidgets('cocher une case sauvegarde après trois secondes', (
      tester,
    ) async {
      final depot = await _composer(tester);

      await tester.tap(find.text('Un angle'));
      await tester.pump(const Duration(seconds: 1));
      expect(
        depot.enregistrements,
        isEmpty,
        reason: 'un appel réseau par case cochée serait intenable',
      );

      await tester.pump(const Duration(seconds: 3));
      expect(depot.enregistrements.single.propositions, ['p1']);
      expect(depot.enregistrements.single.sortie, isFalse);
    });
  });

  group('ce que l’élève apprend', () {
    testWidgets('on lui dit pourquoi sa copie est fermée', (tester) async {
      await _composer(tester);

      await _sortir(tester);
      await tester.pump(const Duration(seconds: 11));
      await _revenir(tester);
      await tester.pump();

      expect(find.text('Copie fermée'), findsOneWidget);
      expect(find.textContaining('quitté l\'épreuve'), findsOneWidget);
      // Et la porte de sortie reste ouverte : il peut avoir été interrompu
      // malgré lui.
      expect(find.textContaining('signalez-le'), findsOneWidget);
      // Toujours aucune note, même ici.
      expect(find.textContaining('/20'), findsNothing);
    });

    testWidgets('après une remise, sortir ne ferme plus rien', (tester) async {
      final depot = await _composer(tester);

      await tester.tap(find.text('Remettre la copie'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Remettre'));
      await tester.pumpAndSettle();

      await _sortir(tester);
      await tester.pump(const Duration(seconds: 11));

      expect(depot.fermetures, 0);
      expect(find.text('Copie remise'), findsOneWidget);
    });
  });
}
