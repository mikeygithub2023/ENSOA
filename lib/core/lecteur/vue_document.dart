import 'package:flutter/material.dart';

import '../theme.dart';
import 'blocs.dart';

/// Affiche un document lu — Word, PowerPoint ou Excel, indifféremment.
///
/// Les trois lecteurs rendent la même suite de blocs ; il n'y a donc qu'un
/// affichage à écrire, à régler et à corriger. Un format de plus n'ajoutera
/// pas un écran de plus.
///
/// Le texte se replie à la largeur de l'appareil au lieu de reproduire une
/// page A4 : c'est le seul moyen de lire un cours sur un téléphone sans
/// balayer de gauche à droite à chaque ligne.
class VueDocument extends StatelessWidget {
  const VueDocument({
    super.key,
    required this.document,
    this.padding = const EdgeInsets.fromLTRB(18, 8, 18, 32),
  });

  final Document document;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    if (document.estVide) {
      return const _Vide();
    }

    return ListView.builder(
      padding: padding,
      // Un avertissement en tête, quand le lecteur a laissé quelque chose.
      itemCount: document.blocs.length + (document.avertissements.isEmpty
          ? 0
          : 1),
      itemBuilder: (context, index) {
        if (document.avertissements.isNotEmpty) {
          if (index == 0) {
            return _Avertissements(document.avertissements);
          }
          return _BlocVue(document.blocs[index - 1]);
        }
        return _BlocVue(document.blocs[index]);
      },
    );
  }
}

class _BlocVue extends StatelessWidget {
  const _BlocVue(this.bloc);

  final Bloc bloc;

  @override
  Widget build(BuildContext context) {
    return switch (bloc) {
      Titre t => _TitreVue(t),
      Paragraphe p => _ParagrapheVue(p),
      ImageIncluse i => _ImageVue(i),
      TableauBloc t => _TableauVue(t),
      Separateur s => _SeparateurVue(s),
    };
  }
}

class _TitreVue extends StatelessWidget {
  const _TitreVue(this.titre);

  final Titre titre;

  @override
  Widget build(BuildContext context) {
    final (taille, poids, haut) = switch (titre.niveau) {
      1 => (20.0, FontWeight.w800, 22.0),
      2 => (16.5, FontWeight.w800, 18.0),
      _ => (14.5, FontWeight.w700, 14.0),
    };

    return Padding(
      padding: EdgeInsets.only(top: haut, bottom: 6),
      child: Text(
        titre.texte,
        style: TextStyle(
          fontSize: taille,
          fontWeight: poids,
          // ⚠ 1.35, ET NON 1.25. Plus Jakarta Sans occupe déjà 1,25 em
          // du haut d'une capitale au bas d'un jambage : à cette hauteur
          // exacte, la ligne fait pile la taille des lettres et rogne la
          // queue des g et des p, ainsi que l'accent des capitales. Un
          // titre de cours est ÉCRIT EN MAJUSCULES neuf fois sur dix :
          // c'est là que ça se voit le plus. Ne pas resserrer.
          height: 1.35,
          leadingDistribution: TextLeadingDistribution.even,
          color: AppColors.ink,
        ),
      ),
    );
  }
}

class _ParagrapheVue extends StatelessWidget {
  const _ParagrapheVue(this.paragraphe);

  final Paragraphe paragraphe;

  @override
  Widget build(BuildContext context) {
    if (paragraphe.estVide) return const SizedBox.shrink();

    final texte = Text.rich(
      TextSpan(
        children: [
          for (final f in paragraphe.fragments)
            TextSpan(
              text: f.texte,
              style: TextStyle(
                fontWeight: f.gras ? FontWeight.w700 : FontWeight.w400,
                fontStyle: f.italique ? FontStyle.italic : FontStyle.normal,
                decoration: f.souligne ? TextDecoration.underline : null,
              ),
            ),
        ],
      ),
      style: const TextStyle(fontSize: 14.5, height: 1.55, color: AppColors.ink),
    );

    if (!paragraphe.puce) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: texte,
      );
    }

    return Padding(
      padding: EdgeInsets.only(left: 6 + paragraphe.retrait * 18.0, bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // La puce est posée sur la première ligne, à la hauteur de l'œil
          // de la lettre plutôt qu'au sommet du cadre.
          const Padding(
            padding: EdgeInsets.only(top: 8, right: 10),
            child: SizedBox(
              width: 5,
              height: 5,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: AppColors.blueDeep,
                  shape: BoxShape.circle,
                ),
              ),
            ),
          ),
          Expanded(child: texte),
        ],
      ),
    );
  }
}

class _ImageVue extends StatelessWidget {
  const _ImageVue(this.image);

  final ImageIncluse image;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(AppRadii.card),
        child: Image.memory(
          image.octets,
          fit: BoxFit.contain,
          // Une image dont les octets sont là mais que le décodeur refuse —
          // un PNG corrompu — ne doit pas faire tomber tout le cours.
          errorBuilder: (context, _, _) => Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppColors.blueMist,
              borderRadius: BorderRadius.circular(AppRadii.card),
            ),
            child: const Text(
              'Une image de ce document n\'a pas pu être affichée.',
              style: TextStyle(fontSize: 12.5, color: AppColors.inkMuted),
            ),
          ),
        ),
      ),
    );
  }
}

class _TableauVue extends StatelessWidget {
  const _TableauVue(this.tableau);

  final TableauBloc tableau;

  @override
  Widget build(BuildContext context) {
    // Un tableau large ne se replie pas : on le fait glisser latéralement
    // plutôt que d'écraser ses colonnes à trois caractères.
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 260),
          child: DecoratedBox(
            decoration: BoxDecoration(
              border: Border.all(color: AppColors.border),
              borderRadius: BorderRadius.circular(AppRadii.card),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (var l = 0; l < tableau.lignes.length; l++)
                  _Ligne(
                    cellules: tableau.lignes[l],
                    entete: l == 0 && tableau.premiereLigneEnTete,
                    derniere: l == tableau.lignes.length - 1,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Ligne extends StatelessWidget {
  const _Ligne({
    required this.cellules,
    required this.entete,
    required this.derniere,
  });

  final List<String> cellules;
  final bool entete;
  final bool derniere;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: entete ? AppColors.blueMist : null,
        border: derniere
            ? null
            : const Border(bottom: BorderSide(color: AppColors.border)),
      ),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var c = 0; c < cellules.length; c++)
              Container(
                width: 150,
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 9,
                ),
                decoration: c == cellules.length - 1
                    ? null
                    : const BoxDecoration(
                        border: Border(
                          right: BorderSide(color: AppColors.border),
                        ),
                      ),
                child: Text(
                  cellules[c],
                  style: TextStyle(
                    fontSize: 13,
                    height: 1.35,
                    fontWeight: entete ? FontWeight.w700 : FontWeight.w400,
                    color: AppColors.ink,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _SeparateurVue extends StatelessWidget {
  const _SeparateurVue(this.separateur);

  final Separateur separateur;

  @override
  Widget build(BuildContext context) {
    final rang = separateur.rang;
    return Padding(
      padding: const EdgeInsets.only(top: 26, bottom: 10),
      child: Row(
        children: [
          if (rang != null)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
              decoration: BoxDecoration(
                color: AppColors.navy,
                borderRadius: BorderRadius.circular(999),
              ),
              child: Text(
                '$rang',
                style: const TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w800,
                  color: Colors.white,
                ),
              ),
            ),
          if (rang != null) const SizedBox(width: 10),
          Expanded(
            child: Text(
              separateur.titre,
              style: const TextStyle(
                fontSize: 15.5,
                fontWeight: FontWeight.w800,
                color: AppColors.blueDeep,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Avertissements extends StatelessWidget {
  const _Avertissements(this.phrases);

  final List<String> phrases;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.warning.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(AppRadii.card),
        border: Border.all(color: AppColors.warning.withValues(alpha: 0.35)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(
            Icons.info_outline_rounded,
            size: 17,
            color: AppColors.warning,
          ),
          const SizedBox(width: 9),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final phrase in phrases)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 2),
                    child: Text(
                      phrase,
                      style: const TextStyle(
                        fontSize: 12.5,
                        height: 1.4,
                        color: AppColors.ink,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Vide extends StatelessWidget {
  const _Vide();

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: Padding(
        padding: EdgeInsets.all(28),
        child: Text(
          'Ce document ne contient aucun texte lisible. Il est peut-être fait '
          'd\'images seules — demandez-en une version écrite à votre '
          'instructeur.',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 13.5, height: 1.5, color: AppColors.inkMuted),
        ),
      ),
    );
  }
}
