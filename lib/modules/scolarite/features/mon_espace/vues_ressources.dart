// Les trois rubriques de contenu : mes cours, mes exercices, mes devoirs.
//
// POURQUOI LES EXERCICES SONT UNE RUBRIQUE À PART. Ils étaient auparavant
// sous le même onglet que les cours, en seconde section. Un élève qui
// cherchait un exercice devait faire défiler toutes les leçons de sa phase
// pour le trouver, sans savoir s'il en existait. Ce sont deux gestes
// différents — on lit un cours, on s'entraîne sur un exercice —, donc deux
// entrées dans le menu.
//
// Ce que ces vues ont en commun, et pourquoi c'est dans un seul fichier : la
// carte de ressource, le repli quand la liste est vide, et la bannière de
// phase. Trois fichiers les auraient recopiées.
//
// ⚠ AUCUNE NOTE. Un devoir remis affiche « Remis » et la date, jamais le
// résultat : c'est la décision de l'école, et `qcm_mes_compositions` ne sert
// de toute façon pas la note à cette couche.

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:sig_ensoa/core/format.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import 'package:sig_ensoa/core/erreurs.dart';
import 'package:sig_ensoa/core/lecteur/lecteur_document.dart';
import 'package:sig_ensoa/core/theme.dart' hide AlertLevel, AlertLevelColor;
import '../../models/cours.dart';
import '../../shared/widgets/common.dart';
import '../cours/providers/cours_providers.dart';
import 'adresses.dart';
import 'data/espace_eleve_repository.dart';
import 'providers/espace_eleve_providers.dart';
import 'widgets_eleve.dart';

final _dateFmt = DateFormat('dd/MM/yyyy');
final _jourFmt = DateFormat('EEEE d MMMM', 'fr_FR');

// ---------------------------------------------------------------------------
// Mes cours — et mes exercices, qui n'en diffèrent que par le type
// ---------------------------------------------------------------------------

/// La liste des leçons ou des exercices de la phase.
///
/// Un seul widget pour les deux : le `type` change ce qu'on filtre, le reste
/// est identique. Deux classes jumelles auraient divergé au premier
/// correctif.
class MesRessourcesVue extends ConsumerWidget {
  const MesRessourcesVue({
    super.key,
    required this.classeId,
    required this.type,
  });

  final String classeId;

  /// `cours` ou `exercice`. Les devoirs ont leur vue : ils se composent.
  final TypeRessource type;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // La base sert ce qui est destiné à l'élève : les cours de son public
    // (ESOA/S, ou celui de son stage), les exercices de sa promotion.
    final ressources = ref.watch(mesRessourcesProvider);

    return ressources.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => EmptyState(
        message: '${type.label} illisibles : ${messageErreur(e)}',
        icon: Icons.error_outline,
      ),
      data: (toutes) {
        final liste = toutes.where((r) => r.type == type).toList();

        if (liste.isEmpty) {
          return EmptyState(
            message: switch (type) {
              TypeRessource.cours =>
                "Aucun cours ne vous est encore destiné. Ils "
                    "paraîtront ici dès que vos instructeurs les publieront.",
              TypeRessource.exercice =>
                "Aucun exercice d'application n'est encore proposé. Ils "
                    "suivent les leçons de votre promotion.",
              TypeRessource.devoir => 'Rien à afficher.',
            },
            icon: type == TypeRessource.cours
                ? Icons.menu_book_outlined
                : Icons.fitness_center_outlined,
          );
        }

        // Les plus récents d'abord : c'est ce que l'élève vient chercher. Le
        // serveur les sert dans l'ordre de sa requête, donc on tranche ici,
        // sur la date de séance quand il y en a une et sur le dépôt sinon.
        liste.sort((a, b) {
          final da = a.dateSeance ?? a.createdAt;
          final db = b.dateSeance ?? b.createdAt;
          return db.compareTo(da);
        });

        final avecDocument = liste.where((r) => r.aUnDocument).length;

        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
          children: [
            TitreSection(
              titre: switch (type) {
                TypeRessource.cours => 'Mes leçons',
                TypeRessource.exercice => "Mes exercices d'application",
                TypeRessource.devoir => '',
              },
              appoint: '$avecDocument document(s) sur ${liste.length}',
            ),
            Text(
              switch (type) {
                TypeRessource.cours =>
                  "Ouvrez le document pour le lire ici même. Il vous faut "
                      "du réseau à ce moment-là : il n'est pas conservé dans "
                      "l'appareil.",
                TypeRessource.exercice =>
                  "Les applications proposées à la suite d'un cours. Elles ne "
                      "sont pas notées.",
                TypeRessource.devoir => '',
              },
              style: TextStyle(
                fontSize: 12.5,
                height: 1.35,
                color: AppColors.inkMuted,
              ),
            ),
            const SizedBox(height: 14),
            for (final ressource in liste) ...[
              CarteRessource(
                ressource: ressource,
                parent: type == TypeRessource.exercice
                    ? toutes
                          .where((c) => c.id == ressource.coursId)
                          .map((c) => c.titre)
                          .firstOrNull
                    : null,
              ),
              const SizedBox(height: 10),
            ],
          ],
        );
      },
    );
  }
}

/// Une leçon ou un exercice, avec son document.
///
/// Le bouton de téléchargement est à droite et pleine hauteur : c'est la
/// seule action de la carte, et elle doit se presser sans viser. Une
/// ressource sans document le dit en mots plutôt que de laisser un vide —
/// l'élève croirait à un défaut d'affichage et reviendrait.
class CarteRessource extends ConsumerStatefulWidget {
  const CarteRessource({super.key, required this.ressource, this.parent});

  final Cours ressource;

  /// Le titre de la leçon que cet exercice applique, quand il y en a une.
  final String? parent;

  @override
  ConsumerState<CarteRessource> createState() => _CarteRessourceState();
}

class _CarteRessourceState extends ConsumerState<CarteRessource> {
  bool _ouverture = false;

  /// Télécharge le document, puis l'ouvre dans le lecteur de
  /// l'application.
  ///
  /// ⚠ LES OCTETS ÉTAIENT JETÉS. Cette méthode téléchargeait le document
  /// et n'en faisait rien : l'élève voyait « Téléchargement… », puis plus
  /// rien. C'est la moitié qui manquait — celle qui montre le cours.
  ///
  /// Le fichier ne touche pas le disque : il reste en mémoire, le temps de
  /// la lecture. Rien à nettoyer ensuite, et rien qui survive à la
  /// fermeture de l'application sur un téléphone qui n'est pas celui de
  /// l'élève.
  Future<void> _ouvrir() async {
    final chemin = widget.ressource.fichierPath;
    if (chemin == null || _ouverture) return;
    final messager = ScaffoldMessenger.of(context);
    final navigateur = Navigator.of(context);
    setState(() => _ouverture = true);
    try {
      final octets = await ref
          .read(coursRepositoryProvider)
          .telechargerDocument(chemin);
      if (!mounted) return;
      await navigateur.push(
        MaterialPageRoute<void>(
          builder: (context) => LecteurDocument(
            nom: widget.ressource.fichierNom ?? 'document',
            octets: octets,
            sousTitre: widget.ressource.titre,
          ),
        ),
      );
    } catch (e) {
      messager.showSnackBar(
        SnackBar(
          content: Text(messageErreur(e)),
          backgroundColor: AppColors.danger,
        ),
      );
    } finally {
      if (mounted) setState(() => _ouverture = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ressource = widget.ressource;
    final seance = ressource.dateSeance;
    final description = ressource.description?.trim();

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.cardBg,
        borderRadius: BorderRadius.circular(AppRadii.card),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: AppColors.blueMist,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  ressource.type == TypeRessource.cours
                      ? Icons.auto_stories_outlined
                      : Icons.fitness_center_outlined,
                  size: 19,
                  color: AppColors.blueDeep,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      ressource.titre,
                      style: const TextStyle(
                        fontSize: 14.5,
                        // ⚠ 1.35, ET NON 1.25. Plus Jakarta Sans occupe déjà
                        // 1,25 em de la capitale au jambage : une ligne de
                        // cette hauteur exacte rogne la queue des g et des p,
                        // et l'accent des capitales. Ne pas resserrer.
                        height: 1.35,
                        leadingDistribution: TextLeadingDistribution.even,
                        fontWeight: FontWeight.w800,
                        color: AppColors.ink,
                      ),
                    ),
                    if (widget.parent != null || seance != null) ...[
                      const SizedBox(height: 3),
                      Text(
                        [
                          if (widget.parent != null)
                            'Suite de « ${widget.parent} »',
                          if (seance != null)
                            'Séance du ${_dateFmt.format(seance)}',
                        ].join(' · '),
                        style: TextStyle(
                          fontSize: 11.5,
                          color: AppColors.inkMuted,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
          if (description != null && description.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(
              description,
              style: const TextStyle(
                fontSize: 13,
                height: 1.4,
                color: AppColors.ink,
              ),
            ),
          ],
          const SizedBox(height: 12),
          if (ressource.aUnDocument)
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: _ouverture ? null : _ouvrir,
                style: FilledButton.styleFrom(
                  // ⚠ `minimumSize`, ET JAMAIS UNE HAUTEUR FIXE. Une
                  // hauteur fixe impose au libellé une boîte trop courte :
                  // la ligne s'arrête à la base des capitales et TRANCHE ce
                  // qui descend — la jambe d'un p, une parenthèse. Vu sur
                  // le téléphone le 09/12/2026 : le libellé
                  // « ETAT DES DISTRIBUTIONS (1).pdf » était coupé net sous
                  // la ligne de base. `minimumSize` garde la cible tactile
                  // sans brider le texte.
                  minimumSize: const Size.fromHeight(48),
                ),
                icon: Icon(
                  _ouverture
                      ? Icons.hourglass_top_rounded
                      : Icons.menu_book_rounded,
                  size: 18,
                ),
                label: Text(
                  _ouverture
                      ? 'Ouverture…'
                      : (ressource.fichierNom ?? 'Ouvrir le document'),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            )
          else
            Row(
              children: [
                Icon(
                  Icons.info_outline_rounded,
                  size: 15,
                  color: AppColors.inkMuted,
                ),
                const SizedBox(width: 6),
                Text(
                  'Aucun document joint à cette séance',
                  style: TextStyle(fontSize: 12, color: AppColors.inkMuted),
                ),
              ],
            ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Mes devoirs
// ---------------------------------------------------------------------------

class MesDevoirsVue extends ConsumerWidget {
  const MesDevoirsVue({super.key, required this.classeId});

  final String classeId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ressources = ref.watch(mesRessourcesProvider);
    final compositions = ref.watch(mesCompositionsProvider);

    if (ressources.isLoading || compositions.isLoading) {
      return const Center(child: CircularProgressIndicator());
    }
    final erreur = ressources.error ?? compositions.error;
    if (erreur != null) {
      return EmptyState(
        message: 'Devoirs illisibles : ${messageErreur(erreur)}',
        icon: Icons.error_outline,
      );
    }

    final devoirs = (ressources.value ?? const <Cours>[])
        .where((r) => r.type == TypeRessource.devoir)
        .toList();
    final mesCompositions = compositions.value ?? const <MaComposition>[];
    final parDevoir = {for (final c in mesCompositions) c.devoirId: c};

    if (devoirs.isEmpty) {
      // Depuis le 30/12/2026, un devoir va à toute la promotion, quelle que
      // soit sa phase : il n'y a plus de « déposé sur une autre phase » à
      // expliquer.
      return const EmptyState(
        message:
            "Aucun devoir n'est demandé à votre promotion pour l'instant. "
            "Vous le verrez ici dès qu'un instructeur en dépose un.",
        icon: Icons.assignment_outlined,
      );
    }

    final piles = repartirDevoirs(
      devoirs,
      mesCompositions,
      identifiant: (d) => d.id,
    );
    // Ce qui a une échéance d'abord, et la plus proche en tête : c'est l'ordre
    // dans lequel il faut s'y mettre. Sans échéance, on passe en dernier.
    final aRendre = piles.aRendre
      ..sort((a, b) {
        final ea = a.dateRemise;
        final eb = b.dateRemise;
        if (ea == null && eb == null) return a.titre.compareTo(b.titre);
        if (ea == null) return 1;
        if (eb == null) return -1;
        return ea.compareTo(eb);
      });
    final remis = piles.remis
      ..sort((a, b) {
        final ra = parDevoir[a.id]?.remisLe;
        final rb = parDevoir[b.id]?.remisLe;
        if (ra == null || rb == null) return 0;
        return rb.compareTo(ra);
      });

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
      children: [
        if (aRendre.isNotEmpty) ...[
          TitreSection(
            titre: 'À rendre',
            appoint: '${aRendre.length} devoir(s)',
          ),
          for (final devoir in aRendre) ...[
            CarteDevoir(devoir: devoir, composition: parDevoir[devoir.id]),
            const SizedBox(height: 10),
          ],
          const SizedBox(height: 14),
        ],
        if (remis.isNotEmpty) ...[
          TitreSection(titre: 'Remis', appoint: '${remis.length} copie(s)'),
          Text(
            'Votre instructeur en fait la correction. Le résultat vous sera '
            'communiqué par la voie habituelle.',
            style: TextStyle(
              fontSize: 12.5,
              height: 1.35,
              color: AppColors.inkMuted,
            ),
          ),
          const SizedBox(height: 14),
          for (final devoir in remis) ...[
            CarteDevoir(devoir: devoir, composition: parDevoir[devoir.id]),
            const SizedBox(height: 10),
          ],
        ],
      ],
    );
  }
}

/// Un devoir, et le seul geste qu'il admet : composer, reprendre, ou rien.
///
/// L'échéance est écrite en clair et non en « dans 2 jours » : un élève qui
/// ouvre l'application le lendemain lirait un compte à rebours périmé si
/// l'écran ne s'est pas rafraîchi. Le degré d'urgence, lui, est recalculé à
/// chaque construction.
class CarteDevoir extends StatelessWidget {
  const CarteDevoir({
    super.key,
    required this.devoir,
    required this.composition,
  });

  final Cours devoir;
  final MaComposition? composition;

  @override
  Widget build(BuildContext context) {
    final remis = composition?.remise ?? false;
    final commence = composition != null && !remis;
    final remise = devoir.dateRemise;
    final depasse = !remis && devoir.echeanceDepassee;
    final pasEncore =
        devoir.dateSeance != null &&
        DateTime.now().isBefore(devoir.dateSeance!);
    // Règle du 30/12/2026 : pas de composition hors délai, et seulement dans
    // l'APK. Une copie commencée s'ouvre encore — pour que le serveur la
    // ferme, puisqu'elle ne se reprend pas.
    final String? raisonFermee = kIsWeb
        ? 'Les devoirs se composent dans l\'application Espace Élève.'
        : commence
        ? null
        : depasse
        ? 'Le délai est passé : ce devoir ne se compose plus.'
        : pasEncore
        ? 'Ce devoir s\'ouvre le '
              '${jourEtHeure(devoir.dateSeance!, _jourFmt.format(devoir.dateSeance!))}.'
        : null;

    final teinte = remis
        ? AppColors.success
        : commence
        ? AppColors.warning
        : depasse
        ? AppColors.danger
        : AppColors.blueDeep;

    return Container(
      decoration: BoxDecoration(
        color: AppColors.cardBg,
        borderRadius: BorderRadius.circular(AppRadii.card),
        border: Border.all(color: AppColors.border),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(AppRadii.card),
        // ⚠ `IntrinsicHeight` N'EST PAS UNE DÉCORATION. Sans lui, le
        // `stretch` ci-dessous demande au filet de couleur de s'étirer
        // sur la hauteur de la rangée — or dans une liste qui défile,
        // cette hauteur est INFINIE. En développement l'assertion le dit ;
        // dans l'application compilée, les assertions sont muettes et la
        // carte se pose avec une hauteur absurde : elle s'affiche de
        // travers, ou pas du tout. Voir `vue_document.dart`, même motif.
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(width: 4, color: teinte),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Text(
                              devoir.titre,
                              style: const TextStyle(
                                fontSize: 14.5,
                                // Même raison que pour le titre d'un cours.
                                height: 1.35,
                                leadingDistribution:
                                    TextLeadingDistribution.even,
                                fontWeight: FontWeight.w800,
                                color: AppColors.ink,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          StatusChip(
                            label: remis
                                ? 'Remis'
                                : commence
                                ? 'Interrompu'
                                : depasse
                                ? 'Délai passé'
                                : 'À rendre',
                            level: remis
                                ? AlertLevel.success
                                : commence
                                ? AlertLevel.warning
                                : depasse
                                ? AlertLevel.critical
                                : AlertLevel.info,
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      _Faits(
                        lignes: [
                          if (remise != null)
                            (
                              Icons.event_outlined,
                              'À rendre le '
                                  '${jourEtHeure(remise, _jourFmt.format(remise))}',
                            ),
                          if (devoir.dureeLabel != null)
                            (
                              Icons.timer_outlined,
                              'Temps imparti : ${devoir.dureeLabel}',
                            ),
                          if (remis && composition?.remisLe != null)
                            (
                              Icons.check_circle_outline,
                              'Remis le ${_dateFmt.format(composition!.remisLe!)}',
                            ),
                        ],
                      ),
                      if (commence) ...[
                        const SizedBox(height: 10),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.warning.withValues(alpha: 0.10),
                            borderRadius: BorderRadius.circular(
                              AppRadii.control,
                            ),
                          ),
                          child: Row(
                            children: [
                              Icon(
                                Icons.timer_outlined,
                                size: 16,
                                color: AppColors.warning,
                              ),
                              const SizedBox(width: 8),
                              const Expanded(
                                child: Text(
                                  'Copie interrompue : un devoir ne se reprend '
                                  'pas. L\'ouvrir la remet, avec les réponses '
                                  'déjà enregistrées.',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.warning,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                      if (!remis && raisonFermee != null) ...[
                        const SizedBox(height: 12),
                        Text(
                          raisonFermee,
                          style: TextStyle(
                            fontSize: 12.5,
                            height: 1.4,
                            color: AppColors.inkMuted,
                          ),
                        ),
                      ] else if (!remis) ...[
                        const SizedBox(height: 12),
                        SizedBox(
                          width: double.infinity,
                          child: FilledButton.icon(
                            style: FilledButton.styleFrom(
                              // Même raison que le bouton du document.
                              minimumSize: const Size.fromHeight(48),
                            ),
                            onPressed: () => context.push(
                              AdressesEspaceEleve.devoir,
                              extra: devoir,
                            ),
                            icon: const Icon(Icons.edit_note_rounded, size: 19),
                            label: Text(
                              commence ? 'Ouvrir ma copie' : 'Composer',
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Deux ou trois faits, chacun avec son icône. Jamais une icône seule : le
/// texte dit tout, l'icône aide seulement à retrouver la ligne.
class _Faits extends StatelessWidget {
  const _Faits({required this.lignes});

  final List<(IconData, String)> lignes;

  @override
  Widget build(BuildContext context) {
    if (lignes.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final (icone, texte) in lignes)
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Row(
              children: [
                Icon(icone, size: 14, color: AppColors.inkMuted),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    texte,
                    style: TextStyle(fontSize: 12, color: AppColors.inkMuted),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
