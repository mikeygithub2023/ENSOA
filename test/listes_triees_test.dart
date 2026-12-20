// Les listes d'apprenants sont-elles triées ?
//
// POURQUOI CETTE ÉPREUVE EXISTE. Le 2026-12-01, l'écran Administration ›
// Espaces élèves affichait les 103 élèves de la 37ème promotion dans cet
// ordre : OHOUSSOU, OKIE, SADIA, KONE, puis AMON, BADOU, BAKAYOKO, BAMBA…
// Les quatre premiers sortaient de nulle part ; le reste était alphabétique.
//
// `fetchByPromotion` n'avait pas de `.order()`. Sans lui, PostgreSQL rend
// les lignes dans l'ordre où il les trouve sur le disque. Cet ordre n'est
// pas seulement arbitraire : il est INSTABLE. Une ligne modifiée est
// réécrite ailleurs et change de place. Les quatre fiches en tête étaient
// simplement celles qu'on avait touchées en dernier.
//
// Chercher un nom dans 103 lignes dont l'ordre bouge à chaque modification
// n'est pas un inconfort : c'est une tâche qu'on abandonne.
//
// POURQUOI `prenom` AUSSI. Trier sur `nom` seul laisse les homonymes
// s'ordonner au hasard entre eux — BAMBA ABOUDRAMANE et BAMBA MARIAM — et
// se réordonner d'un chargement à l'autre. Une école en compte beaucoup.
//
// CE QUE CETTE ÉPREUVE COUVRE. Les requêtes de LISTE du dépôt des
// apprenants. Elle ne dit rien des 40 autres requêtes sans tri repérées
// ailleurs dans l'application le même jour — c'est un chantier à part.
//
// CE QU'ELLE NE COUVRE PAS. Que l'ordre obtenu soit celui qu'attend un
// francophone : il dépend de la collation du serveur, pas du code.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  const chemin =
      'lib/modules/scolarite/features/apprenants/data/apprenants_repository.dart';

  /// Les méthodes qui rendent une liste d'apprenants, et le corps de leur
  /// requête — de `.from('apprenants')` au point-virgule.
  Map<String, String> requetesDeListe() {
    final texte = File(chemin).readAsStringSync();
    final motif = RegExp(
      r'Future<List<Apprenant>>\s+(\w+)\([^)]*\)\s+async\s*\{(.*?);',
      dotAll: true,
    );
    return {
      for (final m in motif.allMatches(texte)) m.group(1)!: m.group(2)!,
    };
  }

  // La garde de la garde : si la forme des méthodes changeait, l'épreuve
  // suivante porterait sur un ensemble vide et passerait au vert.
  test('les requêtes de liste sont bien repérées', () {
    final requetes = requetesDeListe();
    expect(
      requetes.keys,
      containsAll(<String>[
        'fetchAll',
        'fetchByClasse',
        'fetchByPromotion',
        'fetchByDivision',
      ]),
      reason:
          'Méthodes trouvées : ${requetes.keys}. Si l’une a été renommée ou '
          'supprimée, mettez cette liste à jour — ne retirez pas l’épreuve.',
    );
  });

  test('chaque liste d’apprenants est triée par nom puis prénom', () {
    requetesDeListe().forEach((methode, corps) {
      expect(
        corps,
        contains("order('nom'"),
        reason:
            '$methode rend une liste sans `.order(\'nom\')`. PostgreSQL la '
            'rendra dans l’ordre du disque : arbitraire, et qui change dès '
            'qu’une fiche est modifiée. Chercher un nom y devient '
            'impossible.',
      );
      expect(
        corps,
        contains("order('prenom'"),
        reason:
            '$methode trie sur `nom` mais pas sur `prenom`. Les homonymes '
            '— une école en compte beaucoup — s’ordonneront au hasard entre '
            'eux, et se réordonneront d’un chargement à l’autre.',
      );
    });
  });
}
