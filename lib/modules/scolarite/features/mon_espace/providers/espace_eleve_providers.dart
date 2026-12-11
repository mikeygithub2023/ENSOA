import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/espace_eleve_repository.dart';

final espaceEleveRepositoryProvider = Provider<EspaceEleveRepository>(
  (ref) => EspaceEleveRepository(),
);

/// Ses compositions — ce qu'il a ouvert, ce qu'il a remis.
///
/// `autoDispose` : la liste se recharge en entrant dans l'espace, et une
/// remise l'invalide. Gardée pour la session, elle aurait laissé un devoir
/// paraître « à rendre » après qu'il vient de le rendre.
final mesCompositionsProvider = FutureProvider.autoDispose<List<MaComposition>>(
  (ref) => ref.watch(espaceEleveRepositoryProvider).mesCompositions(),
);

/// Son niveau par matière — fort, moyen ou faible, sans aucune note.
///
/// `autoDispose` comme les compositions : le palier change quand un
/// instructeur saisit une note, et l'élève doit le retrouver à jour en
/// rouvrant son espace plutôt qu'au prochain démarrage de l'application.
final mesNiveauxParMatiereProvider =
    FutureProvider.autoDispose<List<NiveauParMatiere>>(
      (ref) => ref.watch(espaceEleveRepositoryProvider).mesNiveauxParMatiere(),
    );
