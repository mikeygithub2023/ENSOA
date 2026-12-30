import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../models/cours.dart';
import '../data/cours_repository.dart';
import '../data/qcm_ia_repository.dart';

final coursRepositoryProvider = Provider<CoursRepository>(
  (ref) => CoursRepository(),
);

/// Les ressources d'une cible, par sa clé (`CibleRessource.cle`).
final ressourcesDeLaCibleProvider = FutureProvider.autoDispose
    .family<List<Cours>, String>((ref, cle) {
      return ref.watch(coursRepositoryProvider).fetchPourCle(cle);
    });

/// Les cours ESOA/S : ceux auxquels un exercice ou un devoir se rattache.
final coursEsoaSProvider = FutureProvider.autoDispose<List<Cours>>((ref) {
  return ref.watch(
    ressourcesDeLaCibleProvider('public:${PublicCours.esoaS.value}').future,
  );
});

/// Ce que l'élève connecté peut lire — cours, exercices, devoirs.
final mesRessourcesProvider = FutureProvider.autoDispose<List<Cours>>((ref) {
  return ref.watch(coursRepositoryProvider).fetchMesRessources();
});

final qcmQuestionsProvider = FutureProvider.autoDispose
    .family<List<QcmQuestion>, String>((ref, devoirId) {
      return ref.watch(coursRepositoryProvider).fetchQuestions(devoirId);
    });

final resultatsDevoirProvider = FutureProvider.autoDispose
    .family<List<ResultatDevoir>, String>((ref, devoirId) {
      return ref.watch(coursRepositoryProvider).fetchResultats(devoirId);
    });

final qcmIaRepositoryProvider = Provider<QcmIaRepository>(
  (ref) => QcmIaRepository(),
);
