// Le devoir épuré, et le QCM à deux chemins.
//
// Deux choses s'éprouvent ici, et toutes deux se voyaient à l'écran :
//
//  1. **Un devoir ne porte plus ni document joint ni cours parent.** Son
//     sujet, c'est son QCM. Les deux champs restent pour le cours et pour
//     l'exercice d'application, qui en vivent.
//  2. **Un QCM vierge demande par où commencer** — rédiger, ou importer le
//     support de cours — au lieu d'ouvrir droit sur une question vide.
//
// Et surtout : **ce que le modèle propose entre dans le formulaire, jamais
// dans la base.** C'est l'instructeur qui enregistre.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:sig_ensoa/modules/scolarite/features/cours/data/qcm_ia_repository.dart';
import 'package:sig_ensoa/modules/scolarite/features/cours/providers/cours_providers.dart';
import 'package:sig_ensoa/modules/scolarite/features/cours/qcm_editor_dialog.dart';
import 'package:sig_ensoa/modules/scolarite/features/cours/register_cours_dialog.dart';
import 'package:sig_ensoa/modules/scolarite/features/matieres/providers/matieres_providers.dart';
import 'package:sig_ensoa/modules/scolarite/features/cours/data/cours_repository.dart';
import 'package:sig_ensoa/modules/scolarite/models/cours.dart';

const _cible = CibleRessource.promotion(
  promotionId: 'p-1',
  nomPromotion: '37ème promotion',
  divisionId: 'd-1',
);

Cours _ressource(TypeRessource type, {String? fichierNom, String? coursId}) =>
    Cours(
      id: 'r-1',
      divisionId: 'd-1',
      classeId: 'c-1',
      type: type,
      titre: 'Topographie débutant',
      coursId: coursId,
      fichierNom: fichierNom,
      fichierPath: fichierNom == null ? null : 'r-1.pdf',
      createdAt: DateTime(2026, 11, 30),
    );

Future<void> _ouvrirFormulaire(
  WidgetTester tester, {
  required TypeRessource type,
  Cours? existant,
}) async {
  tester.view.physicalSize = const Size(1400, 1200);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        matieresCatalogueProvider.overrideWith((ref) async => const []),
        coursEsoaSProvider.overrideWith(
          (ref) async => [_ressource(TypeRessource.cours)],
        ),
      ],
      child: MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showRegisterCoursDialog(
                context,
                cible: _cible,
                cours: existant,
                typeInitial: type,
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

Future<void> _ouvrirQcm(
  WidgetTester tester, {
  required List<QcmQuestion> questions,
  bool modifiable = true,
}) async {
  tester.view.physicalSize = const Size(1400, 1200);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        qcmQuestionsProvider.overrideWith((ref, devoirId) async => questions),
      ],
      child: MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showQcmEditorDialog(
                context,
                devoir: _ressource(TypeRessource.devoir),
                modifiable: modifiable,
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

QcmQuestion _question() => const QcmQuestion(
  id: 'q-1',
  devoirId: 'r-1',
  ordre: 0,
  enonce: 'À combien de mètres se lit l’équidistance ?',
  propositions: [
    QcmProposition(
      id: 'p-1',
      questionId: 'q-1',
      ordre: 0,
      texte: '10 mètres',
      correcte: false,
    ),
    QcmProposition(
      id: 'p-2',
      questionId: 'q-1',
      ordre: 1,
      texte: '20 mètres',
      correcte: true,
    ),
  ],
);

void main() {
  group('le devoir ne porte ni document ni cours parent', () {
    testWidgets('ni le rattachement au cours, ni le bouton Joindre', (
      tester,
    ) async {
      await _ouvrirFormulaire(tester, type: TypeRessource.devoir);
      expect(find.text('Rattaché au cours (facultatif)'), findsNothing);
      expect(find.text('Joindre'), findsNothing);
      // Ce qui lui reste en propre doit toujours être là.
      expect(find.text('Échéance (fin)'), findsOneWidget);
      expect(find.text('Temps imparti (minutes)'), findsOneWidget);
      // Depuis le 11/12/2026 les deux bornes portent une heure : une pour
      // la remise aux apprenants, une pour l'échéance.
      expect(find.text('Remise aux apprenants (début)'), findsOneWidget);
      expect(find.text('Heure'), findsNWidgets(2));
    });

    testWidgets('le cours garde son document', (tester) async {
      await _ouvrirFormulaire(tester, type: TypeRessource.cours);
      expect(find.text('Joindre'), findsOneWidget);
      // Un cours ne se rattache pas à un autre cours.
      expect(find.text('Rattaché au cours (facultatif)'), findsNothing);
    });

    testWidgets("l'exercice d'application garde les deux", (tester) async {
      await _ouvrirFormulaire(tester, type: TypeRessource.exercice);
      expect(find.text('Rattaché au cours (facultatif)'), findsOneWidget);
      expect(find.text('Joindre'), findsOneWidget);
    });

    // Changer de nature au milieu de la saisie doit emporter les champs que
    // la nouvelle n'admet plus : un champ caché qui garde sa valeur
    // enregistrerait dans le dos de celui qui saisit.
    testWidgets('passer du cours au devoir retire le document', (tester) async {
      await _ouvrirFormulaire(tester, type: TypeRessource.cours);
      expect(find.text('Joindre'), findsOneWidget);
      await tester.tap(find.text('Devoirs'));
      await tester.pumpAndSettle();
      expect(find.text('Joindre'), findsNothing);
    });

    testWidgets('passer du devoir à l’exercice rend les deux champs', (
      tester,
    ) async {
      await _ouvrirFormulaire(tester, type: TypeRessource.devoir);
      await tester.tap(find.text('Exercices d\'application'));
      await tester.pumpAndSettle();
      expect(find.text('Rattaché au cours (facultatif)'), findsOneWidget);
      expect(find.text('Joindre'), findsOneWidget);
    });

    // Un devoir créé avant cette règle peut porter un document en base. On
    // ne le retire pas en silence : la phrase le dit avant.
    testWidgets('un devoir qui porte encore un document est averti', (
      tester,
    ) async {
      await _ouvrirFormulaire(
        tester,
        type: TypeRessource.devoir,
        existant: _ressource(
          TypeRessource.devoir,
          fichierNom: 'sujet.pdf',
          coursId: 'r-9',
        ),
      );
      expect(
        find.textContaining('retirera le document joint « sujet.pdf »'),
        findsOneWidget,
      );
      expect(
        find.textContaining('son rattachement à un cours'),
        findsOneWidget,
      );
    });

    testWidgets('un devoir sans document n’affiche aucun avertissement', (
      tester,
    ) async {
      await _ouvrirFormulaire(
        tester,
        type: TypeRessource.devoir,
        existant: _ressource(TypeRessource.devoir),
      );
      expect(find.textContaining('L\'enregistrement retirera'), findsNothing);
    });
  });

  group('un QCM vierge demande par où commencer', () {
    testWidgets('les deux chemins sont proposés côte à côte', (tester) async {
      await _ouvrirQcm(tester, questions: const []);
      expect(find.text('Rédiger le QCM'), findsOneWidget);
      expect(find.text('Importer un document'), findsOneWidget);
      // Tant que rien n'est choisi, il n'y a rien à enregistrer.
      expect(find.text('Enregistrer le QCM'), findsNothing);
      expect(find.text('Question 1'), findsNothing);
    });

    testWidgets('« Rédiger » ouvre une première question vide', (tester) async {
      await _ouvrirQcm(tester, questions: const []);
      await tester.tap(find.text('Rédiger le QCM'));
      await tester.pumpAndSettle();
      expect(find.text('Question 1'), findsOneWidget);
      expect(find.text('Enregistrer le QCM'), findsOneWidget);
      expect(find.text('Depuis un document'), findsOneWidget);
    });

    testWidgets('« Importer » ouvre le choix du document', (tester) async {
      await _ouvrirQcm(tester, questions: const []);
      await tester.tap(find.text('Importer un document'));
      await tester.pumpAndSettle();
      expect(find.text('Proposer un QCM depuis un document'), findsOneWidget);
      // Sans document choisi, on ne peut rien demander.
      final bouton = tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, 'Proposer'),
      );
      expect(bouton.onPressed, isNull);
    });

    // L'avertissement n'est pas une formalité : le texte du document sort
    // de l'école vers un prestataire tiers.
    testWidgets('l’import dit où part le document', (tester) async {
      await _ouvrirQcm(tester, questions: const []);
      await tester.tap(find.text('Importer un document'));
      await tester.pumpAndSettle();
      expect(find.textContaining('hors de l\'école'), findsOneWidget);
      expect(find.textContaining('classifié'), findsOneWidget);
    });

    testWidgets('un QCM déjà composé ouvre droit sur ses questions', (
      tester,
    ) async {
      await _ouvrirQcm(tester, questions: [_question()]);
      expect(find.text('Question 1'), findsOneWidget);
      expect(find.text('Rédiger le QCM'), findsNothing);
      expect(find.text('Importer un document'), findsNothing);
    });

    // Le commandant qui consulte un QCM qu'il ne peut pas modifier ne doit
    // se voir proposer ni la plume ni le modèle.
    testWidgets('en lecture seule, aucun des deux chemins n’est offert', (
      tester,
    ) async {
      await _ouvrirQcm(tester, questions: const [], modifiable: false);
      expect(find.text('Rédiger le QCM'), findsNothing);
      expect(find.text('Importer un document'), findsNothing);
      expect(find.text('Depuis un document'), findsNothing);
      expect(find.text('Fermer'), findsOneWidget);
    });
  });

  group('ce que le serveur propose se relit', () {
    test('une question et ses propositions', () {
      final q = QuestionProposee.fromJson({
        'enonce': 'Quelle couleur pour l’eau ?',
        'propositions': [
          {'texte': 'Le bleu', 'correcte': true},
          {'texte': 'Le vert', 'correcte': false},
        ],
      });
      expect(q.enonce, 'Quelle couleur pour l’eau ?');
      expect(q.propositions.length, 2);
      expect(q.propositions[0].correcte, isTrue);
      expect(q.propositions[1].correcte, isFalse);
    });

    // Une proposition sans drapeau est fausse : jamais l'inverse. Le doute
    // ne doit pas se résoudre en bonne réponse.
    test('une proposition sans drapeau est fausse', () {
      final q = QuestionProposee.fromJson({
        'enonce': 'Sans drapeau',
        'propositions': [
          {'texte': 'A'},
          {'texte': 'B', 'correcte': null},
        ],
      });
      expect(q.propositions.every((p) => !p.correcte), isTrue);
    });

    test('une réponse vide ne casse rien', () {
      final q = QuestionProposee.fromJson(const {});
      expect(q.enonce, '');
      expect(q.propositions, isEmpty);
    });
  });
}
