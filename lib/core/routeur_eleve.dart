// Le routeur de l'application de l'élève.
//
// Il existe à côté de `router.dart`, et non à la place : ce sont deux
// applications distinctes bâties sur le même code. Celui-ci ne connaît que
// quatre adresses, et c'est **la garantie centrale de la déclinaison élève**.
//
// Un écran n'entre dans un binaire Dart que si quelque chose y mène. En ne
// nommant ici ni `AppShell`, ni `elementsNav`, ni aucun écran de cadre, on ne
// les cache pas : on les laisse dehors. Le compilateur ne les embarque pas,
// et un désassemblage de l'APK élève ne les montrera pas.
//
// C'est pour cela qu'il ne faut **jamais** importer `router.dart` ici, ni
// `features/shell/`, ni un écran d'administration — un seul import suffirait
// à ramener tout l'ERP dans l'application des élèves. Le garde-fou est
// l'épreuve `test/cloison_eleve_test.dart`, qui compte ce que la fermeture
// des imports entraîne.
//
// Ce que ce routeur ne remplace pas : la RLS. Un élève dont le compte serait
// chargé dans l'application de cadre n'y verrait rien de plus, parce que les
// politiques le bornent côté serveur. La cloison d'ici est une seconde
// enceinte, pas la première.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:sig_ensoa/features/auth/changer_mot_de_passe_screen.dart';
import 'package:sig_ensoa/features/auth/connexion_screen.dart';
import 'package:sig_ensoa/features/auth/providers/auth_providers.dart';
import 'package:sig_ensoa/modules/scolarite/features/mon_espace/adresses.dart';
import 'package:sig_ensoa/modules/scolarite/features/mon_espace/composer_devoir_screen.dart';
import 'package:sig_ensoa/modules/scolarite/features/mon_espace/mon_espace_screen.dart';
import 'package:sig_ensoa/modules/scolarite/models/cours.dart';

import 'supabase_client.dart';

final routeurEleveProvider = Provider<GoRouter>((ref) {
  final rafraichisseur = _Rafraichisseur(ref);
  ref.onDispose(rafraichisseur.dispose);

  return GoRouter(
    initialLocation: AdressesEspaceEleve.espace,
    refreshListenable: rafraichisseur,
    redirect: (context, state) {
      final connecte = supabase.auth.currentSession != null;
      final surConnexion = state.matchedLocation == '/connexion';
      final surChangement = state.matchedLocation == '/changer-mot-de-passe';

      if (!connecte) return surConnexion ? null : '/connexion';

      // Le profil peut être encore en cours de chargement : on laisse passer,
      // l'écran affiche l'attente. Il n'y a rien à protéger ici que la RLS
      // ne protège déjà côté serveur.
      final profil = ref.read(profilCourantProvider).value;

      // Le compte est créé depuis le panneau d'administration avec un mot de
      // passe provisoire. L'élève doit le changer avant d'atteindre quoi que
      // ce soit — y compris un devoir dont le chronomètre courrait déjà.
      if (profil != null && profil.doitChangerMotDePasse) {
        return surChangement ? null : '/changer-mot-de-passe';
      }
      if (surConnexion || surChangement) return AdressesEspaceEleve.espace;
      return null;
    },
    routes: [
      GoRoute(
        path: '/connexion',
        builder: (context, state) => const ConnexionScreen(),
      ),
      GoRoute(
        path: '/changer-mot-de-passe',
        builder: (context, state) => const ChangerMotDePasseScreen(),
      ),
      // L'écran porte son propre cadre : bandeau, contenu, barre des cinq
      // rubriques. Il est le même objet dans les deux applications, donc le
      // routeur n'a rien à poser autour de lui — et ce qu'il poserait ici
      // manquerait à l'ERP des cadres.
      GoRoute(
        path: AdressesEspaceEleve.espace,
        builder: (context, state) => const MonEspaceScreen(),
      ),
      // La composition est hors du cadre, en plein écran et sans retour
      // apparent : une fois le chronomètre lancé, l'élève compose. Le sujet
      // arrive par `extra` plutôt que par l'adresse, pour qu'un identifiant
      // de devoir collé dans la barre d'adresse n'ouvre rien.
      GoRoute(
        path: AdressesEspaceEleve.devoir,
        builder: (context, state) =>
            ComposerDevoirScreen(devoir: state.extra as Cours),
      ),
    ],
  );
});

class _Rafraichisseur extends ChangeNotifier {
  _Rafraichisseur(Ref ref) {
    ref.listen(changementsDeSessionProvider, (_, _) => notifyListeners());
    ref.listen(profilCourantProvider, (_, _) => notifyListeners());
  }
}
