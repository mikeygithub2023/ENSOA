// L'assistant, à sa propre adresse.
//
// Il vivait en quatrième onglet de l'« Administration », derrière les comptes,
// les services et les espaces élèves. Personne n'y allait : on ouvre
// l'administration pour ouvrir un compte, pas pour demander où en est le parc
// automobile. Il a maintenant son entrée dans le menu.
//
// **Rien n'a changé de ce qui l'ouvre.** L'entrée de menu porte les deux mêmes
// permissions que l'onglet, et surtout ce n'est pas le menu qui borne : la
// fonction serveur `assistant-ia` relit le rôle de l'appelant et ne rassemble
// que ce qu'il commande — la scolarité pour l'administrateur de l'école, le
// soutien technique pour son chef. Un compte qui atteindrait l'adresse sans
// droits obtiendrait un refus du serveur, pas des données.
//
// L'écran ne reprend pas `ScreenScaffold` : celui-ci fait défiler toute sa
// hauteur, alors qu'ici la conversation défile et la zone de saisie reste au
// bas. On écrit donc le titre de la même main, et l'assistant prend le reste.

import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../../modules/logistique/features/admin/assistant_ia.dart';

class AssistantIaScreen extends StatelessWidget {
  const AssistantIaScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Padding(
          padding: EdgeInsets.only(left: 4),
          child: Text(
            'Assistant IA',
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w800,
              color: AppColors.ink,
            ),
          ),
        ),
        const SizedBox(height: 6),
        Padding(
          padding: const EdgeInsets.only(left: 4, right: 4),
          child: Text(
            "Posez une question en français sur l'état de l'école. "
            "L'assistant ne lit que ce que votre poste commande, et il ne "
            "modifie rien : il répond.",
            style: TextStyle(fontSize: 13, color: AppColors.inkMuted),
          ),
        ),
        const SizedBox(height: 16),
        const Expanded(child: AssistantIa()),
      ],
    );
  }
}
