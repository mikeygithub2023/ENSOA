// Ce que l'élève voit sous « Mes devoirs ».
//
// L'épreuve est née d'un doute de terrain : « je ne vois pas le devoir
// enregistré ». Elle tranche la question une fois pour toutes en séparant
// les deux causes possibles — l'écran, ou la donnée. Si elle passe, un
// devoir rattaché à la phase de l'élève PARAÎT ; alors un devoir absent de
// l'écran est un devoir déposé ailleurs, et c'est la phase qu'il faut
// regarder, pas le code.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:sig_ensoa/modules/scolarite/features/cours/providers/cours_providers.dart';
import 'package:sig_ensoa/modules/scolarite/features/matieres/providers/matieres_providers.dart';
import 'package:sig_ensoa/modules/scolarite/features/mon_espace/providers/espace_eleve_providers.dart';
import 'package:sig_ensoa/modules/scolarite/features/mon_espace/regles.dart';
import 'package:sig_ensoa/modules/scolarite/features/mon_espace/vues_ressources.dart';
import 'package:sig_ensoa/modules/scolarite/models/classe.dart';
import 'package:sig_ensoa/modules/scolarite/models/cours.dart';

const _maPhase = 'phase-1';
const _autrePhase = 'phase-2';

final _classes = [
  Classe(
    id: _maPhase,
    divisionId: 'div-1',
    type: ClasseType.phase,
    nom: 'FCB 2026',
  ),
  Classe(
    id: _autrePhase,
    divisionId: 'div-1',
    type: ClasseType.phase,
    nom: 'ESOA1 2026',
  ),
];

Cours _devoir(String id, String titre, {String classeId = _maPhase}) {
  return Cours(
    id: id,
    divisionId: 'div-1',
    classeId: classeId,
    type: TypeRessource.devoir,
    titre: titre,
    createdAt: DateTime(2026, 12, 1),
  );
}

Widget _sous(
  List<Cours> ressources,
  List<MaComposition> compositions, {
  String classeId = _maPhase,
}) {
  return ProviderScope(
    overrides: [
      coursByClasseProvider(classeId).overrideWith((ref) async => ressources),
      mesCompositionsProvider.overrideWith((ref) async => compositions),
      classesListProvider.overrideWith((ref) async => _classes),
    ],
    child: MaterialApp(home: Scaffold(body: MesDevoirsVue(classeId: classeId))),
  );
}

void main() {
  testWidgets('un devoir de ma phase paraît sous « À rendre »', (tester) async {
    await tester.pumpWidget(
      _sous([_devoir('d-1', 'Composition de topographie')], const []),
    );
    await tester.pumpAndSettle();

    expect(find.text('Composition de topographie'), findsOneWidget);
    // Deux fois : le titre de la pile, et la pastille de la carte.
    expect(find.text('À rendre'), findsNWidgets(2));
  });

  testWidgets('un devoir remis passe sous « Remis »', (tester) async {
    await tester.pumpWidget(
      _sous(
        [_devoir('d-1', 'Composition de topographie')],
        [MaComposition(devoirId: 'd-1', remisLe: DateTime(2026, 12, 5))],
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Composition de topographie'), findsOneWidget);
    expect(find.text('Remis'), findsNWidgets(2));
    expect(find.text('À rendre'), findsNothing);
  });

  testWidgets('un cours ou un exercice ne passe pas pour un devoir', (
    tester,
  ) async {
    final lecon = Cours(
      id: 'c-1',
      divisionId: 'div-1',
      classeId: _maPhase,
      type: TypeRessource.cours,
      titre: 'Lecture de carte',
      createdAt: DateTime(2026, 12, 1),
    );
    await tester.pumpWidget(_sous([lecon], const []));
    await tester.pumpAndSettle();

    expect(find.text('Lecture de carte'), findsNothing);
  });

  testWidgets("l'écran vide NOMME la phase de l'élève", (tester) async {
    await tester.pumpWidget(_sous(const [], const []));
    await tester.pumpAndSettle();

    // C'est tout l'objet du message : l'élève — et celui qui l'aide — lit
    // à quelle phase il est rattaché, et comprend qu'un devoir déposé sur
    // une autre ne lui parviendra pas.
    expect(
      find.textContaining('FCB 2026'),
      findsOneWidget,
      reason: "l'écran vide doit nommer la phase, sinon on croit à une panne",
    );
    expect(find.textContaining('POUR VOTRE PHASE'), findsOneWidget);
  });
}
