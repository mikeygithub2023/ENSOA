// L'espace de l'élève — le cadre, et la navigation entre ses cinq rubriques.
//
// CE QUE CET ÉCRAN EST DEVENU, ET POURQUOI. Il portait trois onglets dans un
// `SegmentedButton` : « Mes cours » (qui contenait aussi les exercices),
// « Mes devoirs », « Ma situation ». L'élève arrivait sur une liste de
// leçons, et devait la lire en entier pour découvrir qu'un devoir était à
// rendre le lendemain. Rien ne lui disait ce qu'il avait à faire.
//
// Il porte maintenant cinq rubriques dans une barre basse :
//
//  1. **Accueil** — le tableau de bord : ce qu'il a à faire, où il en est.
//  2. **Cours** — les leçons de sa phase.
//  3. **Exercices** — les applications, qui étaient noyées dans les cours.
//  4. **Devoirs** — ce qu'il a à rendre, ce qu'il a remis.
//  5. **Moi** — son assiduité et sa fiche.
//
// CINQ, ET PAS SIX. Au-delà de cinq entrées, une barre basse devient trop
// étroite pour que les libellés se lisent, et les cibles tombent sous les
// 44 points qu'un pouce atteint sans viser. Une sixième rubrique devra donc
// prendre la place d'une autre, ou se ranger dans l'une d'elles.
//
// ⚠ AUCUNE NOTE NE PARAÎT ICI, NULLE PART. Ni moyenne, ni rang, ni note de
// devoir, ni détail de contrôle. C'est une décision de l'école et non une
// pièce manquante : ce que l'élève voit de lui-même, ce sont des **faits** —
// des cours disponibles, des copies remises, des absences portées à son
// compte —, pas un chiffre qui le classe. Le tableau de bord est l'endroit
// où cette règle risque le plus de céder : une « progression » devient vite
// une moyenne.
//
// CE QUE L'ÉCOLE A AJOUTÉ LE 10/12/2026, et pourquoi ce n'est pas une
// entorse. L'élève travaillait à l'aveugle : rien ne lui disait où porter
// son effort. Le tableau de bord porte désormais « Mon niveau par
// matière » — un palier par matière, **fort, moyen ou faible**, et rien de
// plus. Le chiffre reste au serveur : c'est
// `scolarite.mon_profil_matieres()` qui calcule la moyenne et n'en rend que
// le palier, de sorte qu'aucune moyenne ne peut être reconstituée depuis le
// téléphone, ni la sienne ni celle d'un camarade. Voir
// `niveaux_matieres.dart`.
//
// Ce que cela ne remplace pas : la RLS. Un élève qui atteindrait une autre
// adresse n'obtiendrait rien de plus ; les politiques le bornent à sa propre
// fiche et aux cours de sa phase.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:sig_ensoa/core/erreurs.dart';
import 'package:sig_ensoa/core/supabase_client.dart';
import 'package:sig_ensoa/core/theme.dart' hide AlertLevel, AlertLevelColor;
import 'package:sig_ensoa/modules/scolarite/compat.dart';
import '../../models/apprenant.dart';
import '../../models/cours.dart';
import '../../shared/widgets/common.dart';
import '../apprenants/providers/apprenants_providers.dart';
import 'ma_situation_vue.dart';
import 'orientations.dart';
import 'tableau_de_bord_vue.dart';
import 'vues_ressources.dart';

class MonEspaceScreen extends ConsumerStatefulWidget {
  const MonEspaceScreen({super.key});

  @override
  ConsumerState<MonEspaceScreen> createState() => _MonEspaceScreenState();
}

class _MonEspaceScreenState extends ConsumerState<MonEspaceScreen> {
  RubriqueEleve _rubrique = RubriqueEleve.accueil;

  void _aller(RubriqueEleve rubrique) {
    if (_rubrique == rubrique) return;
    setState(() => _rubrique = rubrique);
  }

  @override
  Widget build(BuildContext context) {
    final profil = ref.watch(currentProfileProvider).value;
    if (profil == null) {
      return const _Cadre(child: Center(child: CircularProgressIndicator()));
    }

    final apprenantAsync = ref.watch(monApprenantProvider(profil.id));

    return apprenantAsync.when(
      loading: () =>
          const _Cadre(child: Center(child: CircularProgressIndicator())),
      error: (e, _) => _Cadre(
        child: EmptyState(
          message: 'Espace illisible : ${messageErreur(e)}',
          icon: Icons.error_outline,
        ),
      ),
      data: (apprenant) {
        if (apprenant == null) {
          return const _Cadre(
            child: EmptyState(
              message:
                  "Aucune fiche n'est rattachée à votre compte. "
                  "Signalez-le au bureau de la scolarité.",
              icon: Icons.person_off_outlined,
            ),
          );
        }

        // Sans phase, il n'y a ni cours, ni exercice, ni devoir à lui montrer.
        // La barre basse n'aurait que des rubriques vides : on sert sa fiche
        // seule, et on dit pourquoi le reste manque.
        final classeId = apprenant.classeId;
        if (classeId == null) {
          return _Cadre(
            titre: 'Ma situation',
            nom: _nomCourt(apprenant),
            child: Column(
              children: [
                const _Avis(
                  texte:
                      "Vous n'êtes pas encore affecté à une phase : vos cours, "
                      "vos exercices et vos devoirs paraîtront ici dès que le "
                      "bureau de la scolarité l'aura fait.",
                ),
                Expanded(child: MaSituationVue(apprenant: apprenant)),
              ],
            ),
          );
        }

        return _Cadre(
          titre: _titreDe(_rubrique),
          nom: _nomCourt(apprenant),
          barre: _BarreRubriques(courante: _rubrique, onAller: _aller),
          child: switch (_rubrique) {
            RubriqueEleve.accueil => TableauDeBordVue(
              apprenant: apprenant,
              onAller: _aller,
            ),
            RubriqueEleve.cours => MesRessourcesVue(
              classeId: classeId,
              type: TypeRessource.cours,
            ),
            RubriqueEleve.exercices => MesRessourcesVue(
              classeId: classeId,
              type: TypeRessource.exercice,
            ),
            RubriqueEleve.devoirs => MesDevoirsVue(classeId: classeId),
            RubriqueEleve.situation => MaSituationVue(apprenant: apprenant),
          },
        );
      },
    );
  }
}

String _titreDe(RubriqueEleve rubrique) => switch (rubrique) {
  RubriqueEleve.accueil => 'Tableau de bord',
  RubriqueEleve.cours => 'Mes cours',
  RubriqueEleve.exercices => 'Mes exercices',
  RubriqueEleve.devoirs => 'Mes devoirs',
  RubriqueEleve.situation => 'Ma situation',
};

/// Le nom tel qu'il tient dans le bandeau : prénom et nom, sans le grade.
String _nomCourt(Apprenant apprenant) =>
    '${apprenant.prenom} ${apprenant.nom}'.trim();

// ---------------------------------------------------------------------------
// Le cadre : un bandeau, le contenu, la barre basse
// ---------------------------------------------------------------------------

/// Le cadre de l'espace élève.
///
/// Il porte son propre `Scaffold` plutôt que de compter sur celui du routeur,
/// pour une raison : l'écran sert dans **deux applications**. Dans celle de
/// l'élève, il est tout ce qu'il y a ; dans l'ERP des cadres, il est une page
/// parmi quarante, posée dans la coquille des cadres. Un cadre autonome
/// s'affiche correctement dans les deux cas, tandis qu'une barre basse
/// déclarée dans le routeur de l'élève n'aurait existé que dans la première.
class _Cadre extends StatelessWidget {
  const _Cadre({required this.child, this.titre, this.nom, this.barre});

  final Widget child;

  /// Le nom de la rubrique ouverte. Nul pendant le chargement : on n'annonce
  /// pas une rubrique avant de savoir s'il y en aura une.
  final String? titre;
  final String? nom;
  final Widget? barre;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.canvas,
      body: Column(
        children: [
          _Bandeau(titre: titre, nom: nom),
          Expanded(child: child),
        ],
      ),
      bottomNavigationBar: barre,
    );
  }
}

/// Le bandeau du haut : où je suis, qui je suis, et comment je sors.
///
/// Ce n'est pas une `AppBar` : il faut un dégradé, deux lignes de texte et
/// des coins arrondis en bas, et une `AppBar` les rend mal tous les trois. Le
/// `SafeArea` ne borne que le haut — le bas est tenu par la barre des
/// rubriques.
class _Bandeau extends StatelessWidget {
  const _Bandeau({this.titre, this.nom});

  final String? titre;
  final String? nom;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppColors.navy, AppColors.contrastCardAlt],
        ),
        borderRadius: BorderRadius.only(
          bottomLeft: Radius.circular(AppRadii.card),
          bottomRight: Radius.circular(AppRadii.card),
        ),
      ),
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 8, 12),
          child: Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.school_rounded,
                  size: 20,
                  color: Colors.white,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      titre ?? 'Espace Élève',
                      style: const TextStyle(
                        fontSize: 15,
                        // « É » porte un accent : à 1.2, il se rogne par le haut
                        // autant que les jambages par le bas.
                        height: 1.35,
                        leadingDistribution: TextLeadingDistribution.even,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                      ),
                    ),
                    if (nom != null)
                      Text(
                        nom!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11.5,
                          height: 1.3,
                          color: AppColors.blueSoft,
                        ),
                      ),
                  ],
                ),
              ),
              // 48 × 48 : la cible la plus petite de l'écran, et elle reste
              // au-dessus des 44 recommandés.
              IconButton(
                icon: const Icon(Icons.logout_rounded, color: Colors.white),
                tooltip: 'Se déconnecter',
                onPressed: () => supabase.auth.signOut(),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// La barre des cinq rubriques.
///
/// Chaque entrée porte **son libellé en toutes lettres**, et non la seule
/// icône : une icône de haltère ne dit « exercices » qu'à qui l'a déjà
/// compris, et un lecteur d'écran n'annoncerait rien d'utile.
class _BarreRubriques extends StatelessWidget {
  const _BarreRubriques({required this.courante, required this.onAller});

  final RubriqueEleve courante;
  final void Function(RubriqueEleve rubrique) onAller;

  static const _entrees = <(RubriqueEleve, IconData, IconData, String)>[
    (
      RubriqueEleve.accueil,
      Icons.dashboard_outlined,
      Icons.dashboard_rounded,
      'Accueil',
    ),
    (
      RubriqueEleve.cours,
      Icons.menu_book_outlined,
      Icons.menu_book_rounded,
      'Cours',
    ),
    (
      RubriqueEleve.exercices,
      Icons.fitness_center_outlined,
      Icons.fitness_center_rounded,
      'Exercices',
    ),
    (
      RubriqueEleve.devoirs,
      Icons.assignment_outlined,
      Icons.assignment_rounded,
      'Devoirs',
    ),
    (
      RubriqueEleve.situation,
      Icons.person_outline_rounded,
      Icons.person_rounded,
      'Moi',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final index = _entrees.indexWhere((e) => e.$1 == courante);

    return NavigationBarTheme(
      data: NavigationBarThemeData(
        backgroundColor: AppColors.cardBg,
        indicatorColor: AppColors.blueMist,
        labelTextStyle: WidgetStateProperty.resolveWith(
          (etats) => TextStyle(
            fontSize: 11,
            fontWeight: etats.contains(WidgetState.selected)
                ? FontWeight.w800
                : FontWeight.w600,
            color: etats.contains(WidgetState.selected)
                ? AppColors.blueDeep
                : AppColors.inkMuted,
          ),
        ),
        iconTheme: WidgetStateProperty.resolveWith(
          (etats) => IconThemeData(
            size: 22,
            color: etats.contains(WidgetState.selected)
                ? AppColors.blueDeep
                : AppColors.inkMuted,
          ),
        ),
      ),
      child: Container(
        decoration: const BoxDecoration(
          border: Border(top: BorderSide(color: AppColors.border)),
        ),
        child: NavigationBar(
          selectedIndex: index < 0 ? 0 : index,
          height: 66,
          labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
          onDestinationSelected: (i) => onAller(_entrees[i].$1),
          destinations: [
            for (final (_, icone, iconePleine, libelle) in _entrees)
              NavigationDestination(
                icon: Icon(icone),
                selectedIcon: Icon(iconePleine),
                label: libelle,
                tooltip: libelle,
              ),
          ],
        ),
      ),
    );
  }
}

/// Un avis au-dessus du contenu : une explication, pas une alerte.
class _Avis extends StatelessWidget {
  const _Avis({required this.texte});

  final String texte;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 16, 16, 0),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.blueMist,
        borderRadius: BorderRadius.circular(AppRadii.card),
        border: Border.all(color: AppColors.blueSoft),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.info_outline_rounded, size: 18, color: AppColors.blueDeep),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              texte,
              style: const TextStyle(
                fontSize: 12.5,
                height: 1.4,
                color: AppColors.ink,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
