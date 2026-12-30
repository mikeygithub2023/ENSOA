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
//
// LA SEULE CHOSE QUI REMONTE DES NOTES, depuis le 10/12/2026 :
// `mesNiveauxParMatiere()`, et elle ne remonte pas un chiffre. La base
// calcule la moyenne de chaque matière et n'en rend que le palier — fort,
// moyen, faible. C'est la même logique que `qcm_sujet`, qui sert le sujet
// amputé de la colonne `correcte` : ce que le téléphone ne reçoit pas, il ne
// peut pas le laisser fuir.

import 'package:sig_ensoa/core/reprise.dart';
import 'package:sig_ensoa/core/supabase_client.dart';
import '../evolution_niveau.dart';
import '../niveaux_matieres.dart';
import '../regles.dart';

// Les modèles et les règles de tri vivent dans `regles.dart`, sans réseau :
// ce sont elles qui s'éprouvent, et ce fichier n'est plus que le transport.
export '../evolution_niveau.dart';
export '../niveaux_matieres.dart';
export '../regles.dart';

class EspaceEleveRepository {
  /// Ouvre le sujet et arme le chronomètre. Rappelable sans risque : elle ne
  /// remet jamais les compteurs à zéro.
  ///
  /// Lève si le devoir n'est pas celui de sa phase, ou s'il l'a déjà composé
  /// — le message vient du serveur et se dit tel quel à l'élève.
  ///
  /// RÈGLE DU 30/12/2026 : le serveur refuse hors du délai, et ferme une
  /// copie déjà ouverte au lieu de la rouvrir. L'issue se lit dans
  /// [OuvertureDevoir.etat].
  ///
  /// ⚠ PAS DE `avecReprise` ICI. Rejouer l'ouverture après une réponse
  /// perdue serait une réouverture — que le serveur ne pardonne que dans la
  /// première minute, copie vierge.
  Future<OuvertureDevoir> ouvrir(String devoirId) async {
    final rows = await scolarite.rpc(
      'qcm_ouvrir',
      params: {'p_devoir_id': devoirId},
    );
    final ligne = (rows as List).first as Map<String, dynamic>;
    DateTime? instant(String cle) => ligne[cle] == null
        ? null
        : DateTime.parse(ligne[cle] as String).toLocal();
    return OuvertureDevoir(
      etat: etatOuvertureFromString(ligne['etat'] as String),
      demarreA: instant('demarre_a'),
      secondesRestantes: ligne['secondes_restantes'] as int?,
      debut: instant('debut'),
    );
  }

  /// Les réponses cochées partent au serveur à chaque case : une copie
  /// fermée d'office est notée sur ce que l'élève avait coché. Rend faux
  /// quand la copie est close — le temps est passé.
  Future<bool> enregistrer(
    String devoirId,
    Iterable<String> propositions,
  ) async {
    final ouverte = await avecReprise(
      () => scolarite.rpc(
        'qcm_enregistrer',
        params: {
          'p_devoir_id': devoirId,
          'p_propositions': propositions.toList(),
        },
      ),
    );
    return ouverte == true;
  }

  /// L'élève a quitté l'application : la copie part avec ce qu'elle porte.
  /// Rejouable sans risque.
  Future<void> quitter(String devoirId, Iterable<String> propositions) async {
    await avecReprise(
      () => scolarite.rpc(
        'qcm_quitter',
        params: {
          'p_devoir_id': devoirId,
          'p_propositions': propositions.toList(),
        },
      ),
    );
  }

  /// Un appel pendant la composition : il ne ferme rien, il se compte.
  Future<void> signalerAppel(String devoirId) async {
    await scolarite.rpc(
      'qcm_signaler_appel',
      params: {'p_devoir_id': devoirId},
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
    final rows = await avecReprise(() => scolarite.rpc('qcm_mes_compositions'));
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

  /// Son niveau dans chaque matière où il a été noté — **fort, moyen ou
  /// faible, et rien d'autre.**
  ///
  /// La moyenne est calculée côté serveur et n'en sort pas : la fonction ne
  /// rend que le palier. C'est ce qui permet à l'école de montrer à l'élève
  /// où porter son effort sans lui donner de quoi se comparer à ses
  /// camarades. Voir `niveaux_matieres.dart` pour les seuils, qui vivent
  /// dans la base et nulle part ailleurs.
  ///
  /// Une matière où il n'a aucune note n'est pas rendue : elle n'a pas
  /// encore été évaluée, et ce n'est donc pas un point faible.
  Future<List<NiveauParMatiere>> mesNiveauxParMatiere() async {
    final rows = await avecReprise(() => scolarite.rpc('mon_profil_matieres'));
    return niveauxParMatiere([
      for (final ligne in rows as List) ligne as Map<String, dynamic>,
    ]);
  }

  /// L'évolution de son palier, contrôle après contrôle : une courbe
  /// générale et une par matière.
  ///
  /// Même règle que ci-dessus, et un cran plus sensible : une courbe invite
  /// à lisser, et une hauteur lissée serait la note. Le serveur ne rend donc
  /// que des paliers — trois hauteurs, pas une de plus. Voir
  /// `evolution_niveau.dart`, qui porte l'avertissement en entier.
  Future<List<CourbeNiveau>> monEvolutionNiveau() async {
    final rows = await avecReprise(() => scolarite.rpc('mon_evolution_niveau'));
    return courbesDeNiveau([
      for (final ligne in rows as List) ligne as Map<String, dynamic>,
    ]);
  }
}
