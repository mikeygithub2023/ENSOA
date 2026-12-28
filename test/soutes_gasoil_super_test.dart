import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sig_ensoa/modules/logistique/shared/widgets/dashboard_widgets.dart';

/// Le carburant en soute se lit en deux graphes, un par liquide (demande de
/// l'école, 28/12/2026).
void main() {
  Future<void> poser(WidgetTester tester, double largeur) async {
    tester.view.physicalSize = Size(largeur, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: GasoilEtSuperCards(
              lignes: [
                ('Soute Bouaké', 2000, 1000),
                // Une même soute sur deux répartitions : elle s'additionne.
                ('Soute Bouaké', 910, 605),
                ('Soute 3ème RM', 260, 0),
                ('Soute BAB', 0, 125),
              ],
            ),
          ),
        ),
      ),
    );
  }

  testWidgets('une carte par liquide, avec son total', (tester) async {
    await poser(tester, 1400);
    expect(find.text('Gasoil en soute'), findsOneWidget);
    expect(find.text('Super en soute'), findsOneWidget);
    expect(find.text('3 170 L'), findsOneWidget); // gasoil
    expect(find.text('1 730 L'), findsOneWidget); // super
    expect(find.text('2 910 L'), findsOneWidget); // Bouaké, gasoil additionné
    expect(find.text('1 605 L'), findsOneWidget); // Bouaké, super additionné
    expect(tester.takeException(), isNull);
  });

  testWidgets("une soute vide d'un liquide n'est pas dans sa carte", (
    tester,
  ) async {
    await poser(tester, 1400);
    // La 3ème RM n'a que du gasoil, la BAB que du super.
    expect(find.text('Soute 3ème RM'), findsOneWidget);
    expect(find.text('Soute BAB'), findsOneWidget);
    expect(find.text('Soute Bouaké'), findsNWidgets(2));
  });

  testWidgets("sur un écran étroit, l'une sous l'autre", (tester) async {
    await poser(tester, 600);
    final gasoil = tester.getTopLeft(find.text('Gasoil en soute'));
    final superC = tester.getTopLeft(find.text('Super en soute'));
    expect(superC.dy, greaterThan(gasoil.dy));
    expect(tester.takeException(), isNull);
  });
}
