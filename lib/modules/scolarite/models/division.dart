import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:sig_ensoa/core/supabase_client.dart';

/// Le code de la Division de Commandement et Logistique.
///
/// Elle ne ressemble à aucune autre : elle n'instruit personne, et n'a donc
/// ni promotion ni stage. Elle regroupe le personnel de l'école, qui reçoit
/// la même fiche que les élèves — la prise d'armes du matin compte tout le
/// monde.
const codeDivisionCommandement = 'commandement_logistique';

/// Les divisions où une promotion se découpe encore en phases successives.
///
/// RÈGLE DE L'ÉCOLE DU 20 DÉCEMBRE 2026. Jusque-là, une promotion de la
/// Formation Initiale ou des Spécialistes se suivait par phases — FCB, CA1,
/// CA2 — qui se clôturaient l'une après l'autre en faisant monter les
/// élèves, chacune pesant son coefficient dans la moyenne générale. Ces
/// deux divisions ne découpent plus : une promotion s'y suit d'un bloc.
/// Seule la Formation Continue conserve le découpage.
///
/// CE QUE LA RÈGLE NE FAIT PAS. Elle n'efface rien. Les phases déjà saisies
/// restent, avec les notes, absences, consultations, visites médicales,
/// cours et locaux disciplinaires qui s'y rattachent — c'est tout le dossier
/// de l'école, et la migration qui a créé les phases avait déjà refusé de
/// l'emporter. Elle ferme l'avenir, pas le passé.
///
/// Le type de ligne reste `phase` dans ces divisions, et c'est voulu : une
/// phase appartient à une promotion, un stage n'en a pas (contrainte
/// `classes_rattachement`). Les requalifier en stages leur retirerait
/// promotion ET sections. Ce qui disparaît est la machinerie du découpage,
/// pas le rattachement.
///
/// RETOUR DU DÉCOUPAGE LE 29 DÉCEMBRE 2026. L'école revient sur la règle :
/// la Formation Initiale et les Spécialistes se suivent de nouveau par
/// phases, que la base crée d'office avec la promotion — voir
/// [codesDivisionsAPhasesDOffice].
const codesDivisionsADecoupageEnPhases = <String>{
  'formation_continue',
  'formation_initiale',
  'formation_specialistes',
};

/// Les divisions dont la promotion reçoit d'office ses trois phases — FCB,
/// CA1, CA2 — à sa création (décision de l'école du 29/12/2026). Seule la
/// première est ouverte ; chacune des suivantes s'ouvre à la clôture de la
/// précédente, qui y fait monter les élèves actifs. On n'y ajoute pas de
/// phase à la main : la Formation Continue, seule, compose les siennes.
const codesDivisionsAPhasesDOffice = <String>{
  'formation_initiale',
  'formation_specialistes',
};

/// Le code de la Division de Formation Continue, qui ne forme que des
/// stagiaires : elle n'a pas d'élèves (précision de l'école, 21/12/2026).
const codeDivisionFormationContinue = 'formation_continue';

class Division {
  const Division({required this.id, required this.code, required this.nom});

  final String id;
  final String code;
  final String nom;

  factory Division.fromJson(Map<String, dynamic> json) {
    return Division(
      id: json['id'] as String,
      code: json['code'] as String,
      nom: json['nom'] as String,
    );
  }
}

extension DivisionCursus on Division {
  /// Cette division tient-elle du personnel plutôt que des élèves ?
  bool get tientDuPersonnel => code == codeDivisionCommandement;

  /// Ne forme-t-elle que des stagiaires ? Voir [codeDivisionFormationContinue].
  bool get neFormeQueDesStagiaires => code == codeDivisionFormationContinue;

  /// Une promotion de cette division se découpe-t-elle en phases ?
  ///
  /// On le lit au code, non au fait qu'elle instruise : voir
  /// [codesDivisionsADecoupageEnPhases] pour la règle et sa date.
  bool get decoupeEnPhases => codesDivisionsADecoupageEnPhases.contains(code);

  /// Voir [codesDivisionsAPhasesDOffice].
  bool get phasesCreeesDOffice => codesDivisionsAPhasesDOffice.contains(code);
}

/// La Division de Commandement et Logistique, si la liste la porte.
///
/// Il n'y en a qu'une, et c'est voulu : le poste qui la commande ne demande
/// pas laquelle commander. La faire choisir dans une liste n'ouvrirait que la
/// porte à l'erreur.
///
/// On la reconnaît à son code, non au fait qu'elle tienne du personnel :
/// l'école pourrait un jour en créer une autre qui n'instruit pas, et le
/// poste doit continuer de désigner celle-ci.
Division? divisionDeCommandement(List<Division>? divisions) {
  for (final d in divisions ?? const <Division>[]) {
    if (d.code == codeDivisionCommandement) return d;
  }
  return null;
}

/// La division portant cet identifiant instruit-elle des élèves ?
///
/// La Division de Commandement et Logistique n'instruit personne : elle tient
/// le personnel de l'école. Le commandant qui en répond est, de fait, le chef
/// du bureau des ressources humaines — les cours, les matières et les
/// bulletins ne le concernent pas.
///
/// Rend `null` quand on ne peut pas le dire : aucune division retenue, liste
/// pas encore lue, ou identifiant qu'elle ne porte pas. L'appelant ne retire
/// alors rien : le menu se trompe du côté de l'ouverture, le serveur du côté
/// du refus — c'est la RLS qui borne, pas la barre de navigation.
bool? divisionInstruit(String? divisionId, List<Division>? divisions) {
  if (divisionId == null || divisions == null) return null;
  for (final d in divisions) {
    if (d.id == divisionId) return !d.tientDuPersonnel;
  }
  return null;
}

/// Cette division découpe-t-elle une promotion en phases ?
///
/// Rend `null` quand on ne peut pas le dire — aucune division retenue, liste
/// pas encore lue, ou identifiant qu'elle ne porte pas. Comme pour
/// [divisionInstruit], l'appelant ne retire alors rien : mieux vaut montrer
/// une commande de trop qu'en cacher une dont on avait besoin. C'est la base
/// qui borne, pas l'écran.
bool? divisionDecoupeEnPhases(String? divisionId, List<Division>? divisions) {
  if (divisionId == null || divisions == null) return null;
  for (final d in divisions) {
    if (d.id == divisionId) return d.decoupeEnPhases;
  }
  return null;
}

final divisionsProvider = FutureProvider.autoDispose<List<Division>>((
  ref,
) async {
  final rows = await socle
      .from('divisions')
      .select()
      .order('ordre', ascending: true);
  return rows.map(Division.fromJson).toList();
});
