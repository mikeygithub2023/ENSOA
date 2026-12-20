import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:sig_ensoa/modules/logistique/compat.dart';
import 'package:sig_ensoa/core/supabase_client.dart';
import 'package:sig_ensoa/core/chargement.dart';
import 'package:sig_ensoa/core/erreurs.dart';
import 'package:sig_ensoa/features/auth/providers/auth_providers.dart';
import '../models/oa.dart';

StatutActivite _statutActiviteFromDb(String v) {
  switch (v) {
    case 'en_cours':
      return StatutActivite.enCours;
    case 'terminee':
      return StatutActivite.terminee;
    case 'annulee':
      return StatutActivite.annulee;
    default:
      return StatutActivite.planifiee;
  }
}

String _statutActiviteToDb(StatutActivite s) {
  switch (s) {
    case StatutActivite.planifiee:
      return 'planifiee';
    case StatutActivite.enCours:
      return 'en_cours';
    case StatutActivite.terminee:
      return 'terminee';
    case StatutActivite.annulee:
      return 'annulee';
  }
}

Activite _activiteFromRow(Map<String, dynamic> row) => Activite(
  id: row['id'].toString(),
  titre: row['titre'] as String,
  description: row['description'] as String?,
  dateActivite: DateTime.parse(row['date_activite'] as String),
  dateFin: row['date_fin'] != null
      ? DateTime.parse(row['date_fin'] as String)
      : null,
  lieu: row['lieu'] as String?,
  statut: _statutActiviteFromDb(row['statut'] as String),
  creePar: row['cree_par'] as String,
  creeLe: DateTime.parse(row['cree_le'] as String),
);

class ActivitesNotifier extends Notifier<List<Activite>> {
  @override
  List<Activite> build() {
    Future.microtask(refresh);
    return [];
  }

  Future<void> refresh() async {
    final rows = await logistique
        .from('activite')
        .select()
        .order('date_activite', ascending: false);
    state = (rows as List)
        .map((r) => _activiteFromRow(r as Map<String, dynamic>))
        .toList();
    ref.read(chargementProvider.notifier).marquerCharge('activites');
  }

  Future<void> creer({
    required String titre,
    String? description,
    required DateTime dateActivite,
    DateTime? dateFin,
    String? lieu,
  }) async {
    final user = ref.read(sessionProvider)!.user;
    await logistique.from('activite').insert({
      'titre': titre,
      'description': description,
      'date_activite': dateActivite.toIso8601String(),
      'date_fin': dateFin?.toIso8601String(),
      'lieu': lieu,
      'cree_par': user.id,
    });
    await refresh();
  }

  Future<void> changerStatut(String id, StatutActivite statut) async {
    await logistique
        .from('activite')
        .update({'statut': _statutActiviteToDb(statut)})
        .eq('id', int.parse(id));
    await refresh();
  }

  /// Corrige le titre, la description, la date ou le lieu.
  Future<void> modifier({
    required String id,
    required String titre,
    String? description,
    required DateTime dateActivite,
    DateTime? dateFin,
    String? lieu,
  }) async {
    await logistique
        .from('activite')
        .update({
          'titre': titre,
          'description': description,
          'date_activite': dateActivite.toIso8601String(),
          'date_fin': dateFin?.toIso8601String(),
          'lieu': lieu,
        })
        .eq('id', int.parse(id));
    await refresh();
  }

  /// Efface l'activité ; la base emporte ses tâches (`on delete cascade`)
  /// et prévient ceux qui en avaient une encore ouverte.
  Future<void> supprimer(String id) async {
    await logistique.from('activite').delete().eq('id', int.parse(id));
    await refresh();
    await ref.read(tachesProvider.notifier).refresh();
  }
}

/// Les comptes à qui l'on peut confier une tâche. Lue par une fonction de la
/// base : l'Officier Adjoint ne lit pas toutes les fiches des comptes.
final personnesPourTachesProvider =
    FutureProvider.autoDispose<List<PersonneAssignable>>((ref) async {
      final rows = await logistique.rpc('personnes_pour_les_taches');
      return [
        for (final r in (rows as List).cast<Map<String, dynamic>>())
          PersonneAssignable(
            id: r['id'] as String,
            nom: ((r['nom'] as String?) ?? '').trim(),
            roleLogistique: r['role_logistique'] as String?,
            profilPersonnaliseId: r['profil_personnalise_id']?.toString(),
          ),
      ]..sort((a, b) => a.nom.compareTo(b.nom));
    });

final activitesProvider = NotifierProvider<ActivitesNotifier, List<Activite>>(
  ActivitesNotifier.new,
);

ActeurTache _acteurFromDb(String v) {
  switch (v) {
    case 'garage':
      return ActeurTache.garage;
    case 'armurerie':
      return ActeurTache.armurerie;
    case 'sante':
      return ActeurTache.sante;
    default:
      return ActeurTache.st;
  }
}

StatutTache _statutTacheFromDb(String v) {
  switch (v) {
    case 'terminee':
      return StatutTache.terminee;
    case 'validee':
      return StatutTache.validee;
    case 'annulee':
      return StatutTache.annulee;
    default:
      return StatutTache.aFaire;
  }
}

/// Un tableau Postgres arrive en liste d'objets : on le rend en textes.
///
/// Nul ou absent donne une liste vide — une version de la base où la
/// migration n'est pas encore passée ne doit pas faire tomber l'écran.
List<String> _listeDeTextes(Object? valeur) => valeur is List
    ? valeur.where((e) => e != null).map((e) => e.toString()).toList()
    : const <String>[];

TacheActivite _tacheFromRow(Map<String, dynamic> row) => TacheActivite(
  id: row['id'].toString(),
  activiteId: row['activite_id'].toString(),
  acteur: row['acteur'] == null ? null : _acteurFromDb(row['acteur'] as String),
  profilPersonnaliseId: row['profil_personnalise_id']?.toString(),
  profilPersonnaliseLibelle: row['_libelle_profil'] as String?,
  assignes: _listeDeTextes(row['assignes']),
  assignesNoms: _listeDeTextes(row['assignes_noms']),
  description: row['description'] as String,
  dateLimite: row['date_limite'] != null
      ? DateTime.parse(row['date_limite'] as String)
      : null,
  statut: _statutTacheFromDb(row['statut'] as String),
  termineePar: row['terminee_par'] as String?,
  termineeLe: row['terminee_le'] != null
      ? DateTime.parse(row['terminee_le'] as String)
      : null,
  valideeLe: row['validee_le'] != null
      ? DateTime.parse(row['validee_le'] as String)
      : null,
  commentaire: row['commentaire'] as String?,
);

class TachesNotifier extends Notifier<List<TacheActivite>> {
  @override
  List<TacheActivite> build() {
    Future.microtask(refresh);
    return [];
  }

  Future<void> refresh() async {
    final rows = await logistique
        .from('tache_activite')
        .select()
        .order('date_limite');
    final lignes = (rows as List).cast<Map<String, dynamic>>();

    // Le nom du service créé se lit dans `socle`, la tâche dans
    // `logistique` : deux schémas, donc deux requêtes. Les faire joindre
    // par PostgREST demanderait qu'il traverse les schémas, ce qui dépend
    // de sa configuration et casserait sans prévenir. Le catalogue tient en
    // quelques lignes ; une requête de plus ne coûte rien.
    final aResoudre = lignes
        .where((l) => l['profil_personnalise_id'] != null)
        .isNotEmpty;
    if (aResoudre) {
      final profils = await socle
          .from('profil_personnalise')
          .select('id, libelle');
      final parId = {
        for (final p in (profils as List).cast<Map<String, dynamic>>())
          p['id'].toString(): p['libelle'] as String,
      };
      for (final l in lignes) {
        final id = l['profil_personnalise_id']?.toString();
        if (id != null) l['_libelle_profil'] = parId[id];
      }
    }

    state = lignes.map(_tacheFromRow).toList();
    ref.read(chargementProvider.notifier).marquerCharge('taches');
  }

  /// Confie une tâche à un service (l'un des quatre d'origine ou un profil
  /// créé en base), à un service et une personne de ce service, ou à une
  /// personne seule. La base vérifie que la personne est bien du service.
  Future<void> assigner({
    required String activiteId,
    ActeurTache? acteur,
    String? profilPersonnaliseId,
    List<String> assignes = const [],
    required String description,
    DateTime? dateLimite,
    required String titreActivite,
  }) async {
    assert(
      !(acteur != null && profilPersonnaliseId != null) &&
          (acteur != null ||
              profilPersonnaliseId != null ||
              assignes.isNotEmpty),
      'une tâche a au plus un service, et un destinataire au moins',
    );
    await logistique.from('tache_activite').insert({
      'activite_id': int.parse(activiteId),
      'acteur': acteur?.name,
      'profil_personnalise_id': profilPersonnaliseId,
      // Le premier est recopié dans `assigne_a` par le déclencheur : on ne
      // l'envoie pas d'ici, pour n'avoir qu'une seule source.
      'assignes': assignes,
      'description': description,
      'date_limite': dateLimite?.toIso8601String(),
    });

    // Le destinataire est prévenu par le déclencheur
    // `notifier_tache_assignee`, qui écrit une notification par personne du
    // service visé.
    //
    // Il ne s'agit pas seulement d'élégance : écrite d'ici, la notification
    // était refusée par la base. `notifications_insert` n'autorise qu'à
    // s'écrire à soi-même, et l'Officier Adjoint n'est pas administrateur —
    // le chef de service ne recevait donc plus rien quand on lui confiait
    // une tâche.
    await refresh();
  }

  /// Corrige une tâche mal libellée, mal adressée ou mal datée. Réservé à
  /// l'officier adjoint, comme l'assignation : la RLS le vérifie.
  Future<void> modifier({
    required String id,
    ActeurTache? acteur,
    String? profilPersonnaliseId,
    List<String> assignes = const [],
    required String description,
    DateTime? dateLimite,
  }) async {
    assert(
      !(acteur != null && profilPersonnaliseId != null) &&
          (acteur != null ||
              profilPersonnaliseId != null ||
              assignes.isNotEmpty),
      'une tâche a au plus un service, et un destinataire au moins',
    );
    await logistique
        .from('tache_activite')
        .update({
          'acteur': acteur?.name,
          'profil_personnalise_id': profilPersonnaliseId,
          'assignes': assignes,
          'description': description,
          'date_limite': dateLimite?.toIso8601String(),
        })
        .eq('id', int.parse(id));
    await refresh();
  }

  /// Retire une tâche assignée par erreur. Une tâche déjà faite se valide,
  /// elle ne s'efface pas : c'est la trace du travail accompli.
  Future<void> supprimer(String id) async {
    await logistique.from('tache_activite').delete().eq('id', int.parse(id));
    await refresh();
  }

  /// L'Officier Adjoint est prévenu par le déclencheur
  /// `notifier_statut_tache` — nommément, et sans dépendre d'une politique
  /// d'insertion qui refusait cette écriture à qui n'est pas administrateur.
  Future<void> marquerTerminee(String id, {String? commentaire}) async {
    final user = ref.read(sessionProvider)!.user;
    await logistique
        .from('tache_activite')
        .update({
          'statut': 'terminee',
          'terminee_par': user.id,
          'terminee_le': DateTime.now().toIso8601String(),
          'commentaire': commentaire,
        })
        .eq('id', int.parse(id));
    await refresh();
  }

  /// Le service qui a fait la tâche apprend qu'elle est acceptée — par le
  /// déclencheur, une notification par personne.
  Future<void> valider(String id) async {
    await logistique
        .from('tache_activite')
        .update({
          'statut': 'validee',
          'validee_le': DateTime.now().toIso8601String(),
        })
        .eq('id', int.parse(id));
    await refresh();
  }
}

final tachesProvider = NotifierProvider<TachesNotifier, List<TacheActivite>>(
  TachesNotifier.new,
);

final tachesEnAttenteValidationProvider = Provider<List<TacheActivite>>(
  (ref) => ref
      .watch(tachesProvider)
      .where((t) => t.statut == StatutTache.terminee)
      .toList(),
);

TacheQuotidienne _quotidienneFromRow(Map<String, dynamic> row) =>
    TacheQuotidienne(
      id: row['id'].toString(),
      description: row['description'] as String,
      echeance: row['echeance'] != null
          ? DateTime.parse(row['echeance'] as String)
          : null,
      priorite: PrioriteTache.values.firstWhere(
        (p) => p.name == row['priorite'],
        orElse: () => PrioriteTache.normale,
      ),
      // `assigne_a` reste servi par la base et vaut le premier destinataire.
      // On s'en sert de repli pour qu'une base pas encore migrée — ou une
      // réponse en cache — ne rende pas une tâche sans personne.
      assignes: _texteListe(row['assignes']).isEmpty
          ? [row['assigne_a'] as String]
          : _texteListe(row['assignes']),
      assignesNoms: _texteListe(row['assignes_noms']).isEmpty
          ? [(row['assigne_nom'] as String?) ?? '']
          : _texteListe(row['assignes_noms']),
      creePar: row['cree_par'] as String?,
      creeParNom: (row['cree_par_nom'] as String?) ?? '',
      termineeLe: row['terminee_le'] != null
          ? DateTime.parse(row['terminee_le'] as String)
          : null,
      termineePar: row['terminee_par'] as String?,
      termineeParNom: (row['terminee_par_nom'] as String?) ?? '',
    );

/// Un tableau Postgres arrive en `List<dynamic>`, et rien du tout quand la
/// colonne n'existe pas encore côté base.
List<String> _texteListe(Object? brut) => brut is List
    ? [
        for (final x in brut)
          if (x != null) x.toString(),
      ]
    : const [];

/// Les tâches quotidiennes que la RLS laisse voir : les siennes, et celles
/// qu'on a imputées. Les noms, l'auteur et les notifications sont l'affaire de
/// la base.
class TachesQuotidiennesNotifier extends Notifier<List<TacheQuotidienne>> {
  @override
  List<TacheQuotidienne> build() {
    Future.microtask(refresh);
    return [];
  }

  Future<void> refresh() async {
    // Un échec ne doit pas laisser l'écran attendre indéfiniment, ni priver
    // les tâches d'activité, qui se chargent à part : il est retenu et affiché.
    try {
      final rows = await logistique.from('tache_quotidienne').select();
      state = (rows as List)
          .map((r) => _quotidienneFromRow(r as Map<String, dynamic>))
          .toList();
      ref.read(erreurTachesQuotidiennesProvider.notifier).retenir(null);
    } catch (e) {
      ref
          .read(erreurTachesQuotidiennesProvider.notifier)
          .retenir(messageErreur(e));
    }
    ref.read(chargementProvider.notifier).marquerCharge('taches_quotidiennes');
  }

  Future<void> creer({
    required String description,
    DateTime? echeance,
    required PrioriteTache priorite,
    required List<String> assignes,
  }) async {
    assert(assignes.isNotEmpty, 'une tâche a au moins un destinataire');
    await logistique.from('tache_quotidienne').insert({
      'description': description,
      'echeance': echeance?.toUtc().toIso8601String(),
      'priorite': priorite.name,
      'assignes': assignes,
      // `assigne_a` est recalculé par le déclencheur, qui n'en garde que le
      // premier : ce n'est donc pas une seconde source. On l'envoie quand
      // même parce que la colonne est `not null` — ne pas dépendre de
      // l'ordre déclencheur/contrainte pour une écriture aussi courante.
      'assigne_a': assignes.first,
    });
    await refresh();
  }

  Future<void> modifier({
    required String id,
    required String description,
    DateTime? echeance,
    required PrioriteTache priorite,
    required List<String> assignes,
  }) async {
    assert(assignes.isNotEmpty, 'une tâche a au moins un destinataire');
    await logistique
        .from('tache_quotidienne')
        .update({
          'description': description,
          'echeance': echeance?.toUtc().toIso8601String(),
          'priorite': priorite.name,
          'assignes': assignes,
          'assigne_a': assignes.first,
        })
        .eq('id', int.parse(id));
    await refresh();
  }

  Future<void> cocher(String id, {required bool faite}) async {
    await logistique
        .from('tache_quotidienne')
        .update({
          'terminee_le': faite
              ? DateTime.now().toUtc().toIso8601String()
              : null,
        })
        .eq('id', int.parse(id));
    await refresh();
  }

  Future<void> supprimer(String id) async {
    await logistique.from('tache_quotidienne').delete().eq('id', int.parse(id));
    await refresh();
  }
}

class ErreurTachesQuotidiennes extends Notifier<String?> {
  @override
  String? build() => null;

  void retenir(String? message) => state = message;
}

/// Pourquoi les tâches quotidiennes n'ont pas pu être lues, s'il y a lieu.
final erreurTachesQuotidiennesProvider =
    NotifierProvider<ErreurTachesQuotidiennes, String?>(
      ErreurTachesQuotidiennes.new,
    );

final tachesQuotidiennesProvider =
    NotifierProvider<TachesQuotidiennesNotifier, List<TacheQuotidienne>>(
      TachesQuotidiennesNotifier.new,
    );

/// Tâches assignées à l'acteur correspondant au rôle actuellement connecté —
/// null (donc liste vide) si ce rôle n'a pas d'acteur (ex. soutien pétrolier).
final mesTachesProvider = Provider<List<TacheActivite>>((ref) {
  final profil = ref.watch(profilCourantProvider).value;
  // Un profil créé reconnaît les siennes à son identifiant, non à son rôle :
  // tous les profils créés portent le même rôle.
  final monProfil = profil?.profilPersonnaliseId;
  final role = ref.watch(sessionProvider)?.user.role;
  final acteur = monProfil == null && role != null
      ? acteurPourRole(role)
      : null;
  // Sans compte lu ni service, rien ne peut lui revenir : inutile de lire
  // les tâches.
  if (profil == null && monProfil == null && acteur == null) return [];

  // Les tâches de son service, et celles où on est nommément désigné.
  return ref.watch(tachesProvider).where((t) {
    if (profil != null && t.assigneA == profil.id) return true;
    if (monProfil != null) return t.profilPersonnaliseId == monProfil;
    return acteur != null && t.acteur == acteur;
  }).toList();
});
