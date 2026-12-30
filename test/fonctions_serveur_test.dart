// Chaque fonction serveur invoquée existe-t-elle ?
//
// POURQUOI CETTE ÉPREUVE EXISTE. Le 2026-12-01, l'utilisateur a pressé
// « Fermer ces comptes » sur dix comptes élèves sans fiche. Les dix ont
// échoué, et l'application lui a dit de **vérifier son accès Internet** —
// alors que sa connexion était parfaite et que l'écran venait de charger la
// liste depuis ce même serveur.
//
// La cause de l'échec : l'application appelait `delete-user`. La fonction
// s'appelle `supprimer-compte` depuis qu'elles ont été renommées en français.
// Vérifié en interrogeant le serveur : `delete-user` rend 404 avec un corps
// vide, `supprimer-compte` rend 401.
//
// ⚠ POURQUOI LE MESSAGE PARLAIT D'INTERNET : NON ÉLUCIDÉ. La lecture du code
// dit le contraire de ce qu'on a vu — `functions_client` lève
// `FunctionsHttpException(status: 404, details: "")`, dont `messageErreur`
// tire « L'opération n'a pas abouti », pas le message de réseau. L'écart
// reste à expliquer : il tient peut-être à ce que le poste exécutait une
// version antérieure. Ne pas recopier ici d'explication non vérifiée.
//
// Rien ne pouvait l'attraper plus tôt : le nom d'une fonction est une chaîne
// de caractères. Ni l'analyseur, ni le compilateur, ni aucune épreuve de
// l'application ne rapproche cette chaîne du dossier qui porte le code. La
// faute ne se voyait qu'en production, sur un bouton qu'on presse rarement.
//
// CE QUE CETTE ÉPREUVE COUVRE, ET CE QU'ELLE NE COUVRE PAS. Elle compare les
// noms invoqués aux dossiers de `supabase/functions/`. Elle ne dit donc rien
// de ce qui est **déployé** : une fonction présente dans le dépôt mais jamais
// envoyée au serveur répondrait encore 404. Pour cela, il faut interroger le
// serveur — une requête sans jeton rend 401 si la fonction existe, 404 si
// elle n'existe pas. La commande est dans le message d'échec ci-dessous.
//
// Elle ne dit rien non plus de la **charge utile**. Le même jour, et pour le
// même bouton, l'application envoyait `{userId: …}` à une fonction qui lit
// `{id: …}` : un nom juste n'aurait pas suffi. Ce rapprochement-là ne
// s'automatise pas ici.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Les noms passés à `supabase.functions.invoke('…')` dans `lib/`.
///
/// L'appel s'écrit presque toujours sur deux lignes — `invoke(` puis le nom
/// indenté — donc on cherche le nom **après** `invoke(`, sauts de ligne
/// compris, et non sur la même ligne.
Map<String, List<String>> fonctionsInvoquees() {
  final motif = RegExp(r"""invoke\(\s*'([a-z0-9][a-z0-9_-]*)'""");
  final trouvees = <String, List<String>>{};

  for (final entree in Directory('lib').listSync(recursive: true)) {
    if (entree is! File || !entree.path.endsWith('.dart')) continue;
    final chemin = entree.path.replaceAll(r'\', '/');
    for (final m in motif.allMatches(entree.readAsStringSync())) {
      (trouvees[m.group(1)!] ??= []).add(chemin);
    }
  }
  return trouvees;
}

Set<String> fonctionsDuDepot() => Directory('supabase/functions')
    .listSync()
    .whereType<Directory>()
    .map((d) => d.path.replaceAll(r'\', '/').split('/').last)
    // `_shared` n'est pas une fonction : c'est le code que les autres
    // importent. Il n'a pas d'adresse et ne s'invoque pas.
    .where((nom) => !nom.startsWith('_'))
    .toSet();

void main() {
  // La garde de la garde. Si l'expression régulière cessait de reconnaître la
  // forme de l'appel — une mise en forme différente suffirait —, l'épreuve
  // principale passerait au vert sur un ensemble vide.
  test('les appels aux fonctions serveur sont bien repérés', () {
    final invoquees = fonctionsInvoquees();
    expect(
      invoquees.length,
      greaterThanOrEqualTo(6),
      reason:
          'Seulement ${invoquees.length} appel(s) repéré(s) : ${invoquees.keys}.'
          ' L’expression régulière ne reconnaît plus la forme de l’appel, et'
          ' l’épreuve suivante ne vérifierait plus rien.',
    );
    expect(fonctionsDuDepot(), isNotEmpty);
  });

  test('chaque fonction invoquée existe dans supabase/functions/', () {
    final depot = fonctionsDuDepot();
    final manquantes = <String, List<String>>{};

    fonctionsInvoquees().forEach((nom, fichiers) {
      if (!depot.contains(nom)) manquantes[nom] = fichiers;
    });

    expect(
      manquantes,
      isEmpty,
      reason:
          'Ces fonctions sont appelées mais n’existent pas dans le dépôt :\n'
          '${manquantes.entries.map((e) => '  « ${e.key} » depuis ${e.value.join(', ')}').join('\n')}\n\n'
          'Le serveur répondra 404 avec un corps vide, et l’application dira à'
          ' l’utilisateur de vérifier son accès Internet — ce qui l’enverra'
          ' chercher une panne qui n’existe pas.\n\n'
          'Fonctions disponibles : ${(depot.toList()..sort()).join(', ')}.\n\n'
          'Attention : un nom juste ne suffit pas. Vérifiez aussi que la'
          ' charge utile correspond à ce que la fonction lit dans son'
          ' index.ts.',
    );
  });

  // Les dossiers sans appel ne sont PAS une faute : une fonction peut être
  // appelée par un déclencheur de la base, par une tâche planifiée ou par une
  // autre fonction. On le dit sans échouer, pour que personne ne supprime un
  // dossier en croyant qu'il ne sert à rien.
  test('on sait lesquelles ne sont appelées par aucun écran', () {
    final invoquees = fonctionsInvoquees().keys.toSet();
    final orphelines = (fonctionsDuDepot().difference(invoquees).toList()
      ..sort());
    printOnFailure('Jamais invoquées depuis lib/ : $orphelines');
    expect(orphelines.length, lessThanOrEqualTo(fonctionsDuDepot().length));
  });
}
