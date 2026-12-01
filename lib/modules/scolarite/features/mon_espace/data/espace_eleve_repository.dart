// L'espace de l'élève, côté données.
//
// Tout passe ici par des **fonctions de la base**, jamais par les tables. Ce
// n'est pas une préférence de style : c'est le dispositif qui tient le devoir
// debout, et il faut le comprendre avant de toucher à ce fichier.
//
//  - `scolarite.qcm_propositions` porte la colonne `correcte`. Elle est
//    **fermée aux élèves** par la RLS. Si l'application lisait la table, elle
//    n'obtiendrait rien ; et si on ouvrait la table pour qu'elle obtienne
//    quelque chose, l'élève lirait les réponses dans les échanges réseau
//    avant de composer. `qcm_sujet` sert donc le sujet amputé de cette
//    colonne — c'est la seule porte.
//
//  - **La note n'est jamais calculée par le client.** `qcm_remettre` reçoit
//    les identifiants cochés et établit la note côté serveur. Un élève ne
//    peut pas s'attribuer une note, quoi qu'il envoie.
//
//  - **Le chronomètre non plus.** `qcm_commencer` relève l'heure d'ouverture
//    côté serveur : reculer l'horloge du téléphone ne rend pas une minute.
//
// Une décision de l'école, posée ici plutôt que dans l'écran : **l'élève ne
// voit aucun chiffre tiré de ses notes.** `qcm_remettre` rend bien la note à
// l'appelant — c'est son contrat, et l'encadrement s'en sert —, mais cette
// couche ne la laisse pas remonter : la méthode ne la rend pas, et aucun
// écran ne peut donc l'afficher par distraction.

import 'package:sig_ensoa/core/reprise.dart';
import 'package:sig_ensoa/core/supabase_client.dart';
import '../regles.dart';

// Les modèles et les règles de tri vivent dans `regles.dart`, sans réseau :
// ce sont elles qui s'éprouvent, et ce fichier n'est plus que le transport.
export '../regles.dart';

class EspaceEleveRepository {
  /// Ouvre le sujet et arme le chronomètre. Rappelable sans risque : elle ne
  /// remet jamais les compteurs à zéro.
  ///
  /// Lève si le devoir n'est pas celui de sa phase, ou s'il l'a déjà composé
  /// — le message vient du serveur et se dit tel quel à l'élève.
  Future<OuvertureDevoir> commencer(String devoirId) async {
    final rows = await avecReprise(
      () => scolarite.rpc('qcm_commencer', params: {'p_devoir_id': devoirId}),
    );
    final ligne = (rows as List).first as Map<String, dynamic>;
    return OuvertureDevoir(
      demarreA: DateTime.parse(ligne['demarre_a'] as String),
      secondesRestantes: ligne['secondes_restantes'] as int?,
    );
  }

  /// Le sujet : questions et propositions, dans l'ordre propre à cet élève.
  ///
  /// La fonction rend une ligne par couple (question, proposition) : on les
  /// regroupe ici, **en conservant l'ordre d'arrivée**. Les colonnes de rang
  /// servent de filet si le transport les réordonnait.
  Future<List<QuestionSujet>> sujet(String devoirId) async {
    final rows = await avecReprise(
      () => scolarite.rpc('qcm_sujet', params: {'p_devoir_id': devoirId}),
    );

    return questionsDuSujet([
      for (final ligne in rows as List) ligne as Map<String, dynamic>,
    ]);
  }

  /// Remet la copie. Le serveur établit la note ; **elle ne remonte pas
  /// jusqu'ici**, l'école ayant décidé que l'élève ne voit aucun chiffre
  /// tiré de ses notes.
  ///
  /// Une proposition qui n'appartient pas au devoir est ignorée par le
  /// serveur : elle ne peut ni rapporter ni coûter.
  Future<void> remettre(String devoirId, Iterable<String> propositions) async {
    await avecReprise(
      () => scolarite.rpc(
        'qcm_remettre',
        params: {
          'p_devoir_id': devoirId,
          'p_propositions': propositions.toList(),
        },
      ),
    );
  }

  /// Ses compositions : ce qu'il a ouvert, ce qu'il a remis. Sans note.
  Future<List<MaComposition>> mesCompositions() async {
    final rows = await avecReprise(
      () => scolarite.rpc('qcm_mes_compositions'),
    );
    return [
      for (final brut in rows as List)
        MaComposition(
          devoirId: (brut as Map<String, dynamic>)['devoir'] as String,
          remisLe: brut['remis_le'] == null
              ? null
              : DateTime.parse(brut['remis_le'] as String),
        ),
    ];
  }
}
