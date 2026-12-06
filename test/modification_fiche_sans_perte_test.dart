// Corriger une fiche ne doit rien effacer de ce qu'elle ne montre pas.
//
// La boîte « Modifier » reprend les rubriques de la fiche signalétique :
// identité, filiation, urgence, santé, formation civile. Elle ne tient AUCUNE
// rubrique de l'état nominatif de la DORH — position statutaire, service,
// unité, emploi tenu, mécano, dates de carrière, régies, solde. Celles-là
// n'arrivent que par l'import de l'état nominatif (Excel) et par les
// déclencheurs qui suivent les mouvements du personnel.
//
// Or le brouillon qu'elle construit porte, lui, toutes les colonnes : celles
// qu'elle ne remplit pas valent `null`. Envoyé tel quel en modification, il
// écrasait l'état nominatif entier d'un militaire — une correction de numéro
// de téléphone suffisait à le vider. Personne ne s'en apercevait : la boîte
// annonçait « Modifications enregistrées », et les lignes effacées ne se
// relisaient que sur sa fiche, plus tard.
//
// Ce qu'on garde ici sous contrôle : ce que la modification écrit réellement
// en base, et le fait qu'aucune colonne n'échappe au classement — toute
// colonne nouvelle doit être rangée du côté de la fiche ou du côté de la
// carrière, sans quoi l'épreuve tombe.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:sig_ensoa/modules/scolarite/features/apprenants/data/apprenants_repository.dart';
import 'package:sig_ensoa/modules/scolarite/features/apprenants/providers/apprenants_providers.dart';
import 'package:sig_ensoa/modules/scolarite/features/apprenants/register_apprenant_dialog.dart';
import 'package:sig_ensoa/modules/scolarite/models/apprenant.dart';
import 'package:sig_ensoa/modules/scolarite/models/division.dart';

const _commandement = Division(
  id: 'd4',
  code: codeDivisionCommandement,
  nom: 'Division de Commandement et Logistique',
);

/// Un adjudant de l'école tel que l'import de l'état nominatif l'a laissé :
/// sa carrière est renseignée de bout en bout.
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
  // --- L'état nominatif, que la boîte « Modifier » ne tient pas -----------
  'position_statutaire': 'PERSONNEL AU SERVICE',
  'service_affectation': 'ENSOA/BRH',
  'unite': 'ENSOA',
  'emploi_tenu': 'CHEF DE SECTION',
  'categorie': 'SOF',
  'code_grade': 42,
  'numero_mecano': '987654',
  'date_debut_service': '2002-10-01',
  'date_nomination': '2019-01-01',
  'date_retraite': '2032-04-12',
  'diplome_militaire': 'CM1',
  'diplome_militaire_obtenu_le': '2015-06-30',
  'diplome_civil': 'BAC A2',
  'domaine': 'INFANTERIE',
  'regie_dorh': 'ABIDJAN',
  'regie_solde': 'SOLDE ABIDJAN',
  'matricule_solde': '555444',
  'observations': 'Mis en route le 12/01/2026',
});

/// Un dépôt qui ne parle à personne : il retient le brouillon qu'on lui
/// demande d'enregistrer, pour qu'on puisse lire ce qui serait parti en base.
class _DepotTemoin extends ApprenantsRepository {
  ApprenantDraft? modification;

  @override
  Future<List<String>> fetchDiplomes(String apprenantId) async => const [];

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

/// Ouvre la boîte sur la fiche de l'adjudant et la traverse sans rien
/// toucher, comme le fait un agent venu corriger une seule rubrique.
Future<_DepotTemoin> _modifierLaFiche(
  WidgetTester tester, {
  Future<void> Function(WidgetTester tester)? surLEtapeIdentite,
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
                division: _commandement,
                // Pas de phase : c'est ce qui fait du personnel.
                classe: null,
                existing: _adjudant,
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
  expect(find.text('Modifier un membre du personnel'), findsOneWidget);

  // La correction se fait sur l'étape ouverte : une étape repliée n'est plus
  // dans l'arbre, ses champs ne se trouvent plus.
  if (surLEtapeIdentite != null) await surLEtapeIdentite(tester);

  // Les quatre premières étapes, puis le récapitulatif.
  for (var i = 0; i < 4; i++) {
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

void main() {
  group('modifier une fiche de personnel', () {
    testWidgets('ne touche pas à son état nominatif', (tester) async {
      final depot = await _modifierLaFiche(tester);
      final envoye = _ceQuiPartEnBase(depot.modification!);

      // Aucune de ces colonnes ne doit figurer dans l'écriture : la boîte
      // n'en sait rien, elle n'a donc rien à en dire. Les laisser passer à
      // `null` est ce qui effaçait la carrière.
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
        surLEtapeIdentite: (tester) async {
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
