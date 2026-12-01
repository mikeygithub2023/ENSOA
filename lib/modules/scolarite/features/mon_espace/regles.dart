// Les règles de l'espace élève — sans réseau, sans écran, sans Supabase.
//
// Elles vivent à part pour une raison simple : ce sont elles qui peuvent se
// tromper en silence. Un sujet dont les questions se remettent dans l'ordre
// de composition annule le mélange par élève, et rien ne le signalerait ; un
// devoir remis qui reparaît « à rendre » fait recomposer un élève qui ne le
// peut pas. Ici, tout s'éprouve sans serveur.

/// Une proposition telle que l'élève la reçoit : son texte, et rien qui dise
/// si elle est juste. La colonne `correcte` ne quitte jamais la base.
class PropositionSujet {
  const PropositionSujet({required this.id, required this.texte});

  final String id;
  final String texte;
}

/// Une question du sujet, propositions dans l'ordre servi par le serveur.
///
/// Cet ordre est **propre à cet élève** : son voisin n'a pas le même. Ne le
/// retriez pas, et ne le mémorisez pas ailleurs — il se recalcule, identique,
/// à chaque appel.
class QuestionSujet {
  const QuestionSujet({
    required this.id,
    required this.enonce,
    required this.propositions,
  });

  final String id;
  final String enonce;
  final List<PropositionSujet> propositions;
}

/// L'ouverture du sujet, vue du serveur.
class OuvertureDevoir {
  const OuvertureDevoir({required this.demarreA, this.secondesRestantes});

  final DateTime demarreA;

  /// Nul quand le devoir n'est pas limité dans le temps.
  final int? secondesRestantes;

  bool get chronometre => secondesRestantes != null;
}

/// Ce que l'élève a ouvert ou remis. **Sans aucune note** : voir la décision
/// rappelée dans `espace_eleve_repository.dart`.
class MaComposition {
  const MaComposition({required this.devoirId, this.remisLe});

  final String devoirId;

  /// Nul tant que la copie n'est pas remise : la composition est en cours.
  final DateTime? remisLe;

  bool get remise => remisLe != null;
}

/// Reconstitue le sujet à partir des lignes rendues par `scolarite.qcm_sujet`.
///
/// La fonction de la base rend **une ligne par couple (question,
/// proposition)**. Le regroupement se fait ici, et il doit respecter une
/// seule chose, mais absolument : **l'ordre servi**. Les colonnes
/// `question_ordre` et `proposition_ordre` ne portent plus le rang de
/// composition mais le rang dans le sujet de cet élève — c'est sur elles
/// qu'on trie, et sur rien d'autre. Trier sur l'énoncé, sur l'identifiant ou
/// laisser l'ordre d'arrivée d'un transport JSON reviendrait à défaire le
/// mélange sans que personne ne s'en aperçoive.
List<QuestionSujet> questionsDuSujet(Iterable<Map<String, dynamic>> lignes) {
  final propositions = <String, List<Map<String, dynamic>>>{};
  final rangs = <String, int>{};
  final enonces = <String, String>{};

  for (final ligne in lignes) {
    final id = ligne['question_id'] as String;
    rangs[id] = ligne['question_ordre'] as int? ?? 0;
    enonces[id] = ligne['enonce'] as String? ?? '';
    (propositions[id] ??= []).add(ligne);
  }

  final ids = propositions.keys.toList()
    ..sort((a, b) {
      final ordre = rangs[a]!.compareTo(rangs[b]!);
      // Deux questions de même rang n'arrivent pas d'un serveur sain ; on
      // tranche tout de même, pour que la liste ne dépende pas du hasard.
      return ordre != 0 ? ordre : a.compareTo(b);
    });

  return [
    for (final id in ids)
      QuestionSujet(
        id: id,
        enonce: enonces[id]!,
        propositions: [
          for (final ligne
              in propositions[id]!..sort((a, b) {
                final ordre = (a['proposition_ordre'] as int? ?? 0).compareTo(
                  b['proposition_ordre'] as int? ?? 0,
                );
                return ordre != 0
                    ? ordre
                    : (a['proposition_id'] as String).compareTo(
                        b['proposition_id'] as String,
                      );
              }))
            PropositionSujet(
              id: ligne['proposition_id'] as String,
              texte: ligne['texte'] as String? ?? '',
            ),
        ],
      ),
  ];
}

/// Les devoirs rangés en deux piles : ce qui reste à rendre, ce qui est remis.
///
/// Le critère est **la remise, pas l'ouverture**. Un élève qui a ouvert un
/// sujet sans le remettre — réseau coupé, application fermée — doit le
/// retrouver dans « à rendre », et pouvoir le reprendre : son chronomètre,
/// lui, court toujours côté serveur.
({List<T> aRendre, List<T> remis}) repartirDevoirs<T>(
  Iterable<T> devoirs,
  Iterable<MaComposition> compositions, {
  required String Function(T devoir) identifiant,
}) {
  final remises = {
    for (final composition in compositions)
      if (composition.remise) composition.devoirId,
  };

  final aRendre = <T>[];
  final remis = <T>[];
  for (final devoir in devoirs) {
    (remises.contains(identifiant(devoir)) ? remis : aRendre).add(devoir);
  }
  return (aRendre: aRendre, remis: remis);
}

/// Le compte à rebours, tel qu'il s'écrit.
///
/// Au-delà d'une heure, « 75:00 » se lit mal : on passe à « 1:15:00 ».
String compteARebours(int secondes) {
  final sur = secondes < 0 ? 0 : secondes;
  final heures = sur ~/ 3600;
  final minutes = (sur % 3600) ~/ 60;
  final reste = sur % 60;
  final mm = minutes.toString().padLeft(2, '0');
  final ss = reste.toString().padLeft(2, '0');
  return heures == 0 ? '$mm:$ss' : '$heures:$mm:$ss';
}

/// Le degré d'urgence du temps restant. L'écran en tire sa couleur.
///
/// Les seuils ne sont pas décoratifs : à cinq minutes, l'élève doit arrêter
/// de peaufiner ; à une minute, il doit remettre.
enum UrgenceTemps { large, bientot, imminent }

UrgenceTemps urgenceDuTemps(int secondes) => switch (secondes) {
  <= 60 => UrgenceTemps.imminent,
  <= 300 => UrgenceTemps.bientot,
  _ => UrgenceTemps.large,
};
