// Les deux Situations de Prise d'Armes sont séparées.
//
// La Scolarité suit les élèves et les stagiaires ; les Ressources humaines
// suivent le personnel. « Arrivées et départs » compte les nouveaux affectés
// et ceux que l'école a rendus à une autre unité : ce sont des mouvements de
// PERSONNEL. Offerte sous la Scolarité, la sous-rubrique y montrait le
// travail d'un autre bureau.
//
// Ce que ces épreuves tiennent : le sélecteur des deux sous-rubriques paraît
// aux ressources humaines et nulle part ailleurs, et la situation du jour —
// que les deux bureaux tiennent, chacun pour son effectif — reste en place
// dans les deux cas.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:sig_ensoa/modules/scolarite/features/apprenants/bureaux.dart';
import 'package:sig_ensoa/modules/scolarite/features/apprenants/providers/absences_providers.dart';
import 'package:sig_ensoa/modules/scolarite/features/apprenants/providers/apprenants_providers.dart';
import 'package:sig_ensoa/modules/scolarite/features/apprenants/providers/consultations_medicales_providers.dart';
import 'package:sig_ensoa/modules/scolarite/features/apprenants/providers/locaux_disciplinaires_providers.dart';
import 'package:sig_ensoa/modules/scolarite/features/apprenants/providers/permissions_providers.dart';
import 'package:sig_ensoa/modules/scolarite/features/apprenants/situation_prise_armes_tab_view.dart';
import 'package:sig_ensoa/modules/scolarite/features/matieres/providers/matieres_providers.dart';

/// La SPA telle que la voit le bureau indiqué, sans division ni phase —
/// c'est-à-dire sous « Toutes », l'écran de la capture.
///
/// Les listes sont vides : ce qu'on regarde ici est l'en-tête, pas
/// l'effectif. Sans ces doublures, chaque provider irait chercher Supabase,
/// absent du harnais.
Future<void> _ouvrir(WidgetTester tester, Bureau bureau) async {
  tester.view.physicalSize = const Size(1400, 900);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        apprenantsListProvider.overrideWith((ref) async => []),
        permissionsToutesProvider.overrideWith((ref) async => []),
        absencesToutesProvider.overrideWith((ref) async => []),
        consultationsMedicalesToutesProvider.overrideWith((ref) async => []),
        locauxDisciplinairesTousProvider.overrideWith((ref) async => []),
        classesListProvider.overrideWith((ref) async => []),
      ],
      child: MaterialApp(
        home: Scaffold(
          body: SituationPriseArmesTabView(
            bureau: bureau,
            division: null,
            classe: null,
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('la Scolarité ne montre pas les arrivées et départs', (
    tester,
  ) async {
    await _ouvrir(tester, Bureau.scolarite);

    expect(find.text('Arrivées et départs'), findsNothing);
    // Le sélecteur disparaît avec la seconde sous-rubrique : seul, il ne
    // choisirait plus rien.
    expect(find.text('Situation du jour'), findsNothing);
    expect(find.byType(SegmentedButton<Object?>), findsNothing);
  });

  testWidgets('la Scolarité garde sa situation du jour', (tester) async {
    await _ouvrir(tester, Bureau.scolarite);

    expect(find.text('Situation de Prise d\'Armes'), findsOneWidget);
    expect(find.textContaining('Effectif du jour'), findsOneWidget);
  });

  testWidgets('les Ressources humaines gardent les deux sous-rubriques', (
    tester,
  ) async {
    await _ouvrir(tester, Bureau.personnel);

    expect(find.text('Situation du jour'), findsOneWidget);
    expect(find.text('Arrivées et départs'), findsOneWidget);
    expect(find.textContaining('Effectif du jour'), findsOneWidget);
  });
}
