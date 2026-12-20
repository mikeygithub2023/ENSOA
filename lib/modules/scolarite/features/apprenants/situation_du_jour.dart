import '../../models/absence.dart';
import '../../models/apprenant.dart';
import '../../models/consultation_medicale.dart';
import '../../models/local_disciplinaire.dart';
import '../../models/permission.dart';

/// Ce qui retient quelqu'un hors des rangs, le jour de la prise d'armes.
///
/// LE REPOS MÉDICAL ET L'HOSPITALISATION NE FONT QU'UNE RUBRIQUE :
/// [CategorieSpa.malade]. Le commandement compte ceux qui manquent parce
/// qu'ils sont malades — qu'ils soient gardés à l'infirmerie ou renvoyés
/// dans leur chambre avec trois jours de repos, ils ne sont pas sur les
/// rangs, et deux cases séparées obligeaient à additionner de tête. Le
/// détail, lui, ne se perd pas : il est écrit devant chaque nom.
enum CategorieSpa { present, permissionnaire, consultant, malade, auxArrets, absent }

/// La catégorie d'un apprenant ce jour-là, et en quelques mots ce qui l'y
/// met. [detail] est nul pour un présent, qui n'a rien à expliquer.
class SituationDuJour {
  const SituationDuJour(this.categorie, {this.detail});

  final CategorieSpa categorie;

  /// « Hospitalisé », « Repos médical jusqu'au 07/12 », « Absence non
  /// justifiée »… Ce que l'on lit devant le nom quand la rubrique est
  /// dépliée.
  final String? detail;
}

/// Détermine la situation d'un apprenant pour [jour], par ordre de
/// priorité : malade > consultant > permissionnaire > aux arrêts >
/// absent > présent. Un même apprenant ne peut apparaître que dans une
/// seule rubrique, même si plusieurs événements se chevauchent.
///
/// Les arrêts passent après l'infirmerie : un puni que le médecin garde est
/// compté là où il est. Ils passent avant l'absence, car un puni n'est pas
/// introuvable — on sait exactement où il est.
///
/// [jour] est un paramètre, et non `DateTime.now()` pris au passage :
/// sans cela rien de ce qui dépend de la date ne se vérifierait, puisque
/// la date serait toujours celle de la vérification.
SituationDuJour situationDuJour({
  required String apprenantId,
  required Iterable<Permission> permissions,
  required Iterable<Absence> absences,
  required Iterable<ConsultationMedicale> consultations,
  required Iterable<LocalDisciplinaire> locaux,
  required DateTime jour,
}) {
  final j = jourSeul(jour);

  final consultationsApprenant = consultations.where(
    (c) => c.apprenantId == apprenantId,
  );
  final consultationsDuJour = consultationsApprenant.where(
    (c) => _memeJour(c.dateSouhaitee, j),
  );

  for (final c in consultationsDuJour) {
    if (c.hospitalisationInterne || c.hospitalisationExterne) {
      return SituationDuJour(
        CategorieSpa.malade,
        detail: _detailHospitalisation(c),
      );
    }
  }
  // Un repos médical court à partir du jour de la consultation qui l'a
  // délivré : tant qu'il n'est pas écoulé, l'apprenant n'est pas sur les
  // rangs, même si la consultation date de plusieurs jours.
  for (final c in consultationsApprenant) {
    if (enReposMedical(c, j)) {
      return SituationDuJour(
        CategorieSpa.malade,
        detail: 'Repos médical jusqu\'au ${_jourMois(finDuRepos(c))}',
      );
    }
  }
  if (consultationsDuJour.isNotEmpty) {
    return SituationDuJour(
      CategorieSpa.consultant,
      detail: _detailConsultation(consultationsDuJour.first),
    );
  }

  for (final p in permissions) {
    if (p.apprenantId != apprenantId) continue;
    if (!_enPermission(p, j)) continue;
    return SituationDuJour(
      CategorieSpa.permissionnaire,
      detail: 'Retour le ${_jourMois(p.dateRetour)}',
    );
  }

  for (final l in locaux) {
    if (l.apprenantId != apprenantId) continue;
    if (!l.estAuxArretsLe(j)) continue;
    return SituationDuJour(
      CategorieSpa.auxArrets,
      detail: 'Arrêts jusqu\'au ${_jourMois(l.dateFinPrevue)}',
    );
  }

  for (final a in absences) {
    if (a.apprenantId != apprenantId) continue;
    if (a.dateDebut.isAfter(j)) continue;
    if (a.dateFin != null && a.dateFin!.isBefore(j)) continue;
    return SituationDuJour(
      CategorieSpa.absent,
      detail: a.justifiee ? 'Absence justifiée' : 'Absence non justifiée',
    );
  }

  return const SituationDuJour(CategorieSpa.present);
}

/// Une hospitalisation dit où : à l'infirmerie de l'école, ou dehors. Le
/// lieu est écrit quand il est connu, car « hospitalisé » seul n'indique
/// pas où aller le chercher.
String _detailHospitalisation(ConsultationMedicale c) {
  final lieu = c.hospitalisationInterne
      ? c.hospitalisationInterneLieu
      : c.hospitalisationExterneLieu;
  final ou = c.hospitalisationInterne ? 'Hospitalisé (interne)' : 'Hospitalisé (externe)';
  if (lieu == null || lieu.trim().isEmpty) return ou;
  return '$ou — ${lieu.trim()}';
}

/// La pathologie quand le médecin l'a déjà retenue ; sinon le type de la
/// consultation, qui est tout ce que l'on sait d'elle à ce moment-là.
String _detailConsultation(ConsultationMedicale c) {
  final pathologie = c.pathologie;
  if (pathologie != null) return pathologie.label;
  return c.type == ConsultationType.urgence ? 'Urgence' : 'Consultation';
}

/// La permission retient l'intéressé du jour du départ au jour du retour,
/// celui-ci compris. Le statut du modèle n'est pas utilisé ici : il se
/// calcule sur `DateTime.now()`, donc il ignore [jour].
bool _enPermission(Permission p, DateTime jour) {
  final depart = jourSeul(p.dateDepart);
  final retour = jourSeul(p.dateRetour);
  return !jour.isBefore(depart) && !jour.isAfter(retour);
}

bool _memeJour(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

DateTime jourSeul(DateTime date) => DateTime(date.year, date.month, date.day);

/// Le repos délivré par le médecin couvre `joursRepos` jours à compter du
/// jour de la consultation, celui-ci compris — un repos de 3 jours prescrit
/// lundi court donc jusqu'à mercredi inclus.
bool enReposMedical(ConsultationMedicale consultation, DateTime jour) {
  final jours = consultation.joursRepos;
  if (jours == null || jours <= 0) return false;
  final debut = jourSeul(consultation.dateSouhaitee);
  final ecart = jourSeul(jour).difference(debut).inDays;
  return ecart >= 0 && ecart < jours;
}

/// Le dernier jour couvert par le repos, celui-ci compris.
DateTime finDuRepos(ConsultationMedicale consultation) {
  final debut = jourSeul(consultation.dateSouhaitee);
  return DateTime(debut.year, debut.month, debut.day + (consultation.joursRepos ?? 1) - 1);
}

String _jourMois(DateTime date) =>
    '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}';

// ===========================================================================
// QUI L'ÉCOLE COMPTE, QUI ELLE A REÇU, QUI ELLE A RENDU
// ===========================================================================
//
// Trois listes tirées du même effectif, et trois règles écrites une fois.
// Elles vivent ici, avec le reste du classement de la prise d'armes, parce
// que c'est le même sujet : qui est là, ce matin, et à quel titre.

/// L'effectif que la Situation de Prise d'Armes ventile : ceux qui sont
/// encore à l'école.
///
/// Un militaire reversé en est retiré, et c'est tout l'objet de cette
/// fonction. Sa fiche demeure — on garde son passage —, mais il sert
/// ailleurs : le compter parmi les présents, c'est annoncer au rapport un
/// effectif que l'école n'a pas.
List<Apprenant> presentsALEcole(Iterable<Apprenant> effectif) =>
    effectif.where((a) => a.estALEcole).toList();

/// Ceux que l'école vient de recevoir et qu'elle n'a pas encore fondus dans
/// son personnel, du dernier arrivé au premier.
///
/// L'ordre vient du nom, faute de mieux : la date d'affectation est au
/// journal des mouvements, pas sur la fiche, et cette fonction ne connaît
/// que les fiches. L'écran, lui, dispose du journal et range par date.
List<Apprenant> nouveauxAffectes(Iterable<Apprenant> effectif) =>
    effectif.where((a) => a.nouvelAffecte && a.estALEcole).toList()
      ..sort(_parNom);

/// Ceux que l'école a rendus à une autre unité. C'est l'historique : ils ne
/// comptent plus nulle part, mais ils ont servi ici et cela se lit encore.
List<Apprenant> rendusAUneAutreUnite(Iterable<Apprenant> effectif) =>
    effectif.where((a) => !a.estALEcole).toList()..sort(_parNom);

int _parNom(Apprenant a, Apprenant b) {
  final parNom = a.nom.compareTo(b.nom);
  return parNom != 0 ? parNom : a.prenom.compareTo(b.prenom);
}
