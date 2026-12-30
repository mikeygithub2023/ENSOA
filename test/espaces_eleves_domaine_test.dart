// Les deux moitiés de l'identifiant se rejoignent-elles ?
//
// POURQUOI CETTE ÉPREUVE EXISTE. Le 2026-12-01, un espace élève a été
// ouvert, et l'élève n'a pas pu s'en servir. Il saisissait le bon numéro et
// le bon mot de passe ; l'application répondait « identifiant ou mot de
// passe incorrect ».
//
// Supabase authentifie par courriel. Ni l'élève ni l'administrateur n'en
// voient jamais un : les deux côtés le FABRIQUENT à partir du numéro de
// téléphone. Ils ne le fabriquaient pas pareil.
//
//     serveur   `espaces-eleves/index.ts`   0554878408@eleve.ensoa.ci
//     client    `lib/core/identite.dart`    0554878408@sig.ensoa.ci
//
// Le compte naissait donc à une adresse que personne n'allait jamais
// interroger. Rien ne pouvait le signaler : chaque moitié était cohérente
// avec elle-même, et le message d'erreur — volontairement vague, pour ne
// pas dire à un inconnu quels identifiants existent — était le même que
// pour une faute de frappe. Le défaut n'était visible que depuis les deux
// fichiers à la fois, ouverts côte à côte.
//
// CE QUE CETTE ÉPREUVE COUVRE. Que tout ce qui compose une adresse dans ce
// dépôt compose le MÊME domaine. Elle ne lit pas des constantes nommées —
// `creer-compte` écrit le sien en toutes lettres dans une concaténation —
// mais tous les domaines en `.ensoa.ci` qu'elle trouve, où qu'ils soient,
// commentaires compris. Un commentaire qui garde l'ancien domaine est une
// fausse piste pour qui relira : qu'il échoue aussi.
//
// CE QU'ELLE NE COUVRE PAS. Que ce domaine soit le bon. Si quelqu'un les
// change tous les trois ensemble, l'épreuve passe au vert — et les comptes
// DÉJÀ OUVERTS, eux, restent à l'ancienne adresse et deviennent
// injoignables. Changer ce domaine oblige à rouvrir les espaces existants.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Tout domaine de la forme `<quelque chose>.ensoa.ci` trouvé dans un
/// fichier, associé à la ligne qui le porte.
Map<String, List<String>> domainesDe(String chemin) {
  final motif = RegExp(r'[a-z0-9][a-z0-9.-]*\.ensoa\.ci');
  final trouves = <String, List<String>>{};
  final lignes = File(chemin).readAsLinesSync();
  for (var i = 0; i < lignes.length; i++) {
    for (final m in motif.allMatches(lignes[i])) {
      (trouves[m.group(0)!] ??= []).add('$chemin:${i + 1}');
    }
  }
  return trouves;
}

void main() {
  // Les trois endroits qui fabriquent une adresse de connexion. Si un
  // quatrième apparaît, il doit rejoindre cette liste — et la première
  // épreuve ci-dessous dira que le compte n'y est plus.
  const fabricants = [
    'lib/core/identite.dart',
    'supabase/functions/espaces-eleves/index.ts',
    'supabase/functions/creer-compte/index.ts',
  ];

  // La garde de la garde. Si l'expression régulière cessait de reconnaître
  // un domaine, l'épreuve suivante comparerait un ensemble vide à lui-même
  // et passerait au vert sans rien prouver.
  test('un domaine est bien repéré dans chaque fabricant d’adresse', () {
    for (final chemin in fabricants) {
      expect(
        domainesDe(chemin),
        isNotEmpty,
        reason:
            'Aucun domaine « *.ensoa.ci » trouvé dans $chemin. Soit le '
            'fichier a changé de forme, soit il ne fabrique plus d’adresse '
            '— dans les deux cas, l’épreuve suivante ne vérifie plus rien.',
      );
    }
  });

  test('les trois fabriquent le même domaine', () {
    final parDomaine = <String, List<String>>{};
    for (final chemin in fabricants) {
      domainesDe(chemin).forEach((domaine, lignes) {
        (parDomaine[domaine] ??= []).addAll(lignes);
      });
    }

    expect(
      parDomaine.keys,
      hasLength(1),
      reason:
          'Plusieurs domaines coexistent. Un compte créé sous l’un est '
          'injoignable sous l’autre, et l’élève s’entend répondre '
          '« identifiant ou mot de passe incorrect » avec les bons '
          'identifiants :\n'
          '${parDomaine.entries.map((e) => '  « ${e.key} » en ${e.value.join(', ')}').join('\n')}',
    );
  });

  // Le domaine du jour, écrit ici pour qu'un changement se voie dans le
  // diff de l'épreuve et pas seulement dans celui du code. Ce n'est pas une
  // vérité : c'est une décision, et elle engage les comptes déjà ouverts.
  test('et c’est bien sig.ensoa.ci', () {
    expect(
      domainesDe('lib/core/identite.dart').keys.single,
      'sig.ensoa.ci',
      reason:
          'Changer ce domaine rend INJOIGNABLES tous les espaces déjà '
          'ouverts : leur adresse reste l’ancienne dans auth.users. Il faut '
          'les refermer et les rouvrir. Si c’est voulu, corrigez cette '
          'ligne en connaissance de cause.',
    );
  });
}
