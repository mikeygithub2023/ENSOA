// L'inventaire des listes qu'aucun tri ne range.
//
// POURQUOI CETTE ÉPREUVE EXISTE. Le 2026-12-01, l'écran des espaces élèves
// affichait 103 élèves dont les quatre premiers hors ordre alphabétique :
// `fetchByPromotion` n'avait pas de `.order()`. PostgreSQL rend alors les
// lignes dans l'ordre où il les trouve sur le disque — arbitraire, et
// INSTABLE : une ligne modifiée est réécrite ailleurs et change de place.
//
// En cherchant la cause, on a compté : 43 requêtes de liste sur 109 étaient
// dans ce cas. Mais LA PLUPART ONT RAISON DE L'ÊTRE. Une requête qui ne
// sert qu'à compter, à sommer, à bâtir une table de correspondance ou à
// relire des lignes avant de les écrire n'a que faire d'un ordre : le lui
// imposer ferait trier le serveur pour rien.
//
// Cette épreuve ne dit donc pas « tout doit être trié ». Elle tient
// l'INVENTAIRE de celles qui ne le sont pas, avec la raison de chacune. Une
// nouvelle requête sans tri fait échouer l'épreuve : à son auteur de dire
// laquelle des deux choses elle est — une liste qu'on lit, et il faut la
// trier ; ou un calcul, et il faut l'inscrire ici.
//
// CE QU'ELLE NE REMPLACE PAS. Le jugement. L'inventaire ci-dessous a été
// établi en lisant chacune des 43 : ce qu'elle rend, et qui le regarde.
// Recopier une ligne sans faire ce travail revient à désarmer l'épreuve.
//
// ⚠ UN TRI PEUT ÊTRE AILLEURS. Quatre de ces requêtes sont triées en Dart,
// après coup, et c'est le bon choix pour elles : on y trie sur une étiquette
// composée de trois tables, ou selon une règle — « Activités Ordinaires en
// tête » — qui n'est pas une colonne. Le serveur ne saurait pas le faire.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Les requêtes de liste sans `.order()`, comptées par fichier et par table.
///
/// On écarte `.single()` et `.maybeSingle()` : elles ne rendent qu'une
/// ligne, l'ordre n'a pas de sens.
Map<String, int> inventaire() {
  final motif = RegExp(r"""\.from\('([a-z_]+)'\)\s*\.select\([^;]*?;""",
      dotAll: true);
  final compte = <String, int>{};

  for (final entree in Directory('lib').listSync(recursive: true)) {
    if (entree is! File || !entree.path.endsWith('.dart')) continue;
    final chemin = entree.path.replaceAll(r'\', '/');
    for (final m in motif.allMatches(entree.readAsStringSync())) {
      final bloc = m.group(0)!;
      if (bloc.contains('.single()') || bloc.contains('.maybeSingle()')) {
        continue;
      }
      if (bloc.contains('.order(')) continue;
      final cle = '$chemin|${m.group(1)}';
      compte[cle] = (compte[cle] ?? 0) + 1;
    }
  }
  return compte;
}

/// Ce qui n'est pas trié, et pourquoi. Relevé le 2026-12-01, requête par
/// requête.
const justifiees = <String, (int, String)>{
  // --- Ne comptent et ne somment que : aucune liste n'est affichée -------
  // L'accueil tient des compteurs. Chaque requête est parcourue pour
  // additionner ou dénombrer, jamais rendue telle quelle.
  'lib/features/accueil/providers/apercu_providers.dart|activite': (1, 'compte'),
  'lib/features/accueil/providers/apercu_providers.dart|arme': (3, 'compte'),
  'lib/features/accueil/providers/apercu_providers.dart|consultations_medicales': (1, 'compte'),
  'lib/features/accueil/providers/apercu_providers.dart|distribution': (1, 'somme'),
  'lib/features/accueil/providers/apercu_providers.dart|dotation_arme': (2, 'compte'),
  'lib/features/accueil/providers/apercu_providers.dart|medicaments': (1, 'compte'),
  'lib/features/accueil/providers/apercu_providers.dart|passage_vehicule': (1, 'compte'),
  'lib/features/accueil/providers/apercu_providers.dart|passage_visiteur': (1, 'compte'),
  'lib/features/accueil/providers/apercu_providers.dart|soute_type_stock': (2, 'somme'),
  'lib/features/accueil/providers/apercu_providers.dart|stock_munition': (1, 'somme'),
  'lib/features/accueil/providers/apercu_providers.dart|tache_activite': (1, 'compte'),
  'lib/features/accueil/providers/apercu_providers.dart|vehicule': (2, 'compte'),
  'lib/features/accueil/providers/apercu_providers.dart|visites_medicales': (1, 'compte'),

  // --- Triées en Dart, et c'est le bon endroit --------------------------
  // L'étiquette se compose de marque + modèle + type, trois tables : un
  // `.order('type')` classerait autrement que ce que la liste montre.
  // (Le second appel sur `type_vhl` est un contrôle d'existence.)
  'lib/modules/logistique/data/repositories/fleet_providers.dart|type_vhl': (2, 'triée en Dart sur l’étiquette, + un contrôle d’existence'),
  // « Activités Ordinaires » en tête : ce n'est pas une colonne.
  'lib/modules/logistique/data/repositories/fuel_providers.dart|soute_type_stock': (1, 'triée en Dart par SouteStocksNotifier.parRepartition'),
  // `..sort()` sur les noms de diplômes, après extraction de la relation.
  'lib/modules/scolarite/features/apprenants/data/apprenants_repository.dart|apprenant_diplomes': (1, 'triée en Dart'),
  // `matieres.sort()` compare en minuscules — le serveur ne le ferait pas
  // de la même façon selon sa collation.
  'lib/modules/scolarite/features/matieres/data/matieres_repository.dart|matieres': (1, 'triée en Dart, sans tenir compte de la casse'),
  // Les coefficients des matières d'un contrôle : une table de
  // correspondance (contrôle, matière) → coefficient, jamais affichée en liste.
  'lib/modules/scolarite/features/matieres/data/matieres_repository.dart|controle_matieres': (1, 'table de correspondance des coefficients'),

  // --- Ne paraissent nulle part -----------------------------------------
  // Les armes et véhicules retirés : l'import doit connaître leurs numéros,
  // que la contrainte d'unicité leur réserve. Les écrans les écartent.
  'lib/modules/logistique/data/repositories/armament_providers.dart|arme': (1, 'retirés du registre, jamais affichés'),
  'lib/modules/logistique/data/repositories/fleet_providers.dart|vehicule': (1, 'retirés du parc, jamais affichés'),

  // --- Deviennent une table de correspondance ---------------------------
  'lib/modules/logistique/data/repositories/oa_providers.dart|profil_personnalise': (1, 'repliée en Map id → libellé'),
  'lib/modules/scolarite/features/cours/data/cours_repository.dart|qcm_participations': (1, 'repliée en Map apprenantId → copie'),
  'lib/modules/scolarite/features/medicaments/data/medicaments_repository.dart|mouvements_stock': (1, 'repliée en Map, nets calculés'),

  // --- Triées en aval ---------------------------------------------------
  // `taches_vue.dart` les range par échéance, en quatre groupes.
  'lib/modules/logistique/data/repositories/oa_providers.dart|tache_quotidienne': (1, 'triée par l’écran, par échéance'),

  // --- Relues avant d'être écrites, ou agrégées -------------------------
  'lib/modules/scolarite/features/apprenants/data/consultations_medicales_repository.dart|ordonnance_lignes': (1, 'relue avant suppression'),
  'lib/modules/scolarite/features/apprenants/data/controles_repository.dart|notes': (4, 'statistiques de classe, et relectures avant écriture'),
  'lib/modules/scolarite/features/apprenants/data/sous_modules_repository.dart|sous_modules': (1, 'recomposition des notes de module'),
  'lib/modules/scolarite/features/apprenants/data/sport_repository.dart|notes': (1, 'relue avant écriture'),
  'lib/modules/scolarite/features/apprenants/data/sport_repository.dart|performances_sportives': (2, 'relues avant écriture'),
  'lib/modules/scolarite/features/apprenants/data/sport_repository.dart|seances_sportives': (1, 'relue avant écriture'),
  'lib/modules/scolarite/features/apprenants/data/sport_repository.dart|sous_modules': (1, 'relue avant suppression'),
  'lib/modules/scolarite/features/visites/data/visites_medicales_repository.dart|visites_medicales_apprenants': (1, 'relue avant suppression'),
};

void main() {
  // La garde de la garde. Si l'expression régulière cessait de reconnaître
  // la forme des requêtes, l'inventaire serait vide et tout passerait.
  test('les requêtes sont bien repérées', () {
    expect(
      inventaire(),
      isNotEmpty,
      reason:
          'Aucune requête sans tri trouvée. C’est invraisemblable : '
          'l’expression régulière ne reconnaît plus la forme des appels, et '
          'l’épreuve suivante ne vérifierait plus rien.',
    );
  });

  test('aucune liste n’est laissée sans tri sans qu’on sache pourquoi', () {
    final trouve = inventaire();
    final nouvelles = <String>[];

    trouve.forEach((cle, combien) {
      final connue = justifiees[cle];
      if (connue == null) {
        nouvelles.add('  $cle — $combien requête(s), aucune justification');
      } else if (combien > connue.$1) {
        nouvelles.add(
          '  $cle — $combien requête(s) désormais, ${connue.$1} '
          'justifiée(s) : « ${connue.$2} »',
        );
      }
    });

    expect(
      nouvelles,
      isEmpty,
      reason:
          'Ces requêtes rendent une liste sans `.order()` :\n'
          '${nouvelles.join('\n')}\n\n'
          'PostgreSQL les rendra dans l’ordre du disque : arbitraire, et qui '
          'change dès qu’une ligne est modifiée. Deux issues, et il faut '
          'choisir en regardant QUI lit le résultat :\n\n'
          '  • quelqu’un le lit sous forme de liste → ajoutez `.order(...)`, '
          'avec un départage si la première clé peut être égale ;\n'
          '  • c’est un compte, une somme, une table de correspondance, une '
          'relecture avant écriture, ou c’est trié ailleurs → inscrivez-la '
          'dans `justifiees`, avec la raison.\n\n'
          'N’inscrivez rien sans avoir ouvert le code qui consomme le '
          'résultat. Une ligne ajoutée sans ce travail désarme l’épreuve.',
    );
  });

  test('l’inventaire ne garde pas de justification périmée', () {
    final trouve = inventaire();
    final perimees = <String>[];

    justifiees.forEach((cle, connue) {
      final combien = trouve[cle] ?? 0;
      if (combien < connue.$1) {
        perimees.add(
          '  $cle — $combien restante(s), ${connue.$1} inscrite(s) : '
          '« ${connue.$2} »',
        );
      }
    });

    expect(
      perimees,
      isEmpty,
      reason:
          'Bonne nouvelle : ces requêtes sont triées, ou ont disparu.\n'
          '${perimees.join('\n')}\n\n'
          'Mettez `justifiees` à jour — baissez le compte, ou retirez la '
          'ligne. Un inventaire qui garde des exceptions mortes finit par '
          'couvrir des défauts vivants.',
    );
  });
}
