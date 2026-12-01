// Le point d'entrée de l'application de l'élève.
//
//     flutter build apk --release --flavor eleve -t lib/main_eleve.dart
//
// C'est un second `main()` sur le même code, et non une copie du projet : les
// modèles, le client Supabase, le thème et la gestion d'erreurs sont les
// mêmes objets que dans l'application des cadres. Un correctif les sert donc
// toutes les deux, ce qu'un second dépôt n'aurait pas permis.
//
// Ce qui rend l'application de l'élève distincte tient en une ligne : elle
// monte `routeurEleveProvider`, qui ne déclare que quatre adresses. Les
// écrans de cadre ne sont pas cachés, ils sont **absents du binaire** — rien
// n'y mène, donc le compilateur ne les embarque pas. `test/cloison_eleve_test
// .dart` mesure cette frontière et refuse de passer si elle cède.
//
// Trois différences avec `main.dart`, et chacune a sa raison :
//
//  - **Aucun enregistrement aux notifications poussées.** Ni
//    `Push.preparer()`, ni gestionnaire d'arrière-plan : l'élève n'a pas de
//    convocation à recevoir, et ce serait une permission à lui demander pour
//    rien. Le greffon Firebase reste tout de même lié au binaire, parce que
//    la déconnexion appelle `Push.oublier()` — qui ne fait rien ici, faute
//    de `preparer()`. Le retirer vraiment demanderait de toucher
//    `auth_repository.dart`, qui sert aussi aux cadres.
//  - **Portrait, et non paysage.** L'ERP a été dessiné pour des tableaux sur
//    une tablette en paysage ; un élève compose un QCM sur son téléphone,
//    tenu droit.
//  - **Pas de capture d'écran.** Ce n'est pas ici que cela se règle, mais
//    dans `build.gradle.kts` (`ecran_protege`) et `MainActivity.kt` : le
//    drapeau FLAG_SECURE est propre à la déclinaison `eleve`.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'core/routeur_eleve.dart';
import 'core/supabase_client.dart';
import 'core/theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // En parallèle plutôt qu'en séquence — réduit le délai avant le premier
  // frame Flutter.
  await Future.wait([
    SystemChrome.setPreferredOrientations([
      DeviceOrientation.portraitUp,
      DeviceOrientation.portraitDown,
    ]),
    initializeDateFormatting('fr_FR'),
    initSupabase(),
  ]);
  runApp(const ProviderScope(child: EspaceEleveApp()));
}

class EspaceEleveApp extends ConsumerWidget {
  const EspaceEleveApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return MaterialApp.router(
      title: 'Espace Élève',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      // Toujours clair, comme l'application des cadres et pour la même
      // raison : les écrans repris de la scolarité peignent leurs surfaces en
      // dur, et sous un système en mode sombre ils écriraient blanc sur blanc.
      themeMode: ThemeMode.light,
      routerConfig: ref.watch(routeurEleveProvider),
    );
  }
}
