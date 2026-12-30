import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../models/classe.dart';
import '../../../models/matiere.dart';
import '../../../models/promotion.dart';
import '../../../models/section.dart';
import '../data/classes_repository.dart';
import '../data/matieres_repository.dart';
import '../data/promotions_repository.dart';
import '../data/sections_repository.dart';

final matieresRepositoryProvider = Provider<MatieresRepository>(
  (ref) => MatieresRepository(),
);

final matieresCatalogueProvider = FutureProvider.autoDispose<List<Matiere>>((
  ref,
) {
  return ref.watch(matieresRepositoryProvider).fetchCatalogue();
});

/// Les matières des contrôles continus et des examens, avec leur
/// coefficient dans chacun.
final controleMatieresProvider =
    FutureProvider.autoDispose<List<ControleMatiere>>((ref) {
      return ref.watch(matieresRepositoryProvider).fetchControleMatieres();
    });

/// Les items d'une famille du catalogue, par ordre alphabétique.
final catalogueParCategorieProvider = Provider.autoDispose
    .family<AsyncValue<List<Matiere>>, CategorieMatiere>((ref, categorie) {
      return ref
          .watch(matieresCatalogueProvider)
          .whenData(
            (matieres) =>
                matieres.where((m) => m.categorie == categorie).toList(),
          );
    });

final classesRepositoryProvider = Provider<ClassesRepository>(
  (ref) => ClassesRepository(),
);

final classesListProvider = FutureProvider.autoDispose<List<Classe>>((ref) {
  return ref.watch(classesRepositoryProvider).fetchAll();
});

final promotionsRepositoryProvider = Provider<PromotionsRepository>(
  (ref) => PromotionsRepository(),
);

final promotionsListProvider = FutureProvider.autoDispose<List<Promotion>>((
  ref,
) {
  return ref.watch(promotionsRepositoryProvider).fetchAll();
});

/// Les promotions d'une division, dans l'ordre où elles se lisent.
final promotionsParDivisionProvider = Provider.autoDispose
    .family<List<Promotion>, String>((ref, divisionId) {
      final promotions = ref.watch(promotionsListProvider).value ?? const [];
      return promotions.where((p) => p.divisionId == divisionId).toList();
    });

final sectionsRepositoryProvider = Provider<SectionsRepository>(
  (ref) => SectionsRepository(),
);

final sectionsListProvider = FutureProvider.autoDispose<List<Section>>((ref) {
  return ref.watch(sectionsRepositoryProvider).fetchAll();
});

/// Les sections d'une promotion, dans l'ordre où elles défilent.
final sectionsParPromotionProvider = Provider.autoDispose
    .family<List<Section>, String>((ref, promotionId) {
      final sections = ref.watch(sectionsListProvider).value ?? const [];
      return sections.where((s) => s.promotionId == promotionId).toList();
    });
