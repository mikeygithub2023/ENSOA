import 'package:intl/intl.dart';

import 'package:sig_ensoa/core/supabase_client.dart';
import '../../../models/appreciation.dart';

/// Ce qu'un cadre saisit en portant une appréciation.
///
/// Ni l'auteur ni la date de saisie n'y figurent : la base les constate
/// elle-même. On ne signe pas à la place d'un autre, et le client ne peut
/// pas prétendre le contraire.
class AppreciationDraft {
  const AppreciationDraft({
    required this.apprenantId,
    required this.semaine,
    required this.etoiles,
    this.observation,
  });

  final String apprenantId;
  final DateTime semaine;
  final String? observation;

  /// Les rubriques notées, par identifiant. Une rubrique absente reste
  /// « non évalué » — ce n'est pas la même chose qu'une étoile.
  final Map<String, int> etoiles;

  Map<String, dynamic> toJson() => {
    'apprenant_id': apprenantId,
    'semaine': DateFormat('yyyy-MM-dd').format(lundiDe(semaine)),
    'observation': (observation ?? '').trim().isEmpty
        ? null
        : observation!.trim(),
  };
}

class AppreciationsRepository {
  static const _rubriques = 'rubriques_appreciation';
  static const _appreciations = 'appreciations';
  static const _etoiles = 'appreciation_etoiles';
  static const _moyenneEleve = 'appreciation_moyenne_eleve';
  static const _moyenneSection = 'appreciation_moyenne_section';
  static const _moyennePromotion = 'appreciation_moyenne_promotion';

  /// Les étoiles voyagent avec leur appréciation : une seule requête, et
  /// jamais une appréciation sans ses notes.
  static const _avecEtoiles = '*, appreciation_etoiles(rubrique_id, etoiles)';

  // --- Le catalogue ---------------------------------------------------------

  /// Les rubriques, dans l'ordre voulu par l'école.
  ///
  /// [toutes] rend aussi les rubriques désactivées — l'écran de gestion en
  /// a besoin, la saisie non.
  Future<List<RubriqueAppreciation>> fetchRubriques({
    bool toutes = false,
  }) async {
    var requete = scolarite.from(_rubriques).select();
    if (!toutes) requete = requete.eq('active', true);
    final rows = await requete
        .order('ordre', ascending: true)
        .order('libelle', ascending: true);
    return rows.map(RubriqueAppreciation.fromJson).toList();
  }

  Future<void> creerRubrique({
    required String libelle,
    required int ordre,
  }) async {
    await scolarite.from(_rubriques).insert({
      'libelle': libelle,
      'ordre': ordre,
    });
  }

  Future<void> modifierRubrique(
    String id, {
    required String libelle,
    required int ordre,
    required bool active,
  }) async {
    await scolarite
        .from(_rubriques)
        .update({'libelle': libelle, 'ordre': ordre, 'active': active})
        .eq('id', id);
  }

  /// La base s'y oppose dès qu'une appréciation la cite : l'écran propose
  /// alors de la désactiver.
  Future<void> supprimerRubrique(String id) async {
    await scolarite.from(_rubriques).delete().eq('id', id);
  }

  // --- Les appréciations ----------------------------------------------------

  /// Toutes celles portées sur un élève, la plus récente d'abord.
  Future<List<Appreciation>> fetchParApprenant(String apprenantId) async {
    final rows = await scolarite
        .from(_appreciations)
        .select(_avecEtoiles)
        .eq('apprenant_id', apprenantId)
        .order('semaine', ascending: false)
        .order('auteur_nom', ascending: true);
    return rows.map(Appreciation.fromJson).toList();
  }

  /// Celles d'une semaine, tous élèves visibles confondus — la RLS borne le
  /// résultat. C'est ce que lit l'écran de la promotion.
  Future<List<Appreciation>> fetchParSemaine(DateTime semaine) async {
    final rows = await scolarite
        .from(_appreciations)
        .select(_avecEtoiles)
        .eq('semaine', DateFormat('yyyy-MM-dd').format(lundiDe(semaine)))
        .order('auteur_nom', ascending: true);
    return rows.map(Appreciation.fromJson).toList();
  }

  /// Toutes celles d'une division, toutes semaines confondues — la vue de
  /// l'administrateur (Administration › Appréciations).
  Future<List<Appreciation>> fetchParDivision(String divisionId) async {
    final rows = await scolarite
        .from(_appreciations)
        .select('$_avecEtoiles, apprenants!inner(division_id)')
        .eq('apprenants.division_id', divisionId)
        .order('semaine', ascending: false)
        .order('auteur_nom', ascending: true);
    return rows.map(Appreciation.fromJson).toList();
  }

  /// Demande au serveur une synthèse des observations portées sur un élève.
  /// La fonction relit elle-même les appréciations ; elle est réservée à
  /// l'administrateur.
  Future<SyntheseAppreciations> synthetiser(String apprenantId) async {
    final reponse = await supabase.functions.invoke(
      'synthese-appreciations',
      body: {'apprenant_id': apprenantId},
    );
    final data = reponse.data;
    if (data is Map && data['error'] != null) {
      throw Exception(data['error'].toString());
    }
    if (data is! Map) {
      throw Exception("Le serveur n'a rien renvoyé d'exploitable.");
    }
    List<String> liste(Object? v) => [
      for (final e in (v as List<dynamic>? ?? const [])) e.toString(),
    ];
    return SyntheseAppreciations(
      synthese: data['synthese']?.toString() ?? '',
      pointsForts: liste(data['points_forts']),
      pointsATravailler: liste(data['points_a_travailler']),
      evolution: data['evolution']?.toString() ?? '',
    );
  }

  /// Crée l'appréciation puis ses étoiles, et rend son identifiant.
  Future<String> creer(AppreciationDraft draft) async {
    final ligne = await scolarite
        .from(_appreciations)
        .insert(draft.toJson())
        .select('id')
        .single();
    final id = ligne['id'] as String;
    await _remplacerEtoiles(id, draft.etoiles);
    return id;
  }

  /// Corrige une appréciation existante. L'auteur, l'élève et la semaine ne
  /// bougent pas : la base refuse de les déplacer.
  Future<void> modifier(String id, AppreciationDraft draft) async {
    await scolarite
        .from(_appreciations)
        .update({'observation': draft.toJson()['observation']})
        .eq('id', id);
    await _remplacerEtoiles(id, draft.etoiles);
  }

  Future<void> supprimer(String id) async {
    await scolarite.from(_appreciations).delete().eq('id', id);
  }

  /// Les étoiles se réécrivent en bloc : effacer puis poser est le seul
  /// moyen qu'une rubrique **retirée** de l'appréciation redevienne « non
  /// évalué » au lieu de garder son ancienne note.
  Future<void> _remplacerEtoiles(
    String appreciationId,
    Map<String, int> etoiles,
  ) async {
    await scolarite
        .from(_etoiles)
        .delete()
        .eq('appreciation_id', appreciationId);
    if (etoiles.isEmpty) return;
    await scolarite.from(_etoiles).insert([
      for (final e in etoiles.entries)
        {
          'appreciation_id': appreciationId,
          'rubrique_id': e.key,
          'etoiles': e.value,
        },
    ]);
  }

  // --- Les moyennes ---------------------------------------------------------

  Future<List<MoyenneAppreciation>> fetchMoyennesEleve(
    String apprenantId,
  ) async {
    final rows = await scolarite
        .from(_moyenneEleve)
        .select()
        .eq('apprenant_id', apprenantId)
        .order('semaine', ascending: false);
    return rows
        .map(
          (r) => MoyenneAppreciation.fromJson(
            r,
            colonneCle: 'apprenant_id',
            colonneSujets: 'auteurs',
          ),
        )
        .toList();
  }

  Future<List<MoyenneAppreciation>> fetchMoyennesSection(
    String sectionId,
  ) async {
    final rows = await scolarite
        .from(_moyenneSection)
        .select()
        .eq('section_id', sectionId)
        .order('semaine', ascending: false);
    return rows
        .map(
          (r) => MoyenneAppreciation.fromJson(
            r,
            colonneCle: 'section_id',
            colonneSujets: 'eleves',
          ),
        )
        .toList();
  }

  Future<List<MoyenneAppreciation>> fetchMoyennesPromotion(
    String promotionId,
  ) async {
    final rows = await scolarite
        .from(_moyennePromotion)
        .select()
        .eq('promotion_id', promotionId)
        .order('semaine', ascending: false);
    return rows
        .map(
          (r) => MoyenneAppreciation.fromJson(
            r,
            colonneCle: 'promotion_id',
            colonneSujets: 'eleves',
          ),
        )
        .toList();
  }
}

/// Ce que l'IA rend d'un dossier d'appréciations. Rien n'est enregistré :
/// c'est une lecture, à refaire quand de nouvelles observations arrivent.
class SyntheseAppreciations {
  const SyntheseAppreciations({
    required this.synthese,
    required this.pointsForts,
    required this.pointsATravailler,
    required this.evolution,
  });

  final String synthese;
  final List<String> pointsForts;
  final List<String> pointsATravailler;
  final String evolution;
}
