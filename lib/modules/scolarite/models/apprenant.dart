/// Ce qu'une fiche décrit.
///
/// `personnel` est venu avec la Division de Commandement et Logistique :
/// elle n'instruit personne, elle regroupe le personnel de l'école. Ce
/// personnel reçoit la même fiche que les élèves — la prise d'armes du
/// matin compte toute l'école, et une permission se tient de la même façon
/// pour un adjudant que pour un élève —, mais il n'est pas en formation :
/// ni promotion, ni phase, ni section, ni note. La base le fait respecter.
enum ApprenantType { eleve, stagiaire, personnel }

ApprenantType apprenantTypeFromString(String value) {
  return ApprenantType.values.firstWhere(
    (t) => t.name == value,
    orElse: () => ApprenantType.eleve,
  );
}

/// L'âge atteint à [le], en années révolues.
///
/// L'état nominatif porte une colonne AGE ; elle n'est pas reprise en base,
/// car un âge rangé vieillit mal — celui d'un classeur de mai serait faux en
/// novembre. Il se recalcule à chaque ouverture de la fiche.
///
/// Rend `null` sans date de naissance, et aussi quand la date est à venir :
/// mieux vaut ne rien dire qu'annoncer un âge négatif.
int? ageEnAnnees(DateTime? naissance, {DateTime? le}) {
  if (naissance == null) return null;
  final jour = le ?? DateTime.now();
  var ans = jour.year - naissance.year;
  final anniversairePasse =
      jour.month > naissance.month ||
      (jour.month == naissance.month && jour.day >= naissance.day);
  if (!anniversairePasse) ans -= 1;
  return ans < 0 ? null : ans;
}

/// La « durée en unité » de l'état nominatif : « 3 ans 2 mois » depuis
/// [arrivee], au jour [le] (aujourd'hui par défaut).
///
/// Le classeur de la DORH la calcule à l'ouverture (DATEDIF … TODAY()) ; la
/// base range la date d'arrivée, et la durée se recalcule ici — rangée, elle
/// serait fausse le mois suivant. Nulle sans date, ou pour une arrivée à
/// venir.
String? dureeEnUnite(DateTime? arrivee, {DateTime? le}) {
  if (arrivee == null) return null;
  final jour = le ?? DateTime.now();
  var mois = (jour.year - arrivee.year) * 12 + (jour.month - arrivee.month);
  if (jour.day < arrivee.day) mois -= 1;
  if (mois < 0) return null;
  final ans = mois ~/ 12;
  final reste = mois % 12;
  final partAns = ans == 0 ? null : (ans == 1 ? '1 an' : '$ans ans');
  final partMois = reste == 0 && ans > 0 ? null : '$reste mois';
  return [?partAns, ?partMois].join(' ');
}

/// Ce qui tient lieu du matricule d'un officier à l'écran ([Apprenant.matriculeSecret]).
const mentionMatriculeSecret = 'S/M';

/// La catégorie DORH, écrite en toutes lettres.
///
/// L'état nominatif la tient en trois lettres — OFF, SOF, MDR. Sur une fiche
/// on la lit en entier, le sigle restant entre parenthèses : c'est lui qui
/// figure sur les listes reçues, et on doit pouvoir rapprocher les deux.
/// Un sigle inconnu est rendu tel quel plutôt que traduit de travers.
String? libelleCategorie(String? categorie) => switch (categorie?.trim()) {
  null || '' => null,
  'OFF' => 'Officier (OFF)',
  'SOF' => 'Sous-officier (SOF)',
  'MDR' => 'Militaire du rang (MDR)',
  final autre => autre,
};

extension ApprenantTypeLabel on ApprenantType {
  String get label => switch (this) {
    ApprenantType.eleve => 'Élève',
    ApprenantType.stagiaire => 'Stagiaire',
    ApprenantType.personnel => 'Personnel',
  };
}

/// [reverse] : un militaire de l'école reversé dans une autre unité. Sa
/// fiche reste, mais il ne compte plus dans l'effectif. Il ne se pose que
/// par un mouvement (voir `mouvement_personnel.dart`).
enum ApprenantStatut { actif, radie, diplome, suspendu, reverse }

ApprenantStatut apprenantStatutFromString(String value) {
  return ApprenantStatut.values.firstWhere(
    (s) => s.name == value,
    orElse: () => ApprenantStatut.actif,
  );
}

extension ApprenantStatutLabel on ApprenantStatut {
  String get label => switch (this) {
    ApprenantStatut.actif => 'Actif',
    ApprenantStatut.radie => 'Radié',
    ApprenantStatut.diplome => 'Diplômé',
    ApprenantStatut.suspendu => 'Suspendu',
    ApprenantStatut.reverse => 'Reversé',
  };
}

/// Fiche signalétique complète d'un élève/stagiaire (DFS) : identité de
/// base + affectation, plus toutes les rubriques facultatives saisies à
/// l'enregistrement (filiation, contact d'urgence, données médicales,
/// formation civile, photo).
class Apprenant {
  const Apprenant({
    required this.id,
    required this.divisionId,
    required this.type,
    required this.nom,
    required this.prenom,
    required this.statut,
    this.profileId,
    this.classeId,
    this.promotionId,
    this.sectionId,
    this.matricule,
    this.grade,
    this.sexe,
    this.telephone,
    this.ethnie,
    this.dateNaissance,
    this.lieuNaissance,
    this.situationMatrimoniale,
    this.nombreEnfants,
    this.nomPere,
    this.nomMere,
    this.contact,
    this.email,
    this.urgenceNom,
    this.urgenceLien,
    this.urgenceContact,
    this.tailleCm,
    this.poidsKg,
    this.groupeSanguin,
    this.qualification,
    this.permisConduire,
    this.photoPath,
    this.categorie,
    this.codeGrade,
    this.numeroMecano,
    this.dateDebutService,
    this.dateNomination,
    this.dateRetraite,
    this.positionStatutaire,
    this.unite,
    this.dateArriveeUnite,
    this.nouvelAffecte = false,
    this.serviceAffectation,
    this.emploiTenu,
    this.diplomeMilitaire,
    this.diplomeMilitaireObtenuLe,
    this.diplomeCivil,
    this.domaine,
    this.regieDorh,
    this.regieSolde,
    this.matriculeSolde,
    this.observations,
    this.deletionRequestedAt,
    this.deletionRequestedBy,
  });

  final String id;
  final String divisionId;
  final String? profileId;
  final ApprenantType type;
  final String? matricule;
  final String nom;
  final String prenom;

  /// La phase qu'il suit aujourd'hui. Nulle pour le personnel.
  final String? classeId;

  /// La promotion où il est inscrit — c'est elle qui le rattache à l'école,
  /// et elle ne change pas d'une phase à l'autre (migration 065). Nulle
  /// pour un stagiaire comme pour le personnel.
  final String? promotionId;

  /// La section de sa promotion. Nulle tant que la répartition n'est pas
  /// faite — et nulle à jamais pour un stagiaire ou le personnel.
  final String? sectionId;

  final ApprenantStatut statut;

  final String? grade;

  /// « M » ou « F », nul tant que la fiche ne le précise pas. C'est lui
  /// qui décide du barème appliqué aux épreuves sportives (migration 052) :
  /// sans lui, la performance reste sans note.
  final String? sexe;

  final String? telephone;
  final String? ethnie;
  final DateTime? dateNaissance;
  final String? lieuNaissance;
  final String? situationMatrimoniale;
  final int? nombreEnfants;
  final String? nomPere;
  final String? nomMere;
  final String? contact;
  final String? email;
  final String? urgenceNom;
  final String? urgenceLien;
  final String? urgenceContact;
  final num? tailleCm;
  final num? poidsKg;
  final String? groupeSanguin;
  final String? qualification;
  final String? permisConduire;
  final String? photoPath;

  // --- L'état nominatif ----------------------------------------------------
  // Ce que la Direction des Ressources Humaines tient d'un militaire, et que
  // la fiche signalétique de l'école — écrite pour un élève — ignorait. Tout
  // y est facultatif : un élève fraîchement incorporé n'en porte rien, le
  // personnel de l'école en porte tout.

  /// OFF, SOF ou MDR : officier, sous-officier, militaire du rang.
  final String? categorie;

  /// Le code hiérarchique du grade dans l'état nominatif DORH, repris tel
  /// quel. Il n'ordonne pas une prise d'armes : plusieurs grades partagent
  /// un code dans les listes reçues.
  final int? codeGrade;

  /// Le numéro mécanographique, unique dans toute l'armée. C'est par lui
  /// qu'on reconnaît un militaire quand le matricule manque.
  final String? numeroMecano;

  final DateTime? dateDebutService;

  /// Nomination au grade actuel — pas à l'emploi tenu.
  final DateTime? dateNomination;

  final DateTime? dateRetraite;

  /// Personnel au service, mis à disposition, en stage, en opérations
  /// extérieures, en congé sanitaire. À ne pas confondre avec [statut], qui
  /// dit si la fiche est active.
  final String? positionStatutaire;

  /// L'unité d'appartenance (colonne UNITES de l'état nominatif) : ENSOA,
  /// ou l'unité d'accueil d'un militaire reversé.
  final String? unite;

  /// Le jour où il est arrivé dans son unité ; la « durée en unité » de
  /// l'état nominatif s'en déduit ([dureeEnUnite]).
  final DateTime? dateArriveeUnite;

  /// Vrai tant que ce militaire porte le titre de NOUVEL AFFECTÉ : il vient
  /// d'arriver et n'a pas encore été fondu dans le personnel de l'école.
  ///
  /// Le titre se donne par le bouton « Nouvel affecté », qui ouvre la fiche
  /// et inscrit le mouvement du même geste ; il s'éteint le jour où
  /// l'administrateur ou le chef du bureau RH le décide — c'est un acte, pas
  /// un délai. Un reversement l'éteint aussi : un homme rendu à une autre
  /// unité n'est plus un nouvel arrivant de celle-ci.
  ///
  /// Toujours faux pour un élève ou un stagiaire.
  final bool nouvelAffecte;

  final String? serviceAffectation;
  final String? emploiTenu;
  final String? diplomeMilitaire;
  final DateTime? diplomeMilitaireObtenuLe;
  final String? diplomeCivil;

  /// Le domaine de spécialité DORH : OMT-INF, SAN MED, SIC-EXP...
  final String? domaine;

  final String? regieDorh;
  final String? regieSolde;

  /// Le matricule tenu par la solde, qui n'est pas toujours le matricule
  /// militaire : les deux fichiers ont vécu séparément.
  final String? matriculeSolde;

  final String? observations;

  final DateTime? deletionRequestedAt;
  final String? deletionRequestedBy;

  /// Cette fiche relève-t-elle de l'état nominatif de la DORH ?
  ///
  /// Le personnel de l'école en relève par nature : ses rubriques paraissent
  /// même vides, car un champ manquant est lui-même une information — on voit
  /// ce que la DORH n'a pas transmis. Un élève fraîchement incorporé n'en
  /// porte rien, et sa fiche ne s'alourdit pas de quinze lignes de tirets.
  ///
  /// Entre les deux il y a le stagiaire, et l'élève dont quelqu'un a renseigné
  /// une rubrique à la main : dès qu'une seule est remplie, elles paraissent
  /// toutes. Mieux vaut montrer un champ vide à côté d'un champ rempli que
  /// cacher ce qui a été saisi.
  bool get aUnEtatNominatif =>
      type == ApprenantType.personnel ||
      categorie != null ||
      codeGrade != null ||
      numeroMecano != null ||
      dateDebutService != null ||
      dateNomination != null ||
      dateRetraite != null ||
      positionStatutaire != null ||
      unite != null ||
      dateArriveeUnite != null ||
      serviceAffectation != null ||
      emploiTenu != null ||
      diplomeMilitaire != null ||
      diplomeMilitaireObtenuLe != null ||
      diplomeCivil != null ||
      domaine != null ||
      regieDorh != null ||
      regieSolde != null ||
      matriculeSolde != null ||
      observations != null;

  /// La formation civile porte-t-elle quelque chose ?
  ///
  /// La carte « Formation civile » tient deux sources : les diplômes
  /// rattachés à la fiche, qui s'affichent en pastilles, et les trois
  /// rubriques de l'état nominatif, qui s'affichent en lignes. Quand les
  /// premiers manquent, la carte annonce « Aucun diplôme renseigné » — et se
  /// contredit aussitôt si une ligne en nomme un. Ce témoin sert à taire ce
  /// message : il ne doit paraître que si la carte est vraiment vide.
  /// Cette fiche relève-t-elle des ressources humaines ?
  ///
  /// Trois rubriques ne regardent que le personnel de l'école : le dossier
  /// de pension, les décorations et le journal des mouvements. Ce sont des
  /// faits de carrière, pas de scolarité — un élève ne part pas à la
  /// retraite depuis l'école, on ne décore pas une promotion en cours
  /// d'instruction, et un élève change de phase, pas de service.
  ///
  /// La règle suit celle des onglets : `Bureau.personnel` est le seul à les
  /// porter, et il ne tient que des fiches de ce type.
  bool get tientDeLaCarriere => type == ApprenantType.personnel;

  /// Est-il encore à l'école ?
  ///
  /// Un militaire reversé a été rendu à une autre unité : sa fiche reste —
  /// on garde son passage — mais il ne figure plus dans l'effectif, ni
  /// parmi les présents de la prise d'armes, ni nulle part ailleurs où
  /// l'école se compte. Les autres statuts (radié, diplômé, suspendu) ne
  /// disent rien du lieu : ils restent comptés, comme avant.
  bool get estALEcole => statut != ApprenantStatut.reverse;

  bool get aUneFormationCivile =>
      (diplomeCivil ?? '').trim().isNotEmpty ||
      (qualification ?? '').trim().isNotEmpty ||
      (permisConduire ?? '').trim().isNotEmpty;

  /// Le nom d'usage militaire : le NOM d'abord, le prénom ensuite.
  ///
  /// C'est ainsi qu'on appelle quelqu'un au rapport, ainsi qu'il se présente,
  /// et ainsi que les listes de l'école sont tenues — un effectif se lit par
  /// ordre alphabétique de nom. L'écrire dans l'autre sens obligeait à
  /// chercher le patronyme au milieu de trois ou quatre prénoms.
  String get nomComplet => '$nom $prenom'.trim();

  /// Le matricule est-il tenu secret ?
  ///
  /// Celui des officiers — code grade DORH de 10 et plus, du sous-lieutenant
  /// au colonel — ne s'affiche pas : l'écran porte « S/M » à la place, et la
  /// fiche offre un bouton pour le voir en cas de besoin (demande de l'école,
  /// 19 décembre 2026).
  bool get matriculeSecret =>
      (codeGrade ?? 0) >= 10 && (matricule ?? '').trim().isNotEmpty;

  /// Le matricule tel qu'un écran ou une liste imprimée le montre : « S/M »
  /// pour un officier, le matricule pour les autres, nul s'il n'y en a pas.
  String? get matriculeAffiche =>
      matriculeSecret ? mentionMatriculeSecret : matricule;
  bool get suppressionDemandee => deletionRequestedAt != null;

  /// Une colonne `date` de Postgres, lue sans emporter la fiche quand elle
  /// contient autre chose qu'une date.
  static DateTime? _jour(Object? valeur) {
    if (valeur is! String || valeur.isEmpty) return null;
    return DateTime.tryParse(valeur);
  }

  factory Apprenant.fromJson(Map<String, dynamic> json) {
    return Apprenant(
      id: json['id'] as String,
      divisionId: json['division_id'] as String,
      profileId: json['profile_id'] as String?,
      type: apprenantTypeFromString(json['type'] as String? ?? 'eleve'),
      matricule: json['matricule'] as String?,
      nom: json['nom'] as String? ?? '',
      prenom: json['prenom'] as String? ?? '',
      classeId: json['classe_id'] as String?,
      promotionId: json['promotion_id'] as String?,
      sectionId: json['section_id'] as String?,
      statut: apprenantStatutFromString(json['statut'] as String? ?? 'actif'),
      grade: json['grade'] as String?,
      sexe: json['sexe'] as String?,
      telephone: json['telephone'] as String?,
      ethnie: json['ethnie'] as String?,
      dateNaissance: json['date_naissance'] == null
          ? null
          : DateTime.tryParse(json['date_naissance'] as String),
      lieuNaissance: json['lieu_naissance'] as String?,
      situationMatrimoniale: json['situation_matrimoniale'] as String?,
      nombreEnfants: json['nombre_enfants'] as int?,
      nomPere: json['nom_pere'] as String?,
      nomMere: json['nom_mere'] as String?,
      contact: json['contact'] as String?,
      email: json['email'] as String?,
      urgenceNom: json['urgence_nom'] as String?,
      urgenceLien: json['urgence_lien'] as String?,
      urgenceContact: json['urgence_contact'] as String?,
      tailleCm: json['taille_cm'] as num?,
      poidsKg: json['poids_kg'] as num?,
      groupeSanguin: json['groupe_sanguin'] as String?,
      qualification: json['qualification'] as String?,
      permisConduire: json['permis_conduire'] as String?,
      photoPath: json['photo_path'] as String?,
      categorie: json['categorie'] as String?,
      codeGrade: (json['code_grade'] as num?)?.toInt(),
      numeroMecano: json['numero_mecano'] as String?,
      dateDebutService: _jour(json['date_debut_service']),
      dateNomination: _jour(json['date_nomination']),
      dateRetraite: _jour(json['date_retraite']),
      positionStatutaire: json['position_statutaire'] as String?,
      unite: json['unite'] as String?,
      dateArriveeUnite: _jour(json['date_arrivee_unite']),
      nouvelAffecte: json['nouvel_affecte'] as bool? ?? false,
      serviceAffectation: json['service_affectation'] as String?,
      emploiTenu: json['emploi_tenu'] as String?,
      diplomeMilitaire: json['diplome_militaire'] as String?,
      diplomeMilitaireObtenuLe: _jour(json['diplome_militaire_obtenu_le']),
      diplomeCivil: json['diplome_civil'] as String?,
      domaine: json['domaine'] as String?,
      regieDorh: json['regie_dorh'] as String?,
      regieSolde: json['regie_solde'] as String?,
      matriculeSolde: json['matricule_solde'] as String?,
      observations: json['observations'] as String?,
      deletionRequestedAt: json['deletion_requested_at'] == null
          ? null
          : DateTime.parse(json['deletion_requested_at'] as String),
      deletionRequestedBy: json['deletion_requested_by'] as String?,
    );
  }
}
