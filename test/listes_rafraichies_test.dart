// Une liste qu'on a modifiée est-elle rechargée ?
//
// POURQUOI CETTE ÉPREUVE EXISTE. Le 2026-12-01, l'écran Administration ›
// Espaces élèves affichait la pastille verte « Espace ouvert » sur un
// apprenant dont l'espace venait d'être fermé. L'administrateur rappuyait
// sur « Fermer la sélection », et le serveur répondait « Aucun espace
// ouvert ».
//
// Les deux disaient vrai. Le serveur lisait la base ; l'écran affichait une
// liste chargée AVANT la fermeture et jamais rechargée. `_agir` invalidait
// `apprenantsListProvider` et `apprenantsByClasseProvider`, mais pas
// `apprenantsByPromotionProvider` — or c'est celui-là que l'écran utilise
// quand on choisit une promotion, c'est-à-dire presque toujours.
//
// CE QUE CE DÉFAUT COÛTE. Il ne casse rien : il ment. L'administrateur voit
// un état qui n'existe plus, agit dessus, et reçoit une réponse qui paraît
// absurde. Rien dans les journaux, rien dans les erreurs. C'est le genre de
// défaut qu'on met une heure à comprendre et dix secondes à corriger.
//
// CE QUE L'ÉPREUVE VÉRIFIE. Que tout fournisseur de liste d'apprenants
// OBSERVÉ par un écran qui modifie ces apprenants est aussi INVALIDÉ par
// lui. Elle lit le source, faute de pouvoir monter l'écran entier avec son
// serveur.
//
// CE QU'ELLE NE COUVRE PAS. Le moment de l'invalidation, ni les écrans qui
// modifient les apprenants sans être dans cette liste. Si vous en ajoutez
// un, ajoutez-le ici.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  // Les écrans qui ouvrent, ferment ou modifient des apprenants, et qui
  // affichent en même temps la liste de ceux qu'ils modifient.
  const ecrans = [
    'lib/modules/scolarite/features/admin/espaces_eleves_screen.dart',
  ];

  final observe = RegExp(r'ref\.watch\(\s*(apprenants\w*Provider)');
  final invalide = RegExp(r'ref\.invalidate\(\s*(apprenants\w*Provider)');

  test('les repères sont bien trouvés dans le source', () {
    for (final chemin in ecrans) {
      final texte = File(chemin).readAsStringSync();
      expect(
        observe.allMatches(texte).map((m) => m.group(1)).toSet(),
        isNotEmpty,
        reason:
            '$chemin n’observe plus aucune liste d’apprenants sous la forme '
            'attendue. L’épreuve suivante ne vérifierait plus rien.',
      );
    }
  });

  test('toute liste d’apprenants observée est aussi invalidée', () {
    for (final chemin in ecrans) {
      final texte = File(chemin).readAsStringSync();
      final observes = observe.allMatches(texte).map((m) => m.group(1)!).toSet();
      final invalides = invalide
          .allMatches(texte)
          .map((m) => m.group(1)!)
          .toSet();
      final oublies = observes.difference(invalides);

      expect(
        oublies,
        isEmpty,
        reason:
            'Dans $chemin, ${oublies.join(', ')} est affiché mais jamais '
            'rechargé après une modification.\n\n'
            'L’écran continuera donc de montrer l’état d’AVANT : une '
            'pastille « Espace ouvert » sur un espace fermé, par exemple. '
            'L’administrateur agira sur ce qu’il croit voir, et le serveur '
            'lui répondra quelque chose d’incompréhensible — sans qu’aucun '
            'des deux ait tort.',
      );
    }
  });
}
