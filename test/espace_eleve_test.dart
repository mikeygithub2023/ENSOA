// L'espace élève, éprouvé là où il peut mentir.
//
// Trois choses peuvent se perdre en silence dans cet écran, et chacune a sa
// section ici :
//
//  1. **L'ordre du sujet.** Le serveur sert à chaque élève un ordre qui lui
//     est propre. Il suffit d'un tri de confort côté application — sur
//     l'énoncé, sur l'identifiant, ou d'un simple « l'ordre d'arrivée fera
//     l'affaire » — pour annuler tout le dispositif sans qu'aucune erreur ne
//     paraisse. On fixe donc l'ordre ici.
//
//  2. **La pile d'un devoir.** Un devoir remis qui reparaît « à rendre »
//     envoie l'élève recomposer ce que le serveur refusera ; un devoir
//     seulement ouvert qui passerait pour remis le priverait de le finir.
//
//  3. **La note.** L'école a tranché : l'élève ne voit aucun chiffre tiré de
//     ses notes. Ce n'est pas une porte fermée par la RLS — la base la lui
//     laisserait lire — mais une décision d'affichage, et une décision
//     d'affichage se défait d'une ligne. On la tient donc par des épreuves.

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sig_ensoa/core/ecran_composition.dart';

import 'package:sig_ensoa/modules/scolarite/features/mon_espace/composer_devoir_screen.dart';
import 'package:sig_ensoa/modules/scolarite/features/mon_espace/data/espace_eleve_repository.dart';
import 'package:sig_ensoa/modules/scolarite/features/mon_espace/providers/espace_eleve_providers.dart';
import 'package:sig_ensoa/modules/scolarite/features/mon_espace/ma_situation_vue.dart';
import 'package:sig_ensoa/modules/scolarite/features/mon_espace/tableau_de_bord_vue.dart';
import 'package:sig_ensoa/modules/scolarite/features/apprenants/providers/absences_providers.dart';
import 'package:sig_ensoa/modules/scolarite/features/apprenants/providers/permissions_providers.dart';
import 'package:sig_ensoa/modules/scolarite/features/cours/providers/cours_providers.dart';
import 'package:sig_ensoa/modules/scolarite/features/matieres/providers/matieres_providers.dart';
import 'package:sig_ensoa/modules/scolarite/models/absence.dart';
import 'package:sig_ensoa/modules/scolarite/models/apprenant.dart';
import 'package:sig_ensoa/modules/scolarite/models/classe.dart';
import 'package:sig_ensoa/modules/scolarite/models/cours.dart';
import 'package:sig_ensoa/modules/scolarite/models/division.dart';
import 'package:sig_ensoa/modules/scolarite/models/permission.dart';

/// Une ligne telle que `scolarite.qcm_sujet` la rend.
Map<String, dynamic> ligne({
  required String question,
  required int rangQuestion,
  required String proposition,
  required int rangProposition,
  String? enonce,
  String? texte,
}) => {
  'question_id': question,
  'question_ordre': rangQuestion,
  'enonce': enonce ?? 'Énoncé de $question',
  'proposition_id': proposition,
  'proposition_ordre': rangProposition,
  'texte': texte ?? 'Texte de $proposition',
};

Cours devoir({String id = 'd1', int? dureeMinutes}) => Cours(
  id: id,
  divisionId: 'div',
  classeId: 'cl',
  type: TypeRessource.devoir,
  titre: 'Topographie — contrôle',
  createdAt: DateTime(2026, 11, 30),
  dureeMinutes: dureeMinutes,
);

/// Un dépôt qui ne parle à personne : il rend ce qu'on lui a mis.
class _DepotFactice extends EspaceEleveRepository {
  _DepotFactice({
    this.questions = const [],
    this.compositions = const [],
    this.niveaux = const [],
    this.courbes = const [],
    this.secondesRestantes,
    this.echoueALOuverture,
  });

  /// Le palier par matière et son évolution. Vides par défaut : l'écran doit
  /// alors dire qu'aucune matière n'est évaluée, et surtout ne rien laisser
  /// paraître qui ressemble à une note.
  final List<NiveauParMatiere> niveaux;
  final List<CourbeNiveau> courbes;

  @override
  Future<List<NiveauParMatiere>> mesNiveauxParMatiere() async => niveaux;

  @override
  Future<List<CourbeNiveau>> monEvolutionNiveau() async => courbes;

  final List<QuestionSujet> questions;

  /// Ce que le serveur dirait de ses compositions. Vide par défaut : la
  /// plupart des épreuves ouvrent un sujet neuf.
  final List<MaComposition> compositions;
  final int? secondesRestantes;
  final String? echoueALOuverture;

  int ouvertures = 0;
  List<String>? remises;

  /// Ce que le serveur répond à l'ouverture (règle du 30/12/2026).
  EtatOuverture etatALOuverture = EtatOuverture.ouvert;

  /// Les copies quittées, et les enregistrements au fil de l'eau.
  List<String>? quittees;
  final List<List<String>> enregistrements = [];

  /// Faux : le serveur dit la copie close au prochain enregistrement.
  bool copieOuverte = true;

  @override
  Future<OuvertureDevoir> ouvrir(String devoirId) async {
    ouvertures++;
    final message = echoueALOuverture;
    if (message != null) throw Exception(message);
    return OuvertureDevoir(
      etat: etatALOuverture,
      demarreA: DateTime(2026, 11, 30, 8),
      secondesRestantes: secondesRestantes,
      debut: DateTime(2027, 1, 5, 8),
    );
  }

  @override
  Future<bool> enregistrer(
    String devoirId,
    Iterable<String> propositions,
  ) async {
    enregistrements.add(propositions.toList());
    return copieOuverte;
  }

  @override
  Future<void> quitter(String devoirId, Iterable<String> propositions) async {
    quittees = propositions.toList();
  }

  @override
  Future<void> signalerAppel(String devoirId) async {}

  @override
  Future<List<QuestionSujet>> sujet(String devoirId) async => questions;

  @override
  Future<void> remettre(String devoirId, Iterable<String> propositions) async {
    remises = propositions.toList();
  }

  @override
  Future<List<MaComposition>> mesCompositions() async => compositions;
}

/// Le canal Android, simulé : l'écran ne s'éteint pas, et l'appel est ce
/// que l'épreuve décide.
class _EcranFactice extends EcranComposition {
  _EcranFactice();

  bool appel = false;
  final List<bool> allumages = [];

  @override
  Future<void> ecranAllume(bool allume) async => allumages.add(allume);

  @override
  Future<bool> enAppel() async => appel;
}

Future<void> ouvrirLaComposition(
  WidgetTester tester,
  EspaceEleveRepository depot, {
  Cours? sujet,
  EcranComposition? ecran,
}) async {
  tester.view.physicalSize = const Size(1400, 1800);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        espaceEleveRepositoryProvider.overrideWithValue(depot),
        ecranCompositionProvider.overrideWithValue(ecran ?? _EcranFactice()),
      ],
      child: MaterialApp(
        home: Scaffold(
          body: Padding(
            padding: const EdgeInsets.all(12),
            child: ComposerDevoirScreen(devoir: sujet ?? devoir()),
          ),
        ),
      ),
    ),
  );
  await tester.pump();
  await tester.pump();
}

void main() {
  // -------------------------------------------------------------------------
  group("l'ordre du sujet, tel que le serveur l'a servi", () {
    test('les questions suivent leur rang, pas leur ordre d’arrivée', () {
      // Le transport rend les lignes dans le désordre : c'est le cas normal
      // d'un JSON qui a traversé un regroupement côté serveur.
      final questions = questionsDuSujet([
        ligne(
          question: 'q3',
          rangQuestion: 2,
          proposition: 'p1',
          rangProposition: 0,
        ),
        ligne(
          question: 'q1',
          rangQuestion: 0,
          proposition: 'p2',
          rangProposition: 0,
        ),
        ligne(
          question: 'q2',
          rangQuestion: 1,
          proposition: 'p3',
          rangProposition: 0,
        ),
      ]);
      expect(questions.map((q) => q.id).toList(), ['q1', 'q2', 'q3']);
    });

    test('les propositions suivent leur rang dans la question', () {
      final questions = questionsDuSujet([
        ligne(
          question: 'q1',
          rangQuestion: 0,
          proposition: 'c',
          rangProposition: 2,
          texte: 'troisième',
        ),
        ligne(
          question: 'q1',
          rangQuestion: 0,
          proposition: 'a',
          rangProposition: 0,
          texte: 'première',
        ),
        ligne(
          question: 'q1',
          rangQuestion: 0,
          proposition: 'b',
          rangProposition: 1,
          texte: 'deuxième',
        ),
      ]);
      expect(questions.single.propositions.map((p) => p.texte).toList(), [
        'première',
        'deuxième',
        'troisième',
      ]);
    });

    // Le cœur du dispositif : deux élèves reçoivent les MÊMES questions dans
    // des ordres différents, et l'application doit rendre les deux ordres,
    // non un ordre canonique.
    test('deux élèves gardent chacun leur ordre', () {
      List<String> ordreDe(Map<String, int> rangs) => questionsDuSujet([
        for (final entree in rangs.entries)
          ligne(
            question: entree.key,
            rangQuestion: entree.value,
            proposition: 'p-${entree.key}',
            rangProposition: 0,
          ),
      ]).map((q) => q.id).toList();

      final premier = ordreDe({'qA': 0, 'qB': 1, 'qC': 2});
      final second = ordreDe({'qA': 2, 'qB': 0, 'qC': 1});

      expect(premier, ['qA', 'qB', 'qC']);
      expect(second, ['qB', 'qC', 'qA']);
      expect(premier, isNot(second));
    });

    test('rien ne se perd ni ne se double au regroupement', () {
      final questions = questionsDuSujet([
        for (var q = 0; q < 10; q++)
          for (var p = 0; p < 4; p++)
            ligne(
              question: 'q$q',
              rangQuestion: q,
              proposition: 'q$q-p$p',
              rangProposition: p,
            ),
      ]);
      expect(questions.length, 10);
      expect(
        questions.expand((q) => q.propositions).map((p) => p.id).toSet().length,
        40,
      );
    });

    test('une liste vide rend un sujet vide, sans lever', () {
      expect(questionsDuSujet(const []), isEmpty);
    });
  });

  // -------------------------------------------------------------------------
  group('la pile où tombe un devoir', () {
    ({List<String> aRendre, List<String> remis}) piles(
      List<String> devoirs,
      List<MaComposition> compositions,
    ) {
      final r = repartirDevoirs(devoirs, compositions, identifiant: (d) => d);
      return (aRendre: r.aRendre, remis: r.remis);
    }

    test('sans composition, tout est à rendre', () {
      final r = piles(['d1', 'd2'], const []);
      expect(r.aRendre, ['d1', 'd2']);
      expect(r.remis, isEmpty);
    });

    test('une copie remise quitte la pile « à rendre »', () {
      final r = piles(
        ['d1', 'd2'],
        [MaComposition(devoirId: 'd1', remisLe: DateTime(2026, 11, 30))],
      );
      expect(r.aRendre, ['d2']);
      expect(r.remis, ['d1']);
    });

    // Le cas qui coûte cher : l'élève a ouvert le sujet puis perdu le réseau.
    // Sa copie existe côté serveur, mais elle n'est pas remise — et son
    // chronomètre court toujours. Il doit pouvoir la reprendre.
    test('une composition ouverte mais non remise reste à rendre', () {
      final r = piles(['d1'], const [MaComposition(devoirId: 'd1')]);
      expect(r.aRendre, ['d1']);
      expect(r.remis, isEmpty);
    });

    test("la composition d'un autre devoir ne déplace rien", () {
      final r = piles(
        ['d1'],
        [MaComposition(devoirId: 'autre', remisLe: DateTime(2026, 11, 30))],
      );
      expect(r.aRendre, ['d1']);
    });
  });

  // -------------------------------------------------------------------------
  group('le compte à rebours', () {
    test('s’écrit en minutes, et en heures au-delà de soixante', () {
      expect(compteARebours(0), '00:00');
      expect(compteARebours(59), '00:59');
      expect(compteARebours(600), '10:00');
      expect(compteARebours(3600), '1:00:00');
      expect(compteARebours(5400), '1:30:00');
    });

    test('ne descend jamais sous zéro', () {
      expect(compteARebours(-10), '00:00');
    });

    test('ses seuils disent quand il faut remettre', () {
      expect(urgenceDuTemps(600), UrgenceTemps.large);
      expect(urgenceDuTemps(301), UrgenceTemps.large);
      expect(urgenceDuTemps(300), UrgenceTemps.bientot);
      expect(urgenceDuTemps(61), UrgenceTemps.bientot);
      expect(urgenceDuTemps(60), UrgenceTemps.imminent);
      expect(urgenceDuTemps(0), UrgenceTemps.imminent);
    });
  });

  // -------------------------------------------------------------------------
  group("l'écran de composition", () {
    List<QuestionSujet> deuxQuestions() => const [
      QuestionSujet(
        id: 'q1',
        enonce: 'Première question servie',
        propositions: [
          PropositionSujet(id: 'p1', texte: 'Proposition A'),
          PropositionSujet(id: 'p2', texte: 'Proposition B'),
        ],
      ),
      QuestionSujet(
        id: 'q2',
        enonce: 'Seconde question servie',
        propositions: [
          PropositionSujet(id: 'p3', texte: 'Proposition C'),
          PropositionSujet(id: 'p4', texte: 'Proposition D'),
        ],
      ),
    ];

    // --- Règle du 30/12/2026 : un devoir se compose d'une traite. --------
    Future<void> sortir(WidgetTester tester) async {
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump();
    }

    Future<void> revenir(WidgetTester tester) async {
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
    }

    testWidgets('chaque case cochée part au serveur', (tester) async {
      final depot = _DepotFactice(questions: deuxQuestions());
      await ouvrirLaComposition(tester, depot);

      await tester.tap(find.text('Proposition B'));
      await tester.pump(const Duration(milliseconds: 500));

      expect(depot.enregistrements.last, ['p2']);
    });

    testWidgets('quitter l’application remet la copie, cochée comprise', (
      tester,
    ) async {
      final depot = _DepotFactice(questions: deuxQuestions());
      await ouvrirLaComposition(tester, depot);
      await tester.tap(find.text('Proposition A'));
      await tester.pump();

      await sortir(tester);
      await tester.pump(delaiAvantJugementDeSortie);
      await tester.pump();

      expect(depot.quittees, ['p1']);
      await revenir(tester);
      await tester.pump();
      expect(find.textContaining('remise d\'office'), findsOneWidget);
      expect(find.text('Proposition A'), findsNothing);
    });

    testWidgets('un aller-retour plus bref que le jugement ne ferme rien', (
      tester,
    ) async {
      final depot = _DepotFactice(questions: deuxQuestions());
      await ouvrirLaComposition(tester, depot);

      await sortir(tester);
      await revenir(tester);
      await tester.pump(delaiAvantJugementDeSortie);
      await tester.pump();

      expect(depot.quittees, isNull);
      expect(find.text('Proposition A'), findsOneWidget);
    });

    testWidgets('un appel reçu ne ferme pas la copie', (tester) async {
      final depot = _DepotFactice(questions: deuxQuestions());
      final ecran = _EcranFactice()..appel = true;
      await ouvrirLaComposition(tester, depot, ecran: ecran);

      await sortir(tester);
      await tester.pump(delaiAvantJugementDeSortie);
      await tester.pump(const Duration(seconds: 10));

      expect(depot.quittees, isNull, reason: 'l’appel dure encore');
      await revenir(tester);
      await tester.pump();
      expect(find.text('Proposition A'), findsOneWidget);
    });

    testWidgets('l’appel fini sans retour, la copie part', (tester) async {
      final depot = _DepotFactice(questions: deuxQuestions());
      final ecran = _EcranFactice()..appel = true;
      await ouvrirLaComposition(tester, depot, ecran: ecran);

      await sortir(tester);
      await tester.pump(delaiAvantJugementDeSortie);
      await tester.pump(const Duration(seconds: 4));
      expect(depot.quittees, isNull);

      ecran.appel = false;
      for (var i = 0; i < toursSansAppelAvantSortie + 1; i++) {
        await tester.pump(const Duration(seconds: 2));
      }
      expect(depot.quittees, isNotNull);
    });

    testWidgets('l’écran reste allumé pendant la composition', (tester) async {
      final ecran = _EcranFactice();
      await ouvrirLaComposition(
        tester,
        _DepotFactice(questions: deuxQuestions()),
        ecran: ecran,
      );
      expect(ecran.allumages, [true]);
    });

    testWidgets('le serveur clos la copie : l’écran le dit', (tester) async {
      final depot = _DepotFactice(questions: deuxQuestions())
        ..copieOuverte = false;
      await ouvrirLaComposition(tester, depot);

      await tester.tap(find.text('Proposition A'));
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump();

      expect(find.textContaining('Le temps est écoulé'), findsOneWidget);
    });

    for (final (etat, attendu) in [
      (EtatOuverture.pasEncore, 'pas encore ouvert'),
      (EtatOuverture.echeancePassee, 'Délai passé'),
      (EtatOuverture.fermeReprise, 'ne se reprend pas'),
      (EtatOuverture.tempsEcoule, 'Temps écoulé'),
    ]) {
      testWidgets('ouverture refusée : ${etat.name}', (tester) async {
        final depot = _DepotFactice(questions: deuxQuestions())
          ..etatALOuverture = etat;
        await ouvrirLaComposition(tester, depot);

        expect(find.textContaining(attendu), findsWidgets);
        expect(find.text('Proposition A'), findsNothing);
      });
    }

    testWidgets('le retour demande avant de remettre', (tester) async {
      final depot = _DepotFactice(questions: deuxQuestions());
      await ouvrirLaComposition(tester, depot);

      await tester.tap(find.byTooltip('Revenir à mon espace'));
      await tester.pumpAndSettle();
      expect(find.text('Quitter le devoir'), findsOneWidget);
      expect(depot.remises, isNull);

      await tester.tap(find.text('Remettre et quitter'));
      await tester.pumpAndSettle();
      expect(depot.remises, isNotNull);
    });

    testWidgets('le sujet se présente dans l’ordre reçu', (tester) async {
      await ouvrirLaComposition(
        tester,
        _DepotFactice(questions: deuxQuestions()),
      );

      final premiere = tester.getTopLeft(find.text('Première question servie'));
      final seconde = tester.getTopLeft(find.text('Seconde question servie'));
      expect(
        premiere.dy,
        lessThan(seconde.dy),
        reason: "la question servie en premier doit s'afficher en premier",
      );
    });

    // Le chronomètre est armé AVANT que le sujet ne soit servi : sans quoi
    // l'élève gagnerait le temps du chargement.
    testWidgets('le sujet ne paraît qu’après l’ouverture du chronomètre', (
      tester,
    ) async {
      final depot = _DepotFactice(
        questions: deuxQuestions(),
        secondesRestantes: 120,
      );
      await ouvrirLaComposition(tester, depot);
      expect(depot.ouvertures, 1);
      expect(find.text('02:00'), findsOneWidget);
    });

    testWidgets('un devoir sans durée ne montre aucune horloge', (
      tester,
    ) async {
      await ouvrirLaComposition(
        tester,
        _DepotFactice(questions: deuxQuestions()),
      );
      expect(find.byIcon(Icons.timer_outlined), findsNothing);
    });

    testWidgets('le refus du serveur se dit à l’élève, tel quel', (
      tester,
    ) async {
      await ouvrirLaComposition(
        tester,
        _DepotFactice(
          questions: const [],
          echoueALOuverture: 'Vous avez déjà composé ce devoir.',
        ),
      );
      await tester.pump();
      expect(
        find.textContaining('déjà composé'),
        findsOneWidget,
        reason: "le message du serveur vaut mieux qu'un « erreur »",
      );
    });

    // Le temps écoulé ne doit pas laisser l'élève devant un écran mort : ce
    // qui est coché part, plutôt que tout se perdre.
    testWidgets('à zéro, la copie part d’elle-même', (tester) async {
      final depot = _DepotFactice(
        questions: deuxQuestions(),
        secondesRestantes: 2,
      );
      await ouvrirLaComposition(tester, depot);

      await tester.tap(find.text('Proposition B'));
      await tester.pump();

      await tester.pump(const Duration(seconds: 1));
      expect(depot.remises, isNull, reason: 'il reste du temps');

      await tester.pump(const Duration(seconds: 1));
      await tester.pump();
      await tester.pump();

      expect(depot.remises, [
        'p2',
      ], reason: 'la copie doit partir avec ce qui était coché');
    });

    // LA décision de l'école : aucun chiffre tiré des notes, nulle part.
    testWidgets('après la remise, aucune note ne paraît', (tester) async {
      final depot = _DepotFactice(questions: deuxQuestions());
      await ouvrirLaComposition(tester, depot);

      await tester.tap(find.text('Proposition A'));
      await tester.pump();
      await tester.tap(find.text('Remettre la copie'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Remettre'));
      await tester.pumpAndSettle();

      expect(find.text('Copie remise'), findsOneWidget);

      // Rien qui ressemble à une note : ni « /14 », ni « points », ni un
      // chiffre isolé. On balaie tout le texte affiché.
      final textes = tester
          .widgetList<Text>(find.byType(Text))
          .map((t) => t.data ?? '')
          .join(' ');
      for (final interdit in ['note', 'Note', 'point', '/', 'barème']) {
        expect(
          textes.contains(interdit),
          isFalse,
          reason:
              '« $interdit » ne doit pas paraître après une remise : '
              'texte affiché = $textes',
        );
      }
    });

    testWidgets('la copie ne part qu’une fois la confirmation donnée', (
      tester,
    ) async {
      final depot = _DepotFactice(questions: deuxQuestions());
      await ouvrirLaComposition(tester, depot);

      await tester.tap(find.text('Remettre la copie'));
      await tester.pumpAndSettle();
      expect(depot.remises, isNull);

      await tester.tap(find.text('Continuer à composer'));
      await tester.pumpAndSettle();
      expect(depot.remises, isNull);
    });

    testWidgets('la confirmation dit combien de questions restent vides', (
      tester,
    ) async {
      await ouvrirLaComposition(
        tester,
        _DepotFactice(questions: deuxQuestions()),
      );
      await tester.tap(find.text('Proposition A'));
      await tester.pump();
      await tester.tap(find.text('Remettre la copie'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('1 question(s) sur 2 sont encore sans réponse'),
        findsOneWidget,
      );
    });
  });
  // -------------------------------------------------------------------------
  // La fiche, vue par l'élève lui-même.
  //
  // « Ma situation » ne réemploie plus `ApprenantDetailView` : cette fiche-là
  // importe les boîtes de dialogue des cadres, qui entraient alors dans le
  // binaire de l'élève. La vue de l'élève est désormais à elle, et c'est
  // précisément ce qui doit s'éprouver — car une vue à soi se laisse enrichir
  // sans qu'on y pense, et c'est par là qu'une note reviendrait.
  //
  // On monte la vue entière plutôt que d'interroger un drapeau : c'est
  // l'affichage qui compte, et un `if` mal placé ne se voit pas autrement.
  group('ce que l’élève voit de lui-même', () {
    const eleve = Apprenant(
      id: 'app-1',
      divisionId: 'div-dfi',
      type: ApprenantType.eleve,
      matricule: '37-0412',
      nom: 'KOUAME',
      prenom: 'Yao',
      statut: ApprenantStatut.actif,
      classeId: 'phase-fcb',
      promotionId: 'promo-37',
    );

    Future<void> monter(WidgetTester tester) async {
      tester.view.physicalSize = const Size(1400, 2600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        const ProviderScope(
          child: MaterialApp(
            home: Scaffold(body: MaSituationVue(apprenant: eleve)),
          ),
        ),
      );
      await tester.pump();
    }

    testWidgets('ses rubriques sont là, et elles portent des faits', (
      tester,
    ) async {
      await monter(tester);
      // « Mon avancement » était ici jusqu'au 01/12/2026 ; il est passé au
      // tableau de bord, et c'est le groupe suivant qui le garde. Un élève
      // qui veut savoir où il en est ouvre l'accueil, il ne va pas le
      // chercher derrière sa fiche.
      expect(find.text('Mon assiduité'), findsOneWidget);
      expect(find.text('Ma fiche'), findsOneWidget);
      expect(find.text('KOUAME Yao'), findsOneWidget);
      expect(find.text('37-0412'), findsOneWidget);
    });

    // L'épreuve qui compte. Chacun de ces intitulés est une section de la
    // fiche des cadres : si l'un reparaît ici, c'est qu'on a réemployé cette
    // fiche, ou recopié une de ses sections sans se le demander.
    testWidgets('aucun jugement, aucune note, aucune donnée de santé', (
      tester,
    ) async {
      await monter(tester);
      for (final interdit in [
        'Notes',
        'Statistiques personnelles',
        'Contrôle continu',
        'Examen',
        'Appréciations',
        'Locaux disciplinaires',
        'Consultations médicales',
        'Antécédents médicaux',
        'Filiation',
        'Solde et régie',
        'Dossier de pension',
        'Décorations',
        'Mouvements',
        'Observations',
      ]) {
        expect(
          find.text(interdit),
          findsNothing,
          reason: '« $interdit » n’a pas à paraître dans l’espace de l’élève',
        );
      }
    });

    // La garde : rien d'écrivable. Un bouton d'action trahirait un copier-
    // coller depuis la fiche des cadres, où ils sont nombreux.
    testWidgets('rien ne s’y modifie', (tester) async {
      await monter(tester);
      expect(find.byType(TextField), findsNothing);
      expect(find.byType(ElevatedButton), findsNothing);
      expect(find.byIcon(Icons.edit_outlined), findsNothing);
      expect(find.byIcon(Icons.delete_outline), findsNothing);
    });

    // Un champ que l'école ne renseigne pas ne doit pas laisser un tiret :
    // une fiche criblée de vides donne l'impression d'un dossier mal tenu.
    testWidgets('un champ vide ne laisse pas de trace', (tester) async {
      await monter(tester);
      expect(find.text('Téléphone'), findsNothing);
      expect(find.text('Courriel'), findsNothing);
      expect(find.text('Matricule'), findsOneWidget);
    });
  });

  // -------------------------------------------------------------------------
  // Le tableau de bord.
  //
  // C'est l'écran le plus exposé de l'espace élève. Il ne liste pas : il
  // **résume**, et un résumé appelle un chiffre unique. Le jour où quelqu'un
  // voudra « donner à l'élève une idée de son niveau », c'est ici qu'il
  // ajoutera la ligne — pas dans la fiche, pas dans la liste des devoirs.
  //
  // On le monte entier, avec des providers factices, plutôt que d'éprouver
  // seulement `orientationsDeLeleve` : la logique est déjà tenue par
  // `test/orientations_eleve_test.dart`, et ce qui manquerait alors est
  // exactement ce qui se passe entre la logique et l'écran.
  group('le tableau de bord', () {
    const eleve = Apprenant(
      id: 'app-1',
      divisionId: 'div-dfi',
      type: ApprenantType.eleve,
      matricule: '37-0412',
      nom: 'KOUAME',
      prenom: 'Yao',
      statut: ApprenantStatut.actif,
      classeId: 'phase-fcb',
      promotionId: 'promo-37',
    );

    Cours ressource(String id, TypeRessource type, {DateTime? remise}) => Cours(
      id: id,
      divisionId: 'div-dfi',
      classeId: 'phase-fcb',
      type: type,
      titre: 'Ressource $id',
      createdAt: DateTime(2026, 11, 28),
      dateRemise: remise,
      fichierPath: type == TypeRessource.devoir ? null : 'docs/$id.pdf',
    );

    Future<void> monter(
      WidgetTester tester, {
      List<Cours> ressources = const [],
      List<MaComposition> compositions = const [],
      List<Absence> absences = const [],
      List<NiveauParMatiere> niveaux = const [],
      List<CourbeNiveau> courbes = const [],
      // Ces deux listes étaient codées vides, si bien qu'aucune épreuve ne
      // pouvait voir les pastilles de l'en-tête. Elles s'ouvrent ici.
      List<Division> divisions = const [],
      List<Classe> classes = const [],
    }) async {
      tester.view.physicalSize = const Size(1200, 4200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            mesRessourcesProvider.overrideWith((ref) async => ressources),
            espaceEleveRepositoryProvider.overrideWithValue(
              _DepotFactice(
                compositions: compositions,
                niveaux: niveaux,
                courbes: courbes,
              ),
            ),
            absencesByApprenantProvider.overrideWith(
              (ref, _) async => absences,
            ),
            permissionsByApprenantProvider.overrideWith(
              (ref, _) async => const <Permission>[],
            ),
            divisionsProvider.overrideWith((ref) async => divisions),
            classesListProvider.overrideWith((ref) async => classes),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: TableauDeBordVue(apprenant: eleve, onAller: (_) {}),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('il dit d’abord ce qu’il y a à faire', (tester) async {
      await monter(
        tester,
        ressources: [
          ressource('d1', TypeRessource.devoir, remise: DateTime(2026, 11, 1)),
        ],
      );
      expect(find.text('À faire maintenant'), findsOneWidget);
      expect(find.textContaining('dépassé'), findsOneWidget);
    });

    testWidgets('il porte les quatre sections annoncées', (tester) async {
      await monter(tester, ressources: [ressource('c1', TypeRessource.cours)]);
      expect(find.text('À faire maintenant'), findsOneWidget);
      expect(find.text('Mon niveau par matière'), findsOneWidget);
      expect(find.text('Mon avancement'), findsOneWidget);
      expect(find.text('Mes statistiques'), findsOneWidget);
    });

    // La garde contre le retour du pourcentage. L'ecole a retire le
    // 11/12/2026 l'anneau « 50 % remis » et la phrase « N copie(s)
    // remise(s)… la correction revient a vos instructeurs ».
    //
    // Le pourcentage comptait des copies, pas des points — mais c'etait le
    // PREMIER chiffre de l'ecran, en gros, sur fond sombre, a cote du nom de
    // l'eleve. Il se lisait comme une note, et sa legende ne se lisait pas.
    testWidgets('l’en-tête ne porte aucun pourcentage', (tester) async {
      await monter(
        tester,
        ressources: [
          ressource('d1', TypeRessource.devoir),
          ressource('d2', TypeRessource.devoir),
        ],
        compositions: [
          MaComposition(devoirId: 'd1', remisLe: DateTime(2026, 11, 29)),
        ],
      );

      final textes = tester
          .widgetList<Text>(find.byType(Text))
          .map((t) => t.data ?? '')
          .join(' | ');

      expect(textes, isNot(contains('%')));
      expect(textes, isNot(contains('copie(s) remise(s)')));
      expect(textes, isNot(contains('instructeurs')));
      // La garde de la garde : l'en-tête doit bien s'être construit.
      expect(find.text('Yao KOUAME'), findsOneWidget);
    });

    // La garde contre le retour du menu. « Accès direct » doublait la barre
    // du bas ; l'école l'a retiré le 11/12/2026. Ces trois libellés
    // n'appartenaient qu'à lui : s'ils reparaissent sur le tableau de bord,
    // c'est qu'on l'a remis sans le décider.
    testWidgets('le menu en double ne reparaît pas', (tester) async {
      await monter(tester, ressources: [ressource('c1', TypeRessource.cours)]);
      expect(find.text('Accès direct'), findsNothing);
      expect(find.text('Mes cours'), findsNothing);
      expect(find.text('Mes exercices'), findsNothing);
      expect(find.text('Mes devoirs'), findsNothing);
    });

    // La rubrique ne parle que des devoirs. Un cours déposé et un exercice
    // disponible ne doivent rien y mettre : seule la mention « aucun devoir
    // à rendre » reste.
    testWidgets('à faire maintenant ne porte que des devoirs', (tester) async {
      await monter(
        tester,
        ressources: [
          ressource('c1', TypeRessource.cours),
          ressource('e1', TypeRessource.exercice),
        ],
        absences: [
          Absence(
            id: 'a1',
            apprenantId: 'app-1',
            divisionId: 'div-dfi',
            classeId: 'phase-fcb',
            dateDebut: DateTime(2026, 11, 20),
            justifiee: false,
          ),
        ],
      );

      expect(find.text('Aucun devoir à rendre'), findsOneWidget);
      expect(find.textContaining('absence'), findsNothing);
      expect(find.textContaining('déposé'), findsNothing);
    });

    // Les courbes : elles se dessinent, et elles ne portent aucun chiffre
    // tiré d'une note — l'axe est étiqueté en mots.
    testWidgets('mon avancement trace la courbe du palier', (tester) async {
      await monter(
        tester,
        ressources: [ressource('c1', TypeRessource.cours)],
        courbes: courbesDeNiveau([
          // La générale arrive bel et bien du serveur. C'est l'écran qui
          // l'écarte, et c'est cela qu'on éprouve ici.
          {'rang': 1, 'niveau_atteint': 'faible'},
          {'rang': 2, 'niveau_atteint': 'moyen'},
          {'matiere_nom': 'TOPOGRAPHIE', 'rang': 1, 'niveau_atteint': 'faible'},
          {'matiere_nom': 'TOPOGRAPHIE', 'rang': 2, 'niveau_atteint': 'moyen'},
          {'matiere_nom': 'SECOURISME', 'rang': 1, 'niveau_atteint': 'fort'},
        ]),
      );

      expect(
        find.text('Toutes matières'),
        findsNothing,
        reason:
            'la courbe générale moyennait tout et ne changeait de palier '
            "qu'une fois sur quarante contrôles ; une ligne plate au-dessus "
            "de courbes vivantes se lit comme une panne, elle a quitté "
            "l'écran le 11/12/2026",
      );
      expect(find.text('TOPOGRAPHIE'), findsOneWidget);
      expect(find.text('SECOURISME'), findsOneWidget);
      expect(find.text('Acquis'), findsWidgets);
      // Le sens de la générale n'est pas perdu : il est dit en mots, dans
      // l'appoint du titre de section.
      expect(find.textContaining('En progression'), findsWidgets);
      // Un seul point ne dessine pas de courbe : la matière le dit.
      expect(find.textContaining('Un seul contrôle'), findsOneWidget);
    });

    // L'ÉPREUVE QUI TIENT LA RÈGLE DU TRACÉ.
    //
    // Le 11/12/2026 le tracé est passé de l'escalier à la courbe, à la demande
    // de l'école. Ce qui interdisait l'escalier n'était pas la forme du trait
    // — une interpolation entre deux points ne porte rien que ces deux points
    // ne disent déjà — mais LA HAUTEUR DES POINTS. Une hauteur continue, qui
    // suivrait la moyenne, s'inverse et rend la note.
    //
    // Cette épreuve lit donc le graphe lui-même, pas son apparence : aucune
    // ordonnée en dehors de 1, 2, 3, et le garde-fou de dépassement armé —
    // sans lui une Bézier sort des bornes et dessine une quatrième hauteur.
    testWidgets('la courbe ne porte que trois hauteurs', (tester) async {
      await monter(
        tester,
        courbes: courbesDeNiveau([
          for (var rang = 1; rang <= 6; rang++)
            {
              'matiere_nom': 'TOPOGRAPHIE',
              'rang': rang,
              'niveau_atteint': ['faible', 'moyen', 'fort'][rang % 3],
            },
        ]),
      );

      final graphe = tester.widget<LineChart>(find.byType(LineChart).first);
      final trace = graphe.data.lineBarsData.first;

      expect(
        trace.spots.map((point) => point.y),
        everyElement(isIn(<double>[1, 2, 3])),
        reason:
            'une ordonnée intermédiaire serait une moyenne déguisée : '
            'les points portent `hauteur`, qui ne vaut que 1, 2 ou 3',
      );
      expect(
        trace.preventCurveOverShooting,
        isTrue,
        reason:
            'sans ce garde-fou la Bézier dépasse les bornes et montre '
            'une hauteur qui n\'existe pas',
      );
      expect(
        find.text('Moyen'),
        findsWidgets,
        reason: "l'axe se lit en mots ; un chiffre se prendrait pour une note",
      );
    });

    // LA FENÊTRE DE NEUF CONTRÔLES.
    //
    // Au-delà, le graphe doit S'ÉTENDRE et coulisser, pas se comprimer :
    // quarante points écrasés dans la largeur d'un téléphone ne font plus
    // une courbe. Le seul `SingleChildScrollView` de cet écran est celui du
    // tracé — le corps de la page est un `ListView` —, donc sa présence
    // au-dessus du graphe dit exactement si le coulissement est armé.
    testWidgets('au-delà de neuf contrôles la courbe coulisse', (tester) async {
      Future<void> avec(int nombre) => monter(
        tester,
        courbes: courbesDeNiveau([
          for (var rang = 1; rang <= nombre; rang++)
            {
              'matiere_nom': 'TOPOGRAPHIE',
              'rang': rang,
              'niveau_atteint': 'moyen',
            },
        ]),
      );

      final coulisse = find.ancestor(
        of: find.byType(LineChart),
        matching: find.byType(SingleChildScrollView),
      );

      await avec(9);
      expect(
        coulisse,
        findsNothing,
        reason: "neuf contrôles tiennent à l'écran : rien à faire coulisser",
      );

      await avec(10);
      expect(
        coulisse,
        findsOneWidget,
        reason: 'le dixième contrôle déborde la fenêtre : le graphe coulisse',
      );
    });

    // LA PASTILLE DE PHASE, celle qui disait « FCB », a quitté l'en-tête le
    // 11/12/2026 : l'élève sait dans quelle phase il est. Celle de division
    // reste. L'épreuve sert les deux listes pour de vrai — avant ce jour le
    // harnais les servait vides, donc rien ne pouvait être vérifié ici.
    testWidgets("l'en-tête nomme la division, jamais la phase", (tester) async {
      await monter(
        tester,
        divisions: const [
          Division(id: 'div-dfi', code: 'DFI', nom: 'FORMATION INITIALE'),
        ],
        classes: const [
          Classe(
            id: 'phase-fcb',
            divisionId: 'div-dfi',
            type: ClasseType.phase,
            nom: 'FCB',
          ),
        ],
      );

      expect(
        find.text('FCB'),
        findsNothing,
        reason: "la phase ne s'affiche plus dans l'en-tête de l'élève",
      );
      expect(
        find.text('FORMATION INITIALE'),
        findsOneWidget,
        reason: 'la division reste : elle situe l\'élève dans l\'école',
      );
    });

    // L'épreuve qui compte. Tout ce qui s'affiche doit être un dénombrement.
    testWidgets('aucune note, aucune moyenne, aucun rang', (tester) async {
      await monter(
        tester,
        ressources: [
          ressource('c1', TypeRessource.cours),
          ressource('e1', TypeRessource.exercice),
          ressource('d1', TypeRessource.devoir, remise: DateTime(2026, 12, 20)),
          ressource('d2', TypeRessource.devoir),
        ],
        compositions: [
          MaComposition(devoirId: 'd1', remisLe: DateTime(2026, 11, 29)),
        ],
        absences: [
          Absence(
            id: 'a1',
            apprenantId: 'app-1',
            divisionId: 'div-dfi',
            classeId: 'phase-fcb',
            dateDebut: DateTime(2026, 11, 20),
            justifiee: false,
          ),
        ],
      );

      final textes = tester
          .widgetList<Text>(find.byType(Text))
          .map((t) => (t.data ?? '').toLowerCase())
          .join(' | ');

      for (final interdit in [
        'moyenne',
        'note',
        'rang',
        'classement',
        'sur 20',
        'coefficient',
      ]) {
        expect(
          textes.contains(interdit),
          isFalse,
          reason:
              '« $interdit » paraît dans le tableau de bord. La règle de '
              'l’école est que l’élève voit des faits dénombrables, pas un '
              'chiffre tiré de ses notes.\nTexte affiché = $textes',
        );
      }

      // La garde de la garde : si la vue ne s'était pas construite, la
      // boucle ci-dessus passerait au vert sur une chaîne vide.
      expect(textes, contains('à faire maintenant'));
      expect(textes, contains('mon avancement'));
    });

    // Rien d'écrivable : le tableau de bord ne modifie aucune donnée. Un
    // champ de saisie trahirait un copier-coller depuis un écran de cadre.
    testWidgets('rien ne s’y modifie', (tester) async {
      await monter(tester, ressources: [ressource('c1', TypeRessource.cours)]);
      expect(find.byType(TextField), findsNothing);
    });
  });
}
