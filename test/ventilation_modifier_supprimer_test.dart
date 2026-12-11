// Une ventilation se corrige et s'annule.
//
// POURQUOI CES ÉPREUVES.
// Une ventilation était définitive : une quantité mal frappée, BA1 servie à
// la place de CA2, et le journal gardait sa ligne fausse avec le stock
// qu'elle avait déplacé. Le seul recours aurait été de ventiler en sens
// inverse, ce qui n'existe pas — la ventilation ne va que des Activités
// Ordinaires vers une affectation.
//
// CE QU'ELLES TIENNENT.
//   - les deux boutons sont là pour qui ventile, et absents pour qui consulte ;
//   - la boîte de correction arrive préremplie, verbe compris ;
//   - le disponible compte ce que la correction va rendre. Sans cette règle,
//     corriger 500 L en 600 L serait refusé dès que l'accueil est descendu
//     sous 600, alors que la soute tient la correction.
//   - l'annulation prévient quand la répartition servie n'a plus les litres.
//
// CE QU'ELLES NE TIENNENT PAS.
// L'enregistrement lui-même : correction comme annulation passent par une
// fonction de la base, qu'une épreuve ne peut pas appeler sans session
// Supabase. Les contrôles de solde et de droits vivent là-bas, et la
// migration les contrôle à l'exécution.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'package:sig_ensoa/core/roles.dart';
import 'package:sig_ensoa/features/auth/providers/auth_providers.dart';
import 'package:sig_ensoa/models/profil.dart';
import 'package:sig_ensoa/modules/logistique/data/models/carburant.dart';
import 'package:sig_ensoa/modules/logistique/data/repositories/fuel_providers.dart';
import 'package:sig_ensoa/modules/logistique/features/fuel/depotage_interne_form_dialog.dart';

/// La ventilation que ces épreuves corrigent : 500 L de gasoil partis de
/// l'accueil de BOUAKE vers BA1.
final _laVentilation = DepotageInterne(
  id: '7',
  date: DateTime(2026, 12, 8, 9, 30),
  souteId: '1',
  souteLibelle: 'BOUAKE',
  sourceLibelle: 'Activités Ordinaires',
  destinationLibelle: 'BA1',
  sourceStockId: '100',
  destinationStockId: '200',
  typeCarburant: 'Gasoil',
  quantite: 500,
  utilisateurId: 'u1',
  motif: 'Exercice de section',
);

class _Soutes extends SoutesNotifier {
  @override
  Future<void> refresh() async {}

  @override
  List<Soute> build() => const [
    Soute(id: '1', libelle: 'BOUAKE'),
    Soute(id: '2', libelle: 'ABIDJAN'),
  ];
}

class _Repartitions extends RepartitionsNotifier {
  @override
  Future<void> refresh() async {}

  @override
  List<Repartition> build() => const [
    Repartition(id: '10', libelle: 'Activités Ordinaires'),
    Repartition(id: '20', libelle: 'BA1'),
    Repartition(id: '30', libelle: 'CA2'),
  ];
}

/// Les lignes de stock de BOUAKE. L'accueil ne tient plus que 200 L : moins
/// que la ventilation à corriger, exprès.
class _Stocks extends SouteStocksNotifier {
  _Stocks(this.enBa1);

  /// Ce que BA1 détient encore du gasoil reçu.
  final int enBa1;

  @override
  Future<void> refresh() async {}

  @override
  List<SouteStock> build() => [
    SouteStock(
      id: '100',
      souteId: '1',
      typeStockId: '',
      repartitionId: '10',
      repartitionLibelle: 'Activités Ordinaires',
      qteGasoil: 200,
      qteSuper: 0,
      seuilNominal: 0,
      seuilCritique: 0,
    ),
    SouteStock(
      id: '200',
      souteId: '1',
      typeStockId: '',
      repartitionId: '20',
      repartitionLibelle: 'BA1',
      qteGasoil: enBa1,
      qteSuper: 0,
      seuilNominal: 0,
      seuilCritique: 0,
    ),
  ];
}

class _Ventilations extends DepotagesInternesNotifier {
  @override
  Future<void> refresh() async {}

  @override
  List<DepotageInterne> build() => [_laVentilation];
}

/// Le journal des ventilations, tel que le voit le rôle indiqué.
Future<void> _ouvrirLeJournal(
  WidgetTester tester, {
  RoleLogistique role = RoleLogistique.soutienPetrolier,
  int enBa1 = 500,
}) async {
  tester.view.physicalSize = const Size(1200, 900);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        soutesProvider.overrideWith(_Soutes.new),
        repartitionsProvider.overrideWith(_Repartitions.new),
        souteStocksProvider.overrideWith(() => _Stocks(enBa1)),
        depotagesInternesProvider.overrideWith(_Ventilations.new),
        profilCourantProvider.overrideWith(
          (ref) async => Profil(
            id: 'p1',
            nom: 'KONE',
            prenom: 'Issa',
            roleLogistique: role,
          ),
        ),
      ],
      child: const MaterialApp(
        home: Scaffold(body: DepotagesInternesTabContent()),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

/// La boîte de correction, ouverte sur la ventilation ci-dessus.
Future<void> _ouvrirLaCorrection(WidgetTester tester) async {
  tester.view.physicalSize = const Size(1200, 900);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        soutesProvider.overrideWith(_Soutes.new),
        repartitionsProvider.overrideWith(_Repartitions.new),
        souteStocksProvider.overrideWith(() => _Stocks(500)),
        depotagesInternesProvider.overrideWith(_Ventilations.new),
        profilCourantProvider.overrideWith(
          (ref) async => const Profil(
            id: 'p1',
            nom: 'KONE',
            prenom: 'Issa',
            roleLogistique: RoleLogistique.soutienPetrolier,
          ),
        ),
      ],
      child: MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => ElevatedButton(
              onPressed: () => showDialog(
                context: context,
                builder: (_) =>
                    DepotageInterneFormDialog(existant: _laVentilation),
              ),
              child: const Text('ouvrir'),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.text('ouvrir'));
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() => initializeDateFormatting('fr_FR'));

  testWidgets('le journal propose de modifier et d\'annuler', (tester) async {
    await _ouvrirLeJournal(tester);

    expect(find.byTooltip('Modifier'), findsOneWidget);
    expect(find.byTooltip('Annuler cette ventilation'), findsOneWidget);
  });

  testWidgets('qui consulte ne touche pas aux ventilations', (tester) async {
    // L'officier adjoint relit le journal du carburant ; il ne ventile pas,
    // et la base refuserait sa correction. Le bouton ne doit pas lui donner
    // un geste qui finit en refus.
    await _ouvrirLeJournal(tester, role: RoleLogistique.officierAdjoint);

    expect(find.text('500 L de Gasoil → BA1'), findsOneWidget);
    expect(find.byTooltip('Modifier'), findsNothing);
    expect(find.byTooltip('Annuler cette ventilation'), findsNothing);
  });

  testWidgets('la boîte de correction arrive préremplie', (tester) async {
    await _ouvrirLaCorrection(tester);

    expect(find.text('Modifier la ventilation'), findsOneWidget);
    // Le verbe change : on ne ventile pas une seconde fois, on corrige.
    expect(find.widgetWithText(FilledButton, 'Enregistrer'), findsOneWidget);
    expect(find.widgetWithText(FilledButton, 'Ventiler'), findsNothing);

    expect(find.text('BOUAKE'), findsOneWidget);
    expect(find.text('BA1'), findsOneWidget);
    expect(find.text('500'), findsOneWidget);
    expect(find.text('Exercice de section'), findsOneWidget);
  });

  testWidgets('le disponible compte ce que la correction va rendre', (
    tester,
  ) async {
    await _ouvrirLaCorrection(tester);

    // L'accueil ne tient plus que 200 L, mais la correction va lui rendre
    // les 500 L de la ventilation avant de reprendre : 700 L sont donc
    // disponibles, et la boîte le dit.
    expect(
      find.textContaining('Disponible en Activités Ordinaires : 700 L'),
      findsOneWidget,
    );
    expect(
      find.textContaining('en comptant les 500 L que cette ventilation rendra'),
      findsOneWidget,
    );
  });

  testWidgets('au-delà du disponible rendu compris, la saisie est refusée', (
    tester,
  ) async {
    await _ouvrirLaCorrection(tester);

    await tester.enterText(
      find.widgetWithText(TextFormField, '500'),
      '800',
    );
    await tester.tap(find.widgetWithText(FilledButton, 'Enregistrer'));
    await tester.pumpAndSettle();

    // 700 et non 200 : la restitution est comptée jusque dans le refus.
    expect(find.text('Il n\'y a que 700 L'), findsOneWidget);
  });

  testWidgets('l\'annulation prévient quand le carburant est déjà parti', (
    tester,
  ) async {
    // BA1 a distribué 400 des 500 L reçus : les lui reprendre la creuserait
    // et gonflerait l'accueil d'autant. La base refusera ; on le dit avant.
    await _ouvrirLeJournal(tester, enBa1: 100);
    await tester.tap(find.byTooltip('Annuler cette ventilation'));
    await tester.pumpAndSettle();

    expect(
      find.textContaining('BA1 ne détient plus que 100 L'),
      findsOneWidget,
    );

    await tester.tap(find.text('Garder'));
    await tester.pumpAndSettle();
    expect(find.text('500 L de Gasoil → BA1'), findsOneWidget);
  });

  testWidgets('rien n\'alarme quand la répartition a encore ses litres', (
    tester,
  ) async {
    await _ouvrirLeJournal(tester);
    await tester.tap(find.byTooltip('Annuler cette ventilation'));
    await tester.pumpAndSettle();

    expect(find.textContaining('ne détient plus que'), findsNothing);
    expect(
      find.textContaining('retourneront en Activités Ordinaires de BOUAKE'),
      findsOneWidget,
    );
  });
}
