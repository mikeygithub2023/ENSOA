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
