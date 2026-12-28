import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sig_ensoa/modules/logistique/shared/widgets/dashboard_widgets.dart';

/// La carte « Carburant en soute » partage chaque soute entre gasoil et
/// super (demande de l'école, 28/12/2026) ; sans ce détail — des cartouches,
/// des tâches — elle reste telle qu'avant.
void main() {
  Future<void> poser(WidgetTester tester, Widget carte) => tester.pumpWidget(
    MaterialApp(
      home: Scaffold(body: SingleChildScrollView(child: carte)),
    ),
  );

  testWidgets('donne gasoil et super, au total et soute par soute', (
    tester,
  ) async {
    await poser(
      tester,
      const SoutesStockCard(
        title: 'Carburant en soute',
        total: 6000,
        soutes: [('Soute Bouaké', 4500), ('Soute BAB', 1500)],
        gasoilEtSuper: {'Soute Bouaké': (3000, 1500), 'Soute BAB': (0, 1500)},
      ),
    );
    expect(find.text('Gasoil 3 000 L'), findsOneWidget);
    expect(find.text('Super 3 000 L'), findsOneWidget);
    expect(find.text('Gasoil 3 000 L  ·  Super 1 500 L'), findsOneWidget);
    expect(find.text('Gasoil 0 L  ·  Super 1 500 L'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('sans détail, ni légende ni partage', (tester) async {
    await poser(
      tester,
      const SoutesStockCard(
        title: 'Tâches restantes par service',
        total: 3,
        soutes: [('Garage', 3)],
        unite: 'tâches',
      ),
    );
    expect(find.textContaining('Gasoil'), findsNothing);
    expect(find.byType(LinearProgressIndicator), findsOneWidget);
  });
}
