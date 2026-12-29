import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:sig_ensoa/core/roles.dart';
import 'package:sig_ensoa/features/auth/providers/auth_providers.dart';
import 'package:sig_ensoa/models/profil.dart';
import 'package:sig_ensoa/shared/widgets/rubrique_a_onglets.dart';
import 'apprenants/apprenants_list_screen.dart';
import 'apprenants/bureaux.dart';
import '../models/cours.dart';
import 'cours/cours_screen.dart';
import 'matieres/matieres_screen.dart';

/// Les onglets de la rubrique, chacun derrière la permission qui ouvrait son
/// ancienne entrée de menu : le regroupement n'ouvre rien de plus.
///
/// Depuis le 29/12/2026 (demande de l'école) : « Notes » remplace « Élèves &
/// Stagiaires » — la liste nominative reste à la Scolarité —, les cours, les
/// exercices et les devoirs ont chacun leur onglet, et les promotions, les
/// phases / stages et les bulletins sont passés dans l'Administration.
List<(String, Widget Function())> ongletsInstruction(Profil profil) {
  final cours =
      profil.peut(Permission.gererCours) || profil.peut(Permission.suivreCours);
  return [
    if (profil.peut(Permission.consulterApprenants))
      (
        'Notes',
        () => const ApprenantsListScreen(
          bureau: Bureau.instruction,
          notesSeulement: true,
        ),
      ),
    if (cours) ...[
      ('Cours', () => const CoursScreen(seulement: TypeRessource.cours)),
      ('Exercices', () => const CoursScreen(seulement: TypeRessource.exercice)),
      ('Devoirs', () => const CoursScreen(seulement: TypeRessource.devoir)),
    ],
    if (profil.peut(Permission.consulterApprenants))
      (
        'Appréciations',
        () => const ApprenantsListScreen(
          bureau: Bureau.instruction,
          appreciationsSeulement: true,
        ),
      ),
    if (profil.peut(Permission.gererMatieres))
      ('Matières', () => const MatieresScreen(avecPromotionsEtPhases: false)),
  ];
}

/// Le bureau Instruction : la notation, les cours, les exercices, les devoirs
/// et les matières, sous une seule rubrique.
///
/// C'est le pendant de « Soutien technique » : réservé à qui administre la
/// plateforme (voir `nav_items.dart`), qui passe d'un onglet à l'autre sans
/// quitter l'écran. Les autres postes gardent leurs entrées de menu.
///
/// Ce qui ne relève pas de la notation — prise d'armes, consultations,
/// permissions, absences, statistiques d'effectif — se tient désormais sous
/// « Ressources humaines », et non plus ici.
class InstructionScreen extends ConsumerWidget {
  const InstructionScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profil = ref.watch(profilCourantProvider).value;
    if (profil == null) return const SizedBox.shrink();

    return RubriqueAOnglets(
      titre: 'Instruction',
      onglets: ongletsInstruction(profil),
    );
  }
}
