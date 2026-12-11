import 'package:sig_ensoa/core/roles.dart';

/// « DUPONT », « DUPONT et MARTIN », « DUPONT, MARTIN et DIALLO ».
///
/// Les noms vides sont écartés : la base en recopie un par destinataire, et
/// il reste vide quand le compte a disparu sans qu'aucun nom n'ait été gardé.
/// Une virgule devant du vide se verrait.
///
/// Écrite ici, et non dans chaque tâche : la tâche d'activité et la tâche
/// quotidienne en ont toutes deux besoin, et deux copies finissent par
/// diverger sur la conjonction.
String enumererNoms(Iterable<String> noms) {
  final propres = noms.where((n) => n.trim().isNotEmpty).toList();
  if (propres.isEmpty) return '';
  if (propres.length == 1) return propres.first;
  final debut = propres.sublist(0, propres.length - 1).join(', ');
  return '$debut et ${propres.last}';
}

/// Service/acteur auquel l'Officier Adjoint peut confier une tâche sur une
/// activité. Distinct de [RoleLogistique] : plusieurs rôles applicatifs peuvent, à
/// terme, se rattacher au même acteur (ex. Santé aujourd'hui minimal).
enum ActeurTache { st, garage, armurerie, sante }

extension ActeurTacheLabel on ActeurTache {
  String get label {
    switch (this) {
      case ActeurTache.st:
        return 'Soutien pétrolier';
      case ActeurTache.garage:
        return 'Garage';
      case ActeurTache.armurerie:
        return 'Armurerie';
      case ActeurTache.sante:
        return 'Service de santé';
    }
  }
}

/// Rôle applicatif habilité à voir/traiter les tâches de cet acteur — null
/// si aucun rôle connecté ne correspond (l'acteur existe pour la
/// planification même sans utilisateur applicatif dédié pour l'instant).
extension ActeurTacheRole on ActeurTache {
  RoleLogistique get role {
    switch (this) {
      case ActeurTache.st:
        return RoleLogistique.soutienPetrolier;
      case ActeurTache.garage:
        return RoleLogistique.garage;
      case ActeurTache.armurerie:
        return RoleLogistique.armurerie;
      case ActeurTache.sante:
        return RoleLogistique.sante;
    }
  }
}

/// Trouve l'acteur correspondant au rôle connecté, s'il y en a un — sert à
/// filtrer "Mes tâches" sans dupliquer le mapping à chaque écran.
ActeurTache? acteurPourRole(RoleLogistique role) {
  for (final a in ActeurTache.values) {
    if (a.role == role) return a;
  }
  return null;
}

enum StatutActivite { planifiee, enCours, terminee, annulee }

extension StatutActiviteLabel on StatutActivite {
  String get label {
    switch (this) {
      case StatutActivite.planifiee:
        return 'Planifiée';
      case StatutActivite.enCours:
        return 'En cours';
      case StatutActivite.terminee:
        return 'Terminée';
      case StatutActivite.annulee:
        return 'Annulée';
    }
  }
}

/// aFaire → l'acteur exécute → terminee (en attente de validation OA) →
/// validee (clôturée par l'OA).
///
/// annulee est hors de ce cours : une tâche ne s'y met pas d'elle-même, elle
/// y tombe quand son activité est annulée. Il n'y a plus rien à faire, et
/// plus rien à viser.
enum StatutTache { aFaire, terminee, validee, annulee }

extension StatutTacheLabel on StatutTache {
  String get label {
    switch (this) {
      case StatutTache.aFaire:
        return 'À faire';
      case StatutTache.terminee:
        return 'En attente de validation';
      case StatutTache.validee:
        return 'Validée';
      case StatutTache.annulee:
        return 'Annulée';
    }
  }
}

/// Ce qui presse dans la liste quotidienne de quelqu'un.
enum PrioriteTache { normale, importante, urgente }

extension PrioriteTacheLabel on PrioriteTache {
  String get label => switch (this) {
    PrioriteTache.normale => 'Normale',
    PrioriteTache.importante => 'Importante',
    PrioriteTache.urgente => 'Urgente',
  };
}

/// Une tâche de la liste de quelqu'un, hors de toute activité : il se l'écrit,
/// ou un administrateur la lui impute. Elle se coche, sans validation.
///
/// ELLE VA À PLUSIEURS depuis le 11/12/2026, et reste alors **une seule
/// tâche** : le premier qui la coche la ferme pour tout le monde, et
/// [termineePar] retient lequel. Même règle que la tâche d'activité, choisie
/// par le commandement le 10/12/2026 et préférée à une ligne par personne.
class TacheQuotidienne {
  final String id;
  final String description;
  final DateTime? echeance;
  final PrioriteTache priorite;

  /// Les destinataires, dans l'ordre où ils ont été choisis.
  ///
  /// Jamais vide : la base l'interdit (`tache_quotidienne_destinataire_
  /// present`), et [assigneA] lit le premier sans précaution.
  final List<String> assignes;

  /// Leurs noms, recopiés par la base : un agent n'a pas accès à la fiche des
  /// autres, mais il doit pouvoir lire leurs noms.
  final List<String> assignesNoms;

  final String? creePar;
  final String creeParNom;
  final DateTime? termineeLe;

  /// Qui a coché. La base le constate ; l'application ne le déclare pas.
  final String? termineePar;
  final String termineeParNom;

  const TacheQuotidienne({
    required this.id,
    required this.description,
    this.echeance,
    this.priorite = PrioriteTache.normale,
    required this.assignes,
    this.assignesNoms = const [],
    this.creePar,
    this.creeParNom = '',
    this.termineeLe,
    this.termineePar,
    this.termineeParNom = '',
  }) : assert(assignes.length > 0, 'une tâche a au moins un destinataire');

  /// Le premier destinataire, celui que la base recopie dans `assigne_a`.
  String get assigneA => assignes.first;

  /// Son nom, pour tout ce qui n'en lit encore qu'un.
  String get assigneNom => assignesNoms.isEmpty ? '' : assignesNoms.first;

  /// Les noms prêts à lire : « DUPONT et MARTIN ».
  String get nomsDesAssignes => enumererNoms(assignesNoms);

  bool get faite => termineeLe != null;

  /// Imposée par quelqu'un d'autre : un nom au moins n'est pas celui de
  /// l'auteur. Une tâche qu'on s'écrit à soi-même ne l'est pas, même si on
  /// se l'écrit à plusieurs.
  bool get imputee => assignes.any((a) => a != creePar);

  /// Cette tâche m'attend-elle ?
  bool mAttend(String? moi) => moi != null && assignes.contains(moi);
}

class Activite {
  final String id;
  final String titre;
  final String? description;
  final DateTime dateActivite;

  /// La fin, quand l'activité dure plus d'un instant — une revue, un stage,
  /// une permission de détente. Nulle pour ce qui tient sur une seule date.
  final DateTime? dateFin;

  final String? lieu;
  final StatutActivite statut;
  final String creePar;
  final DateTime creeLe;

  const Activite({
    required this.id,
    required this.titre,
    this.description,
    required this.dateActivite,
    this.dateFin,
    this.lieu,
    this.statut = StatutActivite.planifiee,
    required this.creePar,
    required this.creeLe,
  });

  /// Le moment où l'activité cesse. Sans plage, c'est sa date.
  ///
  /// ⚠ C'EST CETTE DATE QUI DIT SI UNE ACTIVITÉ EST PASSÉE, jamais
  /// [dateActivite] : une revue commencée hier et qui dure jusqu'à demain
  /// est toujours en cours, et disparaîtrait des listes si l'on se fiait à
  /// son début.
  DateTime get fin => dateFin ?? dateActivite;

  bool get surPlusieursJours {
    final f = dateFin;
    if (f == null) return false;
    final d = dateActivite.toLocal();
    final a = f.toLocal();
    return d.year != a.year || d.month != a.month || d.day != a.day;
  }

  /// « 12/12/2026 », ou « du 12/12/2026 au 15/12/2026 ».
  ///
  /// Le formateur est passé par l'appelant : chaque écran a le sien, l'un
  /// avec l'heure, l'autre sans, et il n'y a pas de raison de les unifier
  /// ici.
  String periode(String Function(DateTime) format) {
    if (!surPlusieursJours) return format(dateActivite.toLocal());
    return 'du ${format(dateActivite.toLocal())} '
        'au ${format(dateFin!.toLocal())}';
  }
}

class TacheActivite {
  final String id;
  final String activiteId;

  /// Le service d'origine à qui la tâche est confiée — null quand elle va
  /// à un profil créé en base, ou à une personne seule. Au plus un service,
  /// et un destinataire au moins : la base le vérifie, car une tâche sans
  /// destinataire ne paraîtrait sur l'écran de personne.
  final ActeurTache? acteur;

  final String? profilPersonnaliseId;

  /// Le nom du service, lu en même temps que la tâche. Sans lui, l'écran
  /// afficherait un identifiant.
  final String? profilPersonnaliseLibelle;

  /// Les personnes désignées : dans le service, ou seules, sans service.
  ///
  /// ⚠ UNE SEULE TÂCHE, PLUSIEURS DESTINATAIRES. Le premier qui la
  /// déclare faite la ferme pour tout le monde — c'est la règle voulue, et
  /// c'est lui que [termineePar] retient.
  final List<String> assignes;

  /// Leurs noms, recopiés par la base, dans le même ordre. Gardés même
  /// quand un compte disparaît : la tâche dit encore à qui elle allait.
  final List<String> assignesNoms;

  final String description;
  final DateTime? dateLimite;
  final StatutTache statut;
  final String? termineePar;
  final DateTime? termineeLe;
  final DateTime? valideeLe;
  final String? commentaire;

  const TacheActivite({
    required this.id,
    required this.activiteId,
    this.acteur,
    this.profilPersonnaliseId,
    this.profilPersonnaliseLibelle,
    this.assignes = const [],
    this.assignesNoms = const [],
    required this.description,
    this.dateLimite,
    this.statut = StatutTache.aFaire,
    this.termineePar,
    this.termineeLe,
    this.valideeLe,
    this.commentaire,
  });

  /// Le service, s'il y en a un.
  String? get service =>
      acteur?.label ??
      profilPersonnaliseLibelle ??
      (profilPersonnaliseId != null ? 'Service retiré' : null);

  /// Le premier destinataire nommé, celui que la base recopie dans
  /// `assigne_a`. Nul quand la tâche va à un service entier.
  String? get assigneA => assignes.isEmpty ? null : assignes.first;

  /// Les noms des destinataires, prêts à lire.
  String get nomsDesAssignes => enumererNoms(assignesNoms);

  /// Cette tâche m'attend-elle ?
  bool mAttend(String? moi) => moi != null && assignes.contains(moi);

  /// Comment on nomme son destinataire à l'écran : le service, les
  /// personnes, ou les deux.
  String get destinataire {
    final s = service;
    final p = nomsDesAssignes;
    if (s != null && p.isNotEmpty) return '$s — $p';
    if (p.isNotEmpty) return p;
    return s ?? 'Destinataire retiré';
  }

  bool get enRetard =>
      statut == StatutTache.aFaire &&
      dateLimite != null &&
      dateLimite!.isBefore(DateTime.now());
}

/// Quelqu'un à qui l'on peut confier une tâche d'activité : un compte actif
/// de l'école.
class PersonneAssignable {
  final String id;
  final String nom;
  final String? roleLogistique;
  final String? profilPersonnaliseId;

  const PersonneAssignable({
    required this.id,
    required this.nom,
    this.roleLogistique,
    this.profilPersonnaliseId,
  });

  /// Travaille-t-elle pour ce service ? La même règle que
  /// `logistique.est_du_service`, côté base.
  bool estDuService({ActeurTache? acteur, String? profilPersonnaliseId}) {
    if (profilPersonnaliseId != null) {
      return this.profilPersonnaliseId == profilPersonnaliseId;
    }
    return switch (acteur) {
      ActeurTache.st =>
        roleLogistique == 'chef_soutien_technique' ||
            roleLogistique == 'soutien_petrolier',
      ActeurTache.garage => roleLogistique == 'garage',
      ActeurTache.armurerie => roleLogistique == 'armurerie',
      ActeurTache.sante => roleLogistique == 'sante',
      null => false,
    };
  }
}
