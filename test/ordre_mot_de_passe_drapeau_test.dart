// Le mot de passe est-il posé AVANT que le drapeau se lève ?
//
// POURQUOI CETTE ÉPREUVE EXISTE. La migration
// `le_serveur_impose_le_changement` retient, au moment où
// `doit_changer_mot_de_passe` se lève, l'empreinte du mot de passe alors en
// vigueur. Elle s'en sert ensuite pour refuser de baisser le drapeau tant
// que le mot de passe n'a pas vraiment changé.
//
// Tout repose sur un ordre que rien, dans le code, ne rend visible : les
// trois fonctions serveur posent le mot de passe, PUIS lèvent le drapeau.
// Inversées, l'empreinte retiendrait l'ancien mot de passe — celui que
// l'administrateur vient de remplacer. Le titulaire baisserait alors son
// drapeau sans rien changer, et la base s'ouvrirait sur un mot de passe
// d'ouverture que ses camarades connaissent.
//
// Le défaut serait invisible : aucune erreur, aucun écran fautif, rien dans
// les journaux. Seule la comparaison des deux numéros de ligne le dit.
//
// CE QUE CETTE ÉPREUVE NE COUVRE PAS. Que la migration soit appliquée. Elle
// lit le dépôt, pas la base. Le contrôle (d) en fin de migration, lui,
// interroge la base.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  // Les trois fonctions qui lèvent le drapeau, et le mot-clé qui, dans
  // chacune, pose le mot de passe.
  const fonctions = {
    'supabase/functions/creer-compte/index.ts': 'password:',
    'supabase/functions/espaces-eleves/index.ts': 'password:',
    'supabase/functions/reinitialiser-mot-de-passe/index.ts': 'password:',
  };

  const drapeau = 'doit_changer_mot_de_passe: true';

  // La garde de la garde : si l'un des deux repères disparaissait, la
  // comparaison ci-dessous porterait sur rien.
  test('les deux repères existent dans chaque fonction', () {
    fonctions.forEach((chemin, motDePasse) {
      final texte = File(chemin).readAsStringSync();
      expect(
        texte,
        contains(motDePasse),
        reason: '$chemin ne pose plus de mot de passe sous la forme attendue.',
      );
      expect(
        texte,
        contains(drapeau),
        reason:
            '$chemin ne lève plus `$drapeau`. Si c’est voulu, retirez-la de '
            'cette liste — mais vérifiez d’abord que le compte qu’elle crée '
            'n’ouvre pas avec un mot de passe que d’autres connaissent.',
      );
    });
  });

  test('le mot de passe est posé avant que le drapeau se lève', () {
    fonctions.forEach((chemin, motDePasse) {
      final lignes = File(chemin).readAsLinesSync();
      final poseMotDePasse = lignes.indexWhere((l) => l.contains(motDePasse));
      final leveDrapeau = lignes.indexWhere((l) => l.contains(drapeau));

      expect(
        poseMotDePasse,
        lessThan(leveDrapeau),
        reason:
            'Dans $chemin, le drapeau se lève ligne ${leveDrapeau + 1}, '
            'avant que le mot de passe soit posé ligne '
            '${poseMotDePasse + 1}.\n\n'
            'Le déclencheur `retenir_empreinte_ouverture` retiendra donc '
            'l’empreinte de l’ANCIEN mot de passe. Le titulaire pourra '
            'baisser son drapeau sans rien changer, et la base s’ouvrira sur '
            'un mot de passe d’ouverture que d’autres connaissent.\n\n'
            'Remettez la pose du mot de passe avant la levée du drapeau.',
      );
    });
  });
}
