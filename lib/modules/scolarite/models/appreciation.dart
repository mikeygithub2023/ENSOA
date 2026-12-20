/// Les appréciations hebdomadaires des cadres sur les élèves.
///
/// Les notes disent ce qu'un élève sait ; elles ne disent pas ce qu'il est
/// au rang. Ces appréciations tiennent l'autre moitié — tenue, discipline,
/// esprit de corps, initiative —, semaine après semaine, pour qu'on voie
/// une évolution plutôt qu'un verdict de fin de phase.
///
/// Rien ici ne touche la notation : ni module, ni contrôle, ni bulletin.
library;

/// Une rubrique du catalogue : ce sur quoi un cadre apprécie.
///
/// Le catalogue appartient à l'école, qui l'amende depuis l'application.
/// Une rubrique qu'on retire du service se désactive au lieu de s'effacer,
/// pour que les appréciations déjà portées gardent leur sens.
class RubriqueAppreciation {
  const RubriqueAppreciation({
    required this.id,
    required this.libelle,
    required this.ordre,
    required this.active,
  });

  final String id;
  final String libelle;

  /// L'ordre voulu par l'école, qui n'est pas l'ordre alphabétique.
  final int ordre;

  final bool active;

  factory RubriqueAppreciation.fromJson(Map<String, dynamic> json) =>
      RubriqueAppreciation(
        id: json['id'] as String,
        libelle: json['libelle'] as String,
        ordre: (json['ordre'] as num?)?.toInt() ?? 0,
        active: json['active'] as bool? ?? true,
      );
}

/// Ce que vaut une étoile. Sans cette table, trois étoiles ne veulent pas
/// dire la même chose chez deux commandants.
String libelleEtoiles(int etoiles) => switch (etoiles) {
  1 => 'Insuffisant',
  2 => 'Passable',
  3 => 'Satisfaisant',
  4 => 'Bien',
  5 => 'Très bien',
  _ => '—',
};

/// Le lundi de la semaine où tombe [jour].
///
/// La semaine est désignée par son lundi, et non par un numéro : un entier
/// « semaine 48 » se compare mal d'une année à l'autre, une date se trie et
/// se soustrait. La base impose la même règle en contrainte.
DateTime lundiDe(DateTime jour) {
  final j = DateTime(jour.year, jour.month, jour.day);
  return j.subtract(Duration(days: j.weekday - DateTime.monday));
}

/// Cette semaine se laisse-t-elle encore écrire ?
///
/// La semaine courante et celle qui précède : un cadre remplit souvent le
/// lundi la semaine qui vient de s'achever. Au-delà, l'appréciation est un
/// fait daté qu'on ne récrit plus — l'administrateur excepté, ce que la
/// base tranche et non l'écran.
bool semaineOuverte(DateTime semaine, {DateTime? le}) {
  final courante = lundiDe(le ?? DateTime.now());
  final s = lundiDe(semaine);
  return !s.isAfter(courante) &&
      !s.isBefore(courante.subtract(const Duration(days: 7)));
}

/// Une appréciation : un cadre, un élève, une semaine.
///
/// [etoiles] n'a d'entrée que pour les rubriques réellement notées.
/// **L'absence est « non évalué »**, et ce n'est pas une mauvaise note : un
/// cadre qui n'a rien observé ne doit pas être forcé de juger, sans quoi
/// les moyennes mentent.
class Appreciation {
  const Appreciation({
    required this.id,
    required this.apprenantId,
    required this.auteurNom,
    required this.semaine,
    required this.etoiles,
    this.auteurId,
    this.observation,
  });

  final String id;
  final String apprenantId;

  /// Le nom est gardé à côté de l'identifiant, et non à la place : un cadre
  /// muté dont on ferme le compte ne doit pas laisser une appréciation
  /// anonyme derrière lui.
  final String? auteurId;
  final String auteurNom;

  /// Le lundi de la semaine appréciée.
  final DateTime semaine;

  final String? observation;

  /// Les étoiles portées, par identifiant de rubrique.
  final Map<String, int> etoiles;

  /// La moyenne des seules rubriques renseignées, ou `null` si aucune ne
  /// l'est. Jamais zéro : une appréciation vide n'est pas une mauvaise
  /// appréciation.
  double? get moyenne {
    if (etoiles.isEmpty) return null;
    final somme = etoiles.values.reduce((a, b) => a + b);
    return somme / etoiles.length;
  }

  factory Appreciation.fromJson(Map<String, dynamic> json) {
    final lignes =
        (json['appreciation_etoiles'] as List<dynamic>? ?? const [])
            .cast<Map<String, dynamic>>();
    return Appreciation(
      id: json['id'] as String,
      apprenantId: json['apprenant_id'] as String,
      auteurId: json['auteur_id'] as String?,
      auteurNom: (json['auteur_nom'] as String?) ?? '',
      semaine: DateTime.parse(json['semaine'] as String),
      observation: json['observation'] as String?,
      etoiles: {
        for (final l in lignes)
          l['rubrique_id'] as String: (l['etoiles'] as num).toInt(),
      },
    );
  }
}

/// Ce que rendent les vues de moyennes — pour un élève, une section ou une
/// promotion, sur une semaine.
///
/// [valeurs] compte les étoiles qui ont servi au calcul, et non les élèves
/// ni les rubriques : c'est ce qui dit si la moyenne pèse quelque chose. Une
/// section à 4,8 sur trois valeurs ne vaut pas une section à 4,8 sur deux
/// cents.
class MoyenneAppreciation {
  const MoyenneAppreciation({
    required this.cle,
    required this.semaine,
    required this.moyenne,
    required this.valeurs,
    required this.sujets,
  });

  /// L'élève, la section ou la promotion, selon la vue lue.
  final String cle;

  final DateTime semaine;
  final double moyenne;
  final int valeurs;

  /// Le nombre d'auteurs (vue élève) ou d'élèves (vues section et
  /// promotion) derrière cette moyenne.
  final int sujets;

  factory MoyenneAppreciation.fromJson(
    Map<String, dynamic> json, {
    required String colonneCle,
    required String colonneSujets,
  }) => MoyenneAppreciation(
    cle: json[colonneCle] as String,
    semaine: DateTime.parse(json['semaine'] as String),
    moyenne: (json['moyenne'] as num).toDouble(),
    valeurs: (json['valeurs'] as num).toInt(),
    sujets: (json[colonneSujets] as num?)?.toInt() ?? 0,
  );
}
