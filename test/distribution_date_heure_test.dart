// La distribution porte sa date et son heure, et les montre.
//
// POURQUOI CETTE ÉPREUVE EXISTE. Jusqu'au 2026-12-06, la boîte « Nouvelle
// distribution » n'affichait aucune date. Le registre notait `DateTime.now()`
// à l'instant du clic sur « Enregistrer » — une valeur que personne ne
// voyait et que personne ne pouvait corriger. L'agent qui sert un véhicule
// à la pompe et revient saisir vingt minutes plus tard inscrivait donc une
// heure fausse, sans le savoir et sans recours.
//
// CE QUE L'ÉPREUVE VÉRIFIE. Que la boîte s'ouvre avec les deux champs, et
// qu'ils portent la date et l'heure du système — pas une valeur par défaut,
// pas un champ vide à remplir à la main.
//
// CE QU'ELLE NE COUVRE PAS. La correction par les sélecteurs, ni le refus
// d'une distribution datée de l'avenir : l'un et l'autre passent par
// `_submit`, qui exige une session Supabase qu'une épreuve ne peut pas
// fabriquer.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:sig_ensoa/modules/logistique/data/models/carburant.dart';
import 'package:sig_ensoa/modules/logistique/data/models/personnel.dart';
import 'package:sig_ensoa/modules/logistique/data/repositories/fuel_providers.dart';
import 'package:sig_ensoa/modules/logistique/data/repositories/organisation_providers.dart';
import 'package:sig_ensoa/modules/logistique/features/fuel/distribution_form_dialog.dart';

// Les trois listes que la boîte lit pour se construire. Vides : on
// n'éprouve pas la soute ici, seulement le moment de la distribution.
class _SansSoute extends SoutesNotifier {
  @override
  List<Soute> build() => const [];
}

class _SansStock extends SouteStocksNotifier {
  @override
  List<SouteStock> build() => const [];
}

class _SansPersonnel extends PersonnelNotifier {
  @override
  List<Personnel> build() => const [];
}

String _deuxChiffres(int n) => n.toString().padLeft(2, '0');

String _dateDe(DateTime d) =>
    '${_deuxChiffres(d.day)}/${_deuxChiffres(d.month)}/${d.year}';

String _heureDe(DateTime d) =>
    '${_deuxChiffres(d.hour)}:${_deuxChiffres(d.minute)}';

void main() {
  Future<void> ouvrirLaBoite(WidgetTester tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          soutesProvider.overrideWith(_SansSoute.new),
          souteStocksProvider.overrideWith(_SansStock.new),
          personnelProvider.overrideWith(_SansPersonnel.new),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () => showDialog<void>(
                  context: context,
                  builder: (_) => const DistributionFormDialog(),
                ),
                child: const Text('ouvrir'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('ouvrir'));
    await tester.pumpAndSettle();
  }

  testWidgets('la boîte présente une date et une heure', (tester) async {
    await ouvrirLaBoite(tester);

    expect(find.text('Nouvelle distribution'), findsOneWidget);
    expect(find.text('Date et heure'), findsOneWidget);
    expect(find.text('Date'), findsOneWidget);
    expect(find.text('Heure'), findsOneWidget);
  });

  testWidgets('elle s\'ouvre sur la date du système', (tester) async {
    final avant = DateTime.now();
    await ouvrirLaBoite(tester);
    final apres = DateTime.now();

    // Deux valeurs sont acceptables : l'épreuve peut franchir minuit entre
    // les deux relevés. Rien d'autre ne l'est — surtout pas un champ vide.
    final attendues = {_dateDe(avant), _dateDe(apres)};
    expect(
      attendues.any((t) => find.text(t).evaluate().isNotEmpty),
      isTrue,
      reason:
          'la date affichée n’est pas celle du système ; attendu l’une de '
          '$attendues',
    );
  });

  testWidgets('elle s\'ouvre sur l\'heure du système', (tester) async {
    final avant = DateTime.now();
    await ouvrirLaBoite(tester);
    final apres = DateTime.now();

    // Même raison qu'au-dessus : la minute peut tourner pendant le montage.
    final attendues = {_heureDe(avant), _heureDe(apres)};
    expect(
      attendues.any((t) => find.text(t).evaluate().isNotEmpty),
      isTrue,
      reason:
          'l’heure affichée n’est pas celle du système ; attendu l’une de '
          '$attendues',
    );
  });
}
