// Le cadran des heures est sur 24 heures (demande de l'école, 30/12/2026).
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sig_ensoa/core/choisir_heure.dart';

void main() {
  testWidgets('ni AM ni PM, et 18 h se lit 18', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => choisirHeure(
              context: context,
              initialTime: const TimeOfDay(hour: 18, minute: 24),
            ),
            child: const Text('ouvrir'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('ouvrir'));
    await tester.pumpAndSettle();

    expect(find.text('AM'), findsNothing);
    expect(find.text('PM'), findsNothing);
    expect(find.text('18'), findsWidgets);
    expect(find.text('Choisir l\'heure'), findsOneWidget);
  });
}
