// La cloison entre les deux applications, mesurée.
//
// Deux applications sortent de ce dépôt : l'ERP des cadres
// (`lib/main.dart`) et l'espace de l'élève (`lib/main_eleve.dart`). Elles
// partagent les modèles, le client Supabase, le thème et la connexion — c'est
// l'intérêt d'un seul code. Ce qu'elles ne partagent pas, ce sont les écrans.
//
// **Et rien, dans le langage, ne l'empêche.** Les deux points d'entrée vivent
// dans le même paquet Dart : l'analyseur ne refusera jamais un
// `import '../features/administration/...'` dans un fichier de l'espace
// élève. Un écran de cadre entrerait alors dans l'APK des élèves sans qu'une
// seule erreur paraisse — ni à la compilation, ni à l'exécution, ni à l'œil
// d'un relecteur qui ne lirait pas la liste des imports de bout en bout.
//
// Ces épreuves sont donc le seul garde-fou. Elles refont le travail du
// compilateur : partant de `main_eleve.dart`, elles suivent chaque `import`
// et chaque `export` jusqu'au bout, et vérifient ce que la fermeture
// contient.
//
// CE QU'ELLES NE SONT PAS : une barrière de sécurité. La vraie frontière est
// la RLS, côté serveur ; un élève dont le compte serait chargé dans
// l'application des cadres n'y lirait rien de plus. Ce qui se joue ici est
// autre chose, et vaut tout de même la peine : ce qui n'est pas dans le
// binaire ne se lit pas au désassemblage, ne pèse pas au téléchargement, et
// ne s'ouvre pas par accident le jour où un drapeau est mal posé.
//
// APPROXIMATION ASSUMÉE : on lit le texte des imports, pas le graphe que le
// compilateur construit. Un `if (false)` qu'il élaguerait compte ici comme
// une dépendance. C'est volontairement pessimiste : une épreuve de cloison
// qui se trompe doit se tromper en serrant, pas en relâchant.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Suit `import` et `export` depuis `depart`, et rend la liste des fichiers
/// du paquet qu'ils atteignent — chemins en barres obliques, pour que les
/// messages d'échec se lisent pareil sous Windows et ailleurs.
Set<String> fermeture(String depart) {
  final motif = RegExp(r"""(?:import|export)\s+'([^']+)'""");
  final vus = <String>{};
  final pile = <String>[depart];

  String? resoudre(String depuis, String cible) {
    if (cible.startsWith('package:sig_ensoa/')) {
      return 'lib/${cible.substring('package:sig_ensoa/'.length)}';
    }
    if (cible.startsWith('dart:') || cible.startsWith('package:')) return null;
    // Un chemin relatif, résolu à la main : `path` n'apporterait rien ici et
    // `Uri.resolve` traîne des surprises sur les chemins Windows.
    final segments = [
      ...depuis.split('/')..removeLast(),
      ...cible.split('/'),
    ];
    final pile = <String>[];
    for (final segment in segments) {
      if (segment == '.' || segment.isEmpty) continue;
      if (segment == '..') {
        if (pile.isNotEmpty) pile.removeLast();
        continue;
      }
      pile.add(segment);
    }
    return pile.join('/');
  }

  while (pile.isNotEmpty) {
    final fichier = pile.removeLast();
    if (vus.contains(fichier)) continue;
    final sur = File(fichier);
    // Un import non résolu n'est pas une erreur ici : `flutter analyze` s'en
    // charge, et c'est lui qui doit le dire.
    if (!sur.existsSync()) continue;
    vus.add(fichier);
    for (final trouve in motif.allMatches(sur.readAsStringSync())) {
      final cible = resoudre(fichier, trouve.group(1)!);
      if (cible != null) pile.add(cible);
    }
  }
  return vus;
}

int lignes(Iterable<String> fichiers) => fichiers.fold(
  0,
  (somme, f) => somme + File(f).readAsLinesSync().length,
);

void main() {
  // Les deux points d'entrée doivent exister : sans cette garde, tout le
  // reste du fichier passerait en vert sur un fichier absent, puisqu'une
  // fermeture vide ne contient aucun écran interdit.
  test('les deux points d’entrée sont bien là', () {
    expect(File('lib/main.dart').existsSync(), isTrue);
    expect(File('lib/main_eleve.dart').existsSync(), isTrue);
  });

  group('ce que l’application de l’élève n’embarque pas', () {
    late Set<String> eleve;

    setUp(() => eleve = fermeture('lib/main_eleve.dart'));

    // La garde de la garde : une fermeture qui se serait effondrée à trois
    // fichiers passerait toutes les épreuves d'exclusion ci-dessous.
    test('la fermeture est bien calculée', () {
      expect(eleve, contains('lib/main_eleve.dart'));
      expect(eleve, contains('lib/core/routeur_eleve.dart'));
      expect(
        eleve,
        contains(
          'lib/modules/scolarite/features/mon_espace/mon_espace_screen.dart',
        ),
      );
      expect(eleve.length, greaterThan(30), reason: 'fermeture suspecte');
    });

    // Le cœur de l'affaire. Chaque motif désigne un pan de l'ERP qui n'a
    // rien à faire dans la main d'un élève.
    test('aucun écran de cadre, aucune boîte de dialogue', () {
      const interdits = {
        'features/shell/': 'le menu latéral et toute la navigation des cadres',
        'features/administration/': 'la gestion des comptes',
        'features/assistant/': "l'assistant IA, réservé aux deux administrateurs",
        'modules/logistique/': 'le soutien technique, le garage, l’armurerie',
        'core/router.dart': 'le routeur des cadres, qui mène à tout',
        'apprenant_detail_view.dart':
            'la fiche des cadres, qui importe neuf boîtes de dialogue',
        '_dialog.dart': 'une boîte de dialogue : rien ne s’écrit côté élève',
        'models/note.dart': 'le modèle des notes',
        'models/controle.dart': 'le modèle des contrôles',
        'models/appreciation.dart': 'les appréciations',
        'models/consultation_medicale.dart': 'les consultations médicales',
        'models/antecedents_medicaux.dart': 'les antécédents médicaux',
        'models/local_disciplinaire.dart': 'les locaux disciplinaires',
        'models/pension.dart': 'les dossiers de pension',
      };

      for (final entree in interdits.entries) {
        final fautifs = eleve.where((f) => f.contains(entree.key)).toList();
        expect(
          fautifs,
          isEmpty,
          reason:
              'L’application de l’élève atteint ${entree.value} '
              '(${entree.key}) par : ${fautifs.join(', ')}.\n'
              'Un import a été ajouté quelque part dans la chaîne de '
              'lib/main_eleve.dart. Retirez-le, ou déplacez ce dont vous avez '
              'besoin dans un fichier que les deux applications peuvent '
              'partager.',
        );
      }
    });

    // Un plafond, et non une égalité : le code de l'élève a le droit de
    // grandir. Ce qui doit alerter, c'est un bond — le signe qu'on a tiré
    // tout un pan de l'ERP d'un seul import.
    //
    // Repères du 09/12/2026, après le lecteur de documents — Word,
    // PowerPoint, Excel, PDF, images et texte, lus dans l'application :
    // **64 fichiers, 10 898 lignes**. Le plafond des lignes passe de
    // 12 000 à 14 000 : les sept fichiers du lecteur sont une addition
    // VOULUE, et un plafond doit laisser respirer, non talonner.
    //
    // Avant lui, au 01/12/2026, après la refonte de l'espace élève (tableau de
    // bord, statistiques, orientations, menu des cinq rubriques) :
    // **57 fichiers, 9 149 lignes** — contre 53 et 7 206 juste avant. Avant
    // que « Ma situation » cesse de réemployer la fiche des cadres, le seul
    // espace élève en entraînait déjà 95 et 17 281.
    test('la fermeture reste de l’ordre de grandeur attendu', () {
      expect(
        eleve.length,
        lessThan(90),
        reason:
            'La fermeture de l’application élève compte ${eleve.length} '
            'fichiers, contre 64 au 09/12/2026. Un import a probablement '
            'ramené tout un pan de l’ERP.',
      );
      final total = lignes(eleve);
      expect(
        total,
        lessThan(14000),
        reason:
            'La fermeture de l’application élève pèse $total lignes, contre '
            '10 898 au 09/12/2026. Si cette croissance est voulue, relevez le '
            'plafond ET ce commentaire — mais vérifiez d’abord ce qui est '
            'entré.',
      );
    });
  });

  // L'application des cadres, elle, garde tout. Si l'un de ces écrans
  // disparaissait de sa fermeture, c'est que l'on aurait coupé trop large en
  // cloisonnant l'espace élève.
  test('l’application des cadres, elle, atteint toujours tout', () {
    final cadre = fermeture('lib/main.dart');
    for (final attendu in [
      'lib/core/router.dart',
      'lib/features/shell/app_shell.dart',
      'lib/features/administration/administration_screen.dart',
      'lib/modules/scolarite/features/apprenants/apprenant_detail_view.dart',
      'lib/modules/scolarite/features/mon_espace/mon_espace_screen.dart',
    ]) {
      expect(cadre, contains(attendu));
    }
  });
}
