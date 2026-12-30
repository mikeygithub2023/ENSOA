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
/// L'issue de l'ouverture d'un sujet, dite par le serveur (`qcm_ouvrir`,
/// règle du 30/12/2026 : un devoir se compose d'une traite, dans son délai).
enum EtatOuverture {
  /// La copie est ouverte, le chronomètre court.
  ouvert,

  /// La copie est déjà close.
  dejaRemis,

  /// Le devoir n'est pas encore ouvert.
  pasEncore,

  /// Le devoir est clos, la copie n'a jamais été ouverte.
  echeancePassee,

  /// La limite était passée : la copie vient d'être close.
  tempsEcoule,

  /// La copie avait déjà été ouverte : elle vient d'être close.
  fermeReprise,
}

EtatOuverture etatOuvertureFromString(String valeur) => switch (valeur) {
  'ouvert' => EtatOuverture.ouvert,
  'deja_remis' => EtatOuverture.dejaRemis,
  'pas_encore' => EtatOuverture.pasEncore,
  'echeance_passee' => EtatOuverture.echeancePassee,
  'temps_ecoule' => EtatOuverture.tempsEcoule,
  'ferme_reprise' => EtatOuverture.fermeReprise,
  // Un état inconnu d'une version future : on ne compose pas.
  _ => EtatOuverture.dejaRemis,
};

/// Le délai entre la mise en arrière-plan et le jugement : le temps qu'une
/// sonnerie s'installe. Au-delà, ce n'est pas un appel, c'est une sortie.
const delaiAvantJugementDeSortie = Duration(milliseconds: 1500);

/// Pendant un appel, on regarde toutes les deux secondes s'il dure encore.
/// Trois regards sans appel (six secondes) alors que l'élève n'est pas
/// revenu : il est sorti.
const toursSansAppelAvantSortie = 3;

/// Ce que l'écran dit quand le serveur n'ouvre pas le sujet.
({String titre, String texte}) impasseDeLOuverture(OuvertureDevoir o) {
  String jour(DateTime d) {
    String deux(int n) => n.toString().padLeft(2, '0');
    final date = '${deux(d.day)}/${deux(d.month)}/${d.year}';
    return d.hour == 0 && d.minute == 0
        ? 'le $date'
        : 'le $date à ${deux(d.hour)}h${deux(d.minute)}';
  }

  return switch (o.etat) {
    EtatOuverture.pasEncore => (
      titre: 'Devoir pas encore ouvert',
      texte: o.debut == null
          ? 'Ce devoir n\'est pas encore ouvert.'
          : 'Ce devoir s\'ouvre ${jour(o.debut!)}. Revenez à ce moment-là.',
    ),
    EtatOuverture.echeancePassee => (
      titre: 'Délai passé',
      texte:
          'Le délai de ce devoir est passé : il ne se compose plus. '
          'Voyez votre instructeur.',
    ),
    EtatOuverture.tempsEcoule => (
      titre: 'Temps écoulé',
      texte:
          'Le temps de ce devoir est écoulé : votre copie a été remise avec '
          'les réponses déjà enregistrées.',
    ),
    EtatOuverture.fermeReprise => (
      titre: 'Copie remise',
      texte:
          'Vous aviez déjà ouvert ce devoir et l\'avez quitté : un devoir ne '
          'se reprend pas. Votre copie a été remise avec les réponses déjà '
          'enregistrées.',
    ),
    EtatOuverture.dejaRemis || EtatOuverture.ouvert => (
      titre: 'Déjà composé',
      texte: 'Vous avez déjà composé ce devoir.',
    ),
  };
}

class OuvertureDevoir {
  const OuvertureDevoir({
    this.etat = EtatOuverture.ouvert,
    this.demarreA,
    this.secondesRestantes,
    this.debut,
  });

  final EtatOuverture etat;
  final DateTime? demarreA;

  /// L'heure d'ouverture du devoir, pour dire « s'ouvre le … ».
  final DateTime? debut;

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
