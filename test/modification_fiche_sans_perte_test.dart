// Corriger une fiche ne doit rien effacer de ce qu'elle ne montre pas.
//
// L'HISTOIRE. Le brouillon que la boîte construit porte toutes les colonnes :
// celles qu'elle ne remplit pas valent `null`. Envoyé tel quel en
// modification, il écrasait l'état nominatif entier d'un militaire — une
// correction de numéro de téléphone suffisait à le vider. Personne ne s'en
// apercevait : la boîte annonçait « Modifications enregistrées », et les
// lignes effacées ne se relisaient que sur la fiche, plus tard. D'où le
// partage des colonnes : `colonnesDeLaFiche` part en base, `colonnesDeCarriere`
// reste en place.
//
// CE QUI A CHANGÉ. La boîte tient maintenant l'état nominatif — catégorie,
// mécano, dates de carrière, emploi tenu, diplômes militaires, régies,
// observations — dans une étape « Carrière militaire » qui ne paraît que sur
// une fiche de personnel. Ces colonnes sont donc passées du côté fiche, et
// partent en base à chaque modification.
//
// LE DANGER QUE CELA CRÉE, ET QUE CES ÉPREUVES GARDENT. Une fiche d'élève ou
// de stagiaire n'a pas cette étape. Si la boîte ne préremplissait pas ces
// champs — ce qu'elle fait quelle que soit la fiche —, corriger le téléphone
// d'un stagiaire porteur d'un état nominatif le viderait, par la porte même
// qu'on avait fermée.
//
// L'AFFECTATION, OUVERTE LE 19 DÉCEMBRE 2026. La position statutaire, le
// service, l'unité et la date d'arrivée dans l'unité se saisissent aussi :
// l'école veut corriger chaque colonne de l'état sur la fiche. Ils suivent
// la même règle — préremplis, et réécrits à l'identique quand personne n'y
// touche. Les diplômes, militaires et civils, sont une liste : la boîte la
// relit et la renvoie entière.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:sig_ensoa/modules/scolarite/features/apprenants/data/apprenants_repository.dart';
import 'package:sig_ensoa/modules/scolarite/features/apprenants/providers/apprenants_providers.dart';
import 'package:sig_ensoa/modules/scolarite/features/apprenants/register_apprenant_dialog.dart';
import 'package:sig_ensoa/modules/scolarite/models/apprenant.dart';
import 'package:sig_ensoa/modules/scolarite/models/classe.dart';
import 'package:sig_ensoa/modules/scolarite/models/diplome_personnel.dart';
import 'package:sig_ensoa/modules/scolarite/models/division.dart';

const _commandement = Division(
  id: 'd4',
  code: codeDivisionCommandement,
  nom: 'Division de Commandement et Logistique',
);

const _divisionDesStages = Division(
  id: 'd2',
  code: 'DS',
  nom: 'Division des Stages',
);

/// Un stage en cours. Sans promotion : une fiche de stagiaire n'en a pas, et
/// c'est elle qui ferait chercher des sections au réseau.
const _stage = Classe(
  id: 'c9',
  divisionId: 'd2',
  type: ClasseType.stage,
  nom: 'STAGE ARMURIER',
);

/// L'état nominatif tel que l'import du classeur de la DORH le laisse.
const _etatNominatif = <String, dynamic>{
  'categorie': 'SOF',
  'code_grade': 42,
  'numero_mecano': '987654',
  'date_debut_service': '2002-10-01',
  'date_nomination': '2019-01-01',
  'date_retraite': '2032-04-12',
  'emploi_tenu': 'CHEF DE SECTION',
  'diplome_militaire': 'CM1',
  'diplome_militaire_obtenu_le': '2015-06-30',
  'diplome_civil': 'BAC A2',
  'domaine': 'INFANTERIE',
  'regie_dorh': 'ABIDJAN',
  'regie_solde': 'SOLDE ABIDJAN',
  'matricule_solde': '555444',
  'observations': 'Mis en route le 12/01/2026',
  // --- Ce que les mouvements écrivent, et que la boîte corrige ----------
  'position_statutaire': 'PERSONNEL AU SERVICE',
  'service_affectation': 'ENSOA/BRH',
  'unite': 'ENSOA',
  'date_arrivee_unite': '2023-09-01',
};

/// Ses diplômes, tels que la base les rend.
final _sesDiplomes = [
  DiplomePersonnel(
    id: 'dp1',
    nature: NatureDiplome.militaire,
    intitule: 'BMS1',
    obtenuLe: DateTime(2020, 7, 1),
  ),
  DiplomePersonnel(
    id: 'dp2',
    nature: NatureDiplome.militaire,
    intitule: 'CM1',
    obtenuLe: DateTime(2015, 6, 30),
  ),
  const DiplomePersonnel(
    id: 'dp3',
    nature: NatureDiplome.civil,
    intitule: 'BAC A2',
  ),
];

/// Un adjudant de l'école : sa carrière est renseignée de bout en bout.
final _adjudant = Apprenant.fromJson({
  'id': 'a1',
  'division_id': 'd4',
  'type': 'personnel',
  'nom': 'KONE',
  'prenom': 'ALI',
  'statut': 'actif',
  'matricule': '123456',
  'grade': 'ADJ',
  'sexe': 'M',
  'telephone': '0102030405',
  'date_naissance': '1980-04-12',
  'lieu_naissance': 'BOUAKE',
  ..._etatNominatif,
});

/// Le même homme, mais inscrit à un stage : sa fiche relève de la Scolarité
/// et n'ouvre pas l'étape « Carrière militaire ». Son état nominatif doit
/// survivre quand même.
final _stagiaire = Apprenant.fromJson({
  'id': 'a2',
  'division_id': 'd2',
  'classe_id': 'c9',
  'type': 'stagiaire',
  'nom': 'TRAORE',
  'prenom': 'SEYDOU',
  'statut': 'actif',
  'matricule': '654321',
  'grade': 'SGT',
  'telephone': '0506070809',
  ..._etatNominatif,
});

/// Un dépôt qui ne parle à personne : il retient le brouillon qu'on lui
/// demande d'enregistrer, pour qu'on puisse lire ce qui serait parti en base.
class _DepotTemoin extends ApprenantsRepository {
  ApprenantDraft? modification;

  @override
  Future<List<String>> fetchDiplomes(String apprenantId) async => const [];

  @override
  Future<List<DiplomePersonnel>> fetchDiplomesPersonnel(
    String apprenantId,
  ) async => _sesDiplomes;

  @override
  Future<void> updateApprenant(String apprenantId, ApprenantDraft draft) async {
    modification = draft;
  }
}

/// Ce que `ApprenantsRepository.updateApprenant` envoie réellement à
/// PostgREST pour une modification de fiche. L'épreuve lit la même méthode
/// que le dépôt : si l'une change, l'autre suit.
Map<String, dynamic> _ceQuiPartEnBase(ApprenantDraft draft) =>
    draft.toUpdateJson();

/// Ouvre la boîte sur une fiche et la traverse jusqu'au bout, comme le fait
/// un agent venu corriger une seule rubrique.
Future<_DepotTemoin> _modifierLaFiche(
  WidgetTester tester, {
  Apprenant? fiche,
  Division division = _commandement,
  Classe? classe,
  Future<void> Function(WidgetTester tester)? surLaPremiereEtape,
}) async {
  tester.view.physicalSize = const Size(1600, 2000);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);

  final depot = _DepotTemoin();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [apprenantsRepositoryProvider.overrideWithValue(depot)],
      child: MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => ElevatedButton(
              onPressed: () => showRegisterApprenantDialog(
                context,
                division: division,
                // Pas de phase ni de stage : c'est ce qui fait du personnel.
                classe: classe,
                existing: fiche ?? _adjudant,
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

  // La correction se fait sur l'étape ouverte : une étape repliée n'est plus
  // dans l'arbre, ses champs ne se trouvent plus.
  if (surLaPremiereEtape != null) await surLaPremiereEtape(tester);

  // On avance tant qu'il reste une étape devant.
  while (find.text('Suivant').evaluate().isNotEmpty) {
    await tester.tap(find.text('Suivant'));
    await tester.pumpAndSettle();
  }
  await tester.tap(find.text('Enregistrer les modifications'));
  await tester.pumpAndSettle();

  expect(
    depot.modification,
    isNotNull,
    reason: 'la boîte n\'a pas demandé la modification',
  );
  return depot;
}

/// Ce que l'état nominatif doit valoir en base après une traversée sans
/// retouche — c'est-à-dire ce qu'il valait avant.
void _carriereIntacte(Map<String, dynamic> envoye) {
  expect(envoye['categorie'], 'SOF');
  expect(envoye['code_grade'], 42);
  expect(envoye['numero_mecano'], '987654');
  expect(envoye['date_debut_service'], '2002-10-01');
  expect(envoye['date_nomination'], '2019-01-01');
  expect(envoye['date_retraite'], '2032-04-12');
  expect(envoye['emploi_tenu'], 'CHEF DE SECTION');
  expect(envoye['diplome_militaire'], 'CM1');
  expect(envoye['diplome_militaire_obtenu_le'], '2015-06-30');
  expect(envoye['diplome_civil'], 'BAC A2');
  expect(envoye['domaine'], 'INFANTERIE');
  expect(envoye['regie_dorh'], 'ABIDJAN');
  expect(envoye['regie_solde'], 'SOLDE ABIDJAN');
  expect(envoye['matricule_solde'], '555444');
  expect(envoye['observations'], 'Mis en route le 12/01/2026');
  expect(envoye['position_statutaire'], 'PERSONNEL AU SERVICE');
  expect(envoye['service_affectation'], 'ENSOA/BRH');
  expect(envoye['unite'], 'ENSOA');
  expect(envoye['date_arrivee_unite'], '2023-09-01');
}

void main() {
  group('modifier une fiche de personnel', () {
    testWidgets('réécrit son état nominatif à l\'identique', (tester) async {
      // La boîte le tient désormais : il part en base. Ce qu'on exige, c'est
      // qu'il y parte INCHANGÉ quand personne n'y a touché — le prérremplissage
      // est tout ce qui sépare « corriger un téléphone » de « vider une
      // carrière ».
      final depot = await _modifierLaFiche(tester);
      _carriereIntacte(_ceQuiPartEnBase(depot.modification!));
    });

    testWidgets('ne touche pas à ce qu\'elle ne tient pas', (tester) async {
      final depot = await _modifierLaFiche(tester);
      final envoye = _ceQuiPartEnBase(depot.modification!);

      // Titre de nouvel affecté, vieux contact : la boîte n'en sait rien,
      // elle n'a donc rien à en dire. Les laisser passer à `null` est ce qui
      // effaçait la carrière.
      for (final colonne in ApprenantDraft.colonnesDeCarriere) {
        expect(
          envoye.containsKey(colonne),
          isFalse,
          reason:
              '$colonne part en base alors que la boîte ne la tient pas : '
              'sa valeur serait effacée',
        );
      }
    });

    testWidgets('enregistre bien ce qu\'elle tient, effacement compris', (
      tester,
    ) async {
      final depot = await _modifierLaFiche(
        tester,
        // L'agent vide le numéro de téléphone : c'est une rubrique de la
        // fiche, l'effacement doit bien arriver en base.
        surLaPremiereEtape: (tester) async {
          await tester.enterText(
            find.widgetWithText(TextFormField, _adjudant.telephone!),
            '',
          );
          await tester.pump();
        },
      );
      final envoye = _ceQuiPartEnBase(depot.modification!);

      expect(envoye['nom'], 'KONE');
      expect(envoye['prenom'], 'ALI');
      expect(envoye['matricule'], '123456');
      expect(envoye['lieu_naissance'], 'BOUAKE');
      expect(envoye['date_naissance'], '1980-04-12');
      // Une rubrique de la fiche qu'on vide doit bien se vider : ces
      // colonnes-là, la boîte les tient, `null` y est une décision.
      expect(envoye.containsKey('telephone'), isTrue);
      expect(envoye['telephone'], isNull);
      // Et vider le téléphone ne touche toujours pas à la carrière.
      _carriereIntacte(envoye);
    });

    testWidgets('corrige un emploi tenu mal saisi', (tester) async {
      // La raison d'être de l'étape : jusqu'ici, une donnée fausse venue du
      // classeur de la DORH ne se reprenait qu'en réimportant tout.
      final depot = await _modifierLaFiche(
        tester,
        surLaPremiereEtape: (tester) async {
          await tester.tap(find.text('Suivant'));
          await tester.pumpAndSettle();
          expect(find.text('Carrière militaire'), findsWidgets);
          await tester.enterText(
            find.widgetWithText(TextFormField, 'CHEF DE SECTION'),
            'CHEF DE GROUPE',
          );
          await tester.pump();
        },
      );

      expect(
        _ceQuiPartEnBase(depot.modification!)['emploi_tenu'],
        'CHEF DE GROUPE',
      );
    });

    testWidgets('corrige l\'unité et le service', (tester) async {
      // Ouverts à la saisie le 19 décembre 2026 : « que toutes les colonnes
      // apparaissent sur la fiche et que leur modification soit possible ».
      final depot = await _modifierLaFiche(
        tester,
        surLaPremiereEtape: (tester) async {
          await tester.tap(find.text('Suivant'));
          await tester.pumpAndSettle();
          await tester.enterText(
            find.widgetWithText(TextFormField, 'ENSOA/BRH'),
            'ccas/ensoa',
          );
          await tester.pump();
        },
      );
      final envoye = _ceQuiPartEnBase(depot.modification!);
      expect(envoye['service_affectation'], 'CCAS/ENSOA');
      expect(envoye['unite'], 'ENSOA');
    });

    testWidgets('renvoie tous ses diplômes, militaires et civils', (
      tester,
    ) async {
      final depot = await _modifierLaFiche(tester);
      final diplomes = depot.modification!.diplomesPersonnel;
      expect(diplomes, isNotNull);
      expect(
        [for (final d in diplomes!) d.intitule],
        ['BMS1', 'CM1', 'BAC A2'],
      );
      expect(diplomes[1].obtenuLe, DateTime(2015, 6, 30));
      expect(diplomes[2].nature, NatureDiplome.civil);
    });

    testWidgets('ajoute un second diplôme civil', (tester) async {
      final depot = await _modifierLaFiche(
        tester,
        surLaPremiereEtape: (tester) async {
          // Jusqu'à l'étape Formation.
          while (find.text('Ajouter un diplôme civil').evaluate().isEmpty) {
            await tester.tap(find.text('Suivant'));
            await tester.pumpAndSettle();
          }
          await tester.ensureVisible(find.text('Ajouter un diplôme civil'));
          await tester.pumpAndSettle();
          await tester.tap(find.text('Ajouter un diplôme civil'));
          await tester.pumpAndSettle();
          await tester.enterText(
            find.widgetWithText(TextFormField, 'Diplôme civil').last,
            'LICENCE DROIT',
          );
          await tester.pump();
        },
      );
      final civils = [
        for (final d in depot.modification!.diplomesPersonnel!)
          if (d.nature == NatureDiplome.civil) d.intitule,
      ];
      expect(civils, ['BAC A2', 'LICENCE DROIT']);
    });
  });

  group('modifier la fiche d\'un stagiaire', () {
    testWidgets('n\'ouvre pas l\'étape de carrière', (tester) async {
      // Tout ce qui relève du bureau RH — carrière, mouvements — se tient
      // hors de la Scolarité, qui ne connaît que les élèves et les
      // stagiaires.
      await _modifierLaFiche(
        tester,
        fiche: _stagiaire,
        division: _divisionDesStages,
        classe: _stage,
        surLaPremiereEtape: (tester) async {
          expect(find.text('Carrière militaire'), findsNothing);
          expect(find.text('Solde et régie'), findsNothing);
        },
      );
    });

    testWidgets('ne vide pas son état nominatif pour autant', (tester) async {
      // L'étape ne paraît pas, mais les champs sont préremplis : le
      // brouillon les réécrit à l'identique. Sans ce report, la panne
      // d'origine reviendrait par cette porte-ci.
      final depot = await _modifierLaFiche(
        tester,
        fiche: _stagiaire,
        division: _divisionDesStages,
        classe: _stage,
      );
      _carriereIntacte(_ceQuiPartEnBase(depot.modification!));
    });
  });

  group('le partage des colonnes', () {
    test('aucune colonne n\'échappe au classement', () {
      final toutes = ApprenantDraft(
        divisionId: 'd4',
        classeId: null,
        type: 'personnel',
        nom: 'KONE',
        prenom: 'ALI',
      ).toInsertJson().keys.toSet();

      final classees = {
        ...ApprenantDraft.colonnesDeLaFiche,
        ...ApprenantDraft.colonnesDeCarriere,
      };

      // Une colonne ajoutée à `toInsertJson` sans être rangée d'un côté ou de
      // l'autre repartirait en silence — c'est exactement la panne qu'on
      // vient de corriger.
      expect(
        toutes.difference(classees),
        isEmpty,
        reason: 'colonnes non classées : à ranger côté fiche ou côté carrière',
      );
      expect(
        classees.difference(toutes),
        isEmpty,
        reason: 'colonnes classées qui n\'existent plus dans l\'écriture',
      );
      expect(
        ApprenantDraft.colonnesDeLaFiche.intersection(
          ApprenantDraft.colonnesDeCarriere,
        ),
        isEmpty,
        reason: 'une colonne ne peut pas être des deux côtés',
      );
      // L'affectation se corrige sur la fiche depuis le 19 décembre 2026.
      expect(
        ApprenantDraft.colonnesDeLaFiche,
        containsAll(<String>[
          'position_statutaire',
          'service_affectation',
          'unite',
          'date_arrivee_unite',
        ]),
      );
    });
  });

  group('l\'import de l\'état nominatif', () {
    // L'import, lui, écrit légitimement toute la carrière : c'est sa raison
    // d'être. Il passe par `createApprenant`, donc par `toInsertJson`, que la
    // correction ne touche pas.
    test('écrit toujours toutes les colonnes', () {
      final json = const ApprenantDraft(
        divisionId: 'd4',
        classeId: null,
        type: 'personnel',
        nom: 'KONE',
        prenom: 'ALI',
        positionStatutaire: 'PERSONNEL AU SERVICE',
        serviceAffectation: 'ENSOA/BRH',
        unite: 'ENSOA',
        emploiTenu: 'CHEF DE SECTION',
        categorie: 'SOF',
        codeGrade: 42,
        numeroMecano: '987654',
        diplomeMilitaire: 'CM1',
        diplomeCivil: 'BAC A2',
        domaine: 'INFANTERIE',
        regieDorh: 'ABIDJAN',
        regieSolde: 'SOLDE ABIDJAN',
        matriculeSolde: '555444',
        observations: 'Mis en route le 12/01/2026',
      ).toInsertJson();

      expect(json['position_statutaire'], 'PERSONNEL AU SERVICE');
      expect(json['service_affectation'], 'ENSOA/BRH');
      expect(json['unite'], 'ENSOA');
      expect(json['emploi_tenu'], 'CHEF DE SECTION');
      expect(json['categorie'], 'SOF');
      expect(json['code_grade'], 42);
      expect(json['numero_mecano'], '987654');
      expect(json['diplome_militaire'], 'CM1');
      expect(json['diplome_civil'], 'BAC A2');
      expect(json['domaine'], 'INFANTERIE');
      expect(json['regie_dorh'], 'ABIDJAN');
      expect(json['regie_solde'], 'SOLDE ABIDJAN');
      expect(json['matricule_solde'], '555444');
      expect(json['observations'], 'Mis en route le 12/01/2026');
      // Et il crée des fiches : rien ne doit lui retirer une colonne.
      expect(json.keys.toSet(), hasLength(greaterThan(40)));
    });
  });
}
