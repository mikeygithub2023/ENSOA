import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../models/mouvement_personnel.dart';
import '../data/mouvements_repository.dart';

final mouvementsRepositoryProvider = Provider<MouvementsRepository>(
  (ref) => MouvementsRepository(),
);

final mouvementsByApprenantProvider = FutureProvider.autoDispose
    .family<List<MouvementPersonnel>, String>((ref, apprenantId) {
      return ref
          .watch(mouvementsRepositoryProvider)
          .fetchByApprenant(apprenantId);
    });

/// Les mouvements d'arrivée et de départ, tous militaires confondus — de
/// quoi dater chaque nom de la sous-rubrique « Arrivées et départs » sans
/// interroger la base une fois par fiche.
final mouvementsArriveesEtDepartsProvider =
    FutureProvider.autoDispose<List<MouvementPersonnel>>((ref) {
      return ref.watch(mouvementsRepositoryProvider).fetchParNatures(const [
        NatureMouvement.affectation,
        NatureMouvement.reversement,
      ]);
    });
