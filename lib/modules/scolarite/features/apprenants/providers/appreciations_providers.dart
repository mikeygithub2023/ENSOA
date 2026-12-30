import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../models/appreciation.dart';
import '../data/appreciations_repository.dart';

final appreciationsRepositoryProvider = Provider<AppreciationsRepository>(
  (ref) => AppreciationsRepository(),
);

/// Les rubriques en service — celles que la saisie propose.
final rubriquesAppreciationProvider =
    FutureProvider.autoDispose<List<RubriqueAppreciation>>((ref) {
      return ref.watch(appreciationsRepositoryProvider).fetchRubriques();
    });

/// Le catalogue entier, rubriques désactivées comprises.
final toutesLesRubriquesAppreciationProvider =
    FutureProvider.autoDispose<List<RubriqueAppreciation>>((ref) {
      return ref
          .watch(appreciationsRepositoryProvider)
          .fetchRubriques(toutes: true);
    });

/// Toutes les appréciations portées sur un élève, la plus récente d'abord.
final appreciationsApprenantProvider = FutureProvider.autoDispose
    .family<List<Appreciation>, String>((ref, apprenantId) {
      return ref
          .watch(appreciationsRepositoryProvider)
          .fetchParApprenant(apprenantId);
    });

/// Celles d'une semaine, tous élèves visibles confondus.
///
/// La clé est le lundi de la semaine : deux jours de la même semaine ne
/// doivent pas ouvrir deux caches différents.
final appreciationsSemaineProvider = FutureProvider.autoDispose
    .family<List<Appreciation>, DateTime>((ref, semaine) {
      return ref
          .watch(appreciationsRepositoryProvider)
          .fetchParSemaine(lundiDe(semaine));
    });

/// La suite des moyennes hebdomadaires d'un élève — c'est elle qui montre
/// l'évolution.
final moyennesEleveProvider = FutureProvider.autoDispose
    .family<List<MoyenneAppreciation>, String>((ref, apprenantId) {
      return ref
          .watch(appreciationsRepositoryProvider)
          .fetchMoyennesEleve(apprenantId);
    });

final moyennesSectionProvider = FutureProvider.autoDispose
    .family<List<MoyenneAppreciation>, String>((ref, sectionId) {
      return ref
          .watch(appreciationsRepositoryProvider)
          .fetchMoyennesSection(sectionId);
    });

final moyennesPromotionProvider = FutureProvider.autoDispose
    .family<List<MoyenneAppreciation>, String>((ref, promotionId) {
      return ref
          .watch(appreciationsRepositoryProvider)
          .fetchMoyennesPromotion(promotionId);
    });

/// Toutes les appréciations d'une division — la vue de l'administrateur.
final appreciationsDivisionProvider = FutureProvider.autoDispose
    .family<List<Appreciation>, String>((ref, divisionId) {
      return ref
          .watch(appreciationsRepositoryProvider)
          .fetchParDivision(divisionId);
    });
