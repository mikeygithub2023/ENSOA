// Les pièces visuelles de l'espace élève, et elles seules.
//
// POURQUOI ELLES NE SONT PAS DANS `shared/widgets/common.dart`. Ce fichier-là
// est partagé avec l'ERP des cadres : tout ce qu'on y ajoute entre dans les
// deux binaires, et un widget dessiné pour un téléphone tenu droit n'a rien à
// faire dans un tableau de bord de division affiché sur une tablette en
// paysage. Ici, on peut supposer : une seule colonne, un pouce, et un écran
// de 5 à 6 pouces.
//
// Les règles tenues dans ce fichier, et pourquoi chacune :
//
//  - **Rien n'est cliquable en dessous de 44 × 44.** Un élève pressé, debout,
//    rate une cible plus petite — et dans l'espace élève, rater une cible
//    veut parfois dire ouvrir un devoir chronométré par accident.
//  - **Aucune couleur ne porte seule une information.** Chaque état écrit
//    aussi son libellé. Un daltonien lit « non justifiée », il ne devine pas
//    l'orange ; et un écran de téléphone au soleil ne rend plus les teintes.
//  - **Aucun émoji en guise d'icône.** Ils changent de dessin d'un téléphone
//    à l'autre et s'annoncent n'importe comment aux lecteurs d'écran.
//  - **Aucune note, aucun chiffre tiré d'une note.** C'est la décision de
//    l'école, et ces widgets ne doivent pas offrir de quoi la contourner :
//    `CarteStat` affiche un dénombrement, `BarreProgression` une part de
//    choses faites — jamais une moyenne.

import 'package:flutter/material.dart';

import 'package:sig_ensoa/core/theme.dart' hide AlertLevel, AlertLevelColor;
import 'orientations.dart';

/// Un chiffre qui compte, sur fond clair : un libellé, une valeur, une icône.
///
/// La valeur est un **dénombrement**, pas une mesure : « 12 cours », pas
/// « 12,5 de moyenne ». Elle s'écrit en grand parce que c'est ce que l'élève
/// vient chercher ; le libellé en dessous, parce qu'un chiffre nu ne dit rien.
class CarteStat extends StatelessWidget {
  const CarteStat({
    super.key,
    required this.libelle,
    required this.valeur,
    required this.icone,
    this.teinte = AppColors.blueDeep,
    this.appoint,
  });

  final String libelle;
  final int valeur;
  final IconData icone;
  final Color teinte;

  /// Une précision sous le libellé — « dont 2 non justifiées ». Omise quand
  /// il n'y a rien à préciser : une ligne vide déséquilibre la rangée.
  final String? appoint;

  @override
  Widget build(BuildContext context) {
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
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: teinte.withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(11),
            ),
            child: Icon(icone, size: 19, color: teinte),
          ),
          const SizedBox(height: 12),
          Text(
            '$valeur',
            style: TextStyle(
              fontSize: 26,
              height: 1.1,
              fontWeight: FontWeight.w800,
              color: teinte,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            libelle,
            style: const TextStyle(
              fontSize: 12,
              // Voir `vues_ressources.dart` : 1.25 rogne les jambages.
              height: 1.35,
              leadingDistribution: TextLeadingDistribution.even,
              fontWeight: FontWeight.w600,
              color: AppColors.ink,
            ),
          ),
          if (appoint != null) ...[
            const SizedBox(height: 2),
            Text(
              appoint!,
              style: const TextStyle(fontSize: 11, color: AppColors.inkMuted),
            ),
          ],
        ],
      ),
    );
  }
}

/// Une part de choses faites sur un total, écrite **et** dessinée.
///
/// Le nombre est à droite du libellé et non dans la barre : lu à côté, il
/// reste lisible quand la barre est presque vide. La barre seule serait une
/// information portée par la longueur d'un trait — invisible à 2 %.
class BarreProgression extends StatelessWidget {
  const BarreProgression({
    super.key,
    required this.libelle,
    required this.fait,
    required this.total,
    this.teinte = AppColors.blue,
  });

  final String libelle;
  final int fait;
  final int total;
  final Color teinte;

  @override
  Widget build(BuildContext context) {
    final part = total == 0 ? 0.0 : (fait / total).clamp(0.0, 1.0);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                libelle,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: AppColors.ink,
                ),
              ),
            ),
            Text(
              total == 0 ? '—' : '$fait / $total',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w800,
                color: teinte,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        ClipRRect(
          borderRadius: BorderRadius.circular(AppRadii.pill),
          child: LinearProgressIndicator(
            value: part,
            minHeight: 9,
            backgroundColor: AppColors.blueMist,
            valueColor: AlwaysStoppedAnimation<Color>(teinte),
          ),
        ),
      ],
    );
  }
}

/// La répartition des devoirs en une seule bande, avec sa légende écrite.
///
/// Une bande empilée à 100 % plutôt qu'un camembert : on compare trois parts
/// d'un même tout, sur une largeur de téléphone, et la bande se lit d'un
/// coup d'œil sans étiquette penchée. La légende porte le libellé **et** le
/// nombre, pour que la couleur ne soit jamais le seul porteur.
class BandeRepartition extends StatelessWidget {
  const BandeRepartition({super.key, required this.parts});

  /// Les parts, dans l'ordre d'affichage. Une part nulle est ignorée.
  final List<PartRepartition> parts;

  @override
  Widget build(BuildContext context) {
    final retenues = parts.where((p) => p.valeur > 0).toList();
    final total = retenues.fold<int>(0, (s, p) => s + p.valeur);

    if (total == 0) {
      return Text(
        'Aucun devoir n’est encore demandé à votre phase.',
        style: TextStyle(fontSize: 13, color: AppColors.inkMuted),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(AppRadii.pill),
          child: SizedBox(
            height: 12,
            child: Row(
              children: [
                for (var i = 0; i < retenues.length; i++) ...[
                  if (i > 0) const SizedBox(width: 2),
                  Expanded(
                    flex: retenues[i].valeur,
                    child: ColoredBox(color: retenues[i].teinte),
                  ),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 14,
          runSpacing: 8,
          children: [
            for (final part in retenues)
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 10,
                    height: 10,
                    decoration: BoxDecoration(
                      color: part.teinte,
                      borderRadius: BorderRadius.circular(3),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    '${part.libelle} : ${part.valeur}',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: AppColors.ink,
                    ),
                  ),
                ],
              ),
          ],
        ),
      ],
    );
  }
}

class PartRepartition {
  const PartRepartition({
    required this.libelle,
    required this.valeur,
    required this.teinte,
  });

  final String libelle;
  final int valeur;
  final Color teinte;
}

/// Un anneau de progression, avec sa part écrite au centre.
///
/// Dessiné à la main plutôt qu'avec `CircularProgressIndicator` : il faut un
/// trait épais, des bouts arrondis, un fond d'anneau visible et un texte au
/// centre — quatre choses que le widget de la bibliothèque ne donne pas.
class AnneauProgression extends StatelessWidget {
  const AnneauProgression({
    super.key,
    required this.part,
    required this.centre,
    required this.sousCentre,
    this.teinte = AppColors.blueBright,
    this.diametre = 92,
  });

  /// De 0 à 1. Nulle quand il n'y a rien à mesurer : l'anneau reste vide et
  /// le centre doit alors dire pourquoi.
  final double? part;
  final String centre;
  final String sousCentre;
  final Color teinte;
  final double diametre;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: diametre,
      height: diametre,
      child: CustomPaint(
        painter: _PeintreAnneau(part: part, teinte: teinte),
        child: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                centre,
                style: const TextStyle(
                  fontSize: 22,
                  height: 1.05,
                  fontWeight: FontWeight.w800,
                  color: Colors.white,
                ),
              ),
              Text(
                sousCentre,
                style: TextStyle(
                  fontSize: 10,
                  height: 1.35,
                  leadingDistribution: TextLeadingDistribution.even,
                  fontWeight: FontWeight.w600,
                  color: Colors.white.withValues(alpha: 0.72),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PeintreAnneau extends CustomPainter {
  _PeintreAnneau({required this.part, required this.teinte});

  final double? part;
  final Color teinte;

  @override
  void paint(Canvas canvas, Size size) {
    const epaisseur = 8.0;
    final rayon = (size.shortestSide - epaisseur) / 2;
    final centre = Offset(size.width / 2, size.height / 2);

    final fond = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = epaisseur
      ..strokeCap = StrokeCap.round
      ..color = Colors.white.withValues(alpha: 0.18);
    canvas.drawCircle(centre, rayon, fond);

    final valeur = part;
    if (valeur == null || valeur <= 0) return;

    final trait = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = epaisseur
      ..strokeCap = StrokeCap.round
      ..color = teinte;
    canvas.drawArc(
      Rect.fromCircle(center: centre, radius: rayon),
      -1.5707963, // midi
      6.2831853 * valeur.clamp(0.0, 1.0),
      false,
      trait,
    );
  }

  @override
  bool shouldRepaint(_PeintreAnneau ancien) =>
      ancien.part != part || ancien.teinte != teinte;
}

/// Une orientation, telle qu'elle se présente à l'élève.
///
/// La carte entière est la cible, et non une flèche de 20 pixels : c'est la
/// surface la plus facile à atteindre d'un pouce. Quand l'orientation ne mène
/// nulle part, la carte n'est pas cliquable **et ne porte pas de flèche** —
/// une flèche qui ne mène nulle part se presse deux fois avant qu'on y
/// renonce.
class CarteOrientation extends StatelessWidget {
  const CarteOrientation({super.key, required this.orientation, this.onOuvrir});

  final OrientationEleve orientation;
  final VoidCallback? onOuvrir;

  @override
  Widget build(BuildContext context) {
    final teinte = teinteDuNiveau(orientation.niveau);
    final cliquable = onOuvrir != null;

    final contenu = Padding(
      padding: const EdgeInsets.all(14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: teinte.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(_icone(orientation.motif), size: 20, color: teinte),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  orientation.titre,
                  style: const TextStyle(
                    fontSize: 14,
                    height: 1.35,
                    leadingDistribution: TextLeadingDistribution.even,
                    fontWeight: FontWeight.w800,
                    color: AppColors.ink,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  orientation.detail,
                  style: TextStyle(
                    fontSize: 12.5,
                    height: 1.35,
                    color: AppColors.inkMuted,
                  ),
                ),
              ],
            ),
          ),
          if (cliquable) ...[
            const SizedBox(width: 6),
            Icon(Icons.chevron_right_rounded, color: teinte, size: 22),
          ],
        ],
      ),
    );

    return Container(
      decoration: BoxDecoration(
        color: AppColors.cardBg,
        borderRadius: BorderRadius.circular(AppRadii.card),
        border: Border.all(color: AppColors.border),
      ),
      // Le liseré de gauche redit le niveau sans être le seul à le dire : le
      // libellé de l'orientation le porte déjà en mots.
      child: ClipRRect(
        borderRadius: BorderRadius.circular(AppRadii.card),
        child: Row(
          children: [
            Container(width: 4, constraints: const BoxConstraints(minHeight: 72), color: teinte),
            Expanded(
              child: cliquable
                  ? InkWell(onTap: onOuvrir, child: contenu)
                  : contenu,
            ),
          ],
        ),
      ),
    );
  }
}

/// La couleur d'un niveau d'orientation. Hors du widget, parce que le bandeau
/// s'en sert aussi — et deux tables de correspondance finiraient par se
/// contredire.
Color teinteDuNiveau(NiveauOrientation niveau) => switch (niveau) {
  NiveauOrientation.urgent => AppColors.danger,
  NiveauOrientation.attention => AppColors.warning,
  NiveauOrientation.information => AppColors.blue,
  NiveauOrientation.satisfaction => AppColors.success,
};

IconData _icone(MotifOrientation motif) => switch (motif) {
  MotifOrientation.compositionOuverte => Icons.timer_outlined,
  MotifOrientation.devoirHorsDelai => Icons.priority_high_rounded,
  MotifOrientation.devoirProche => Icons.event_available_outlined,
  MotifOrientation.devoirsEnAttente => Icons.assignment_outlined,
  MotifOrientation.absencesNonJustifiees => Icons.event_busy_outlined,
  MotifOrientation.nouveauxCours => Icons.auto_stories_outlined,
  MotifOrientation.exercicesDisponibles => Icons.fitness_center_outlined,
  MotifOrientation.ajour => Icons.verified_outlined,
};

/// Le titre d'une section, à la mesure de l'espace élève : plus court que
/// `SectionHeader`, et avec une place pour une précision à droite.
class TitreSection extends StatelessWidget {
  const TitreSection({super.key, required this.titre, this.appoint});

  final String titre;
  final String? appoint;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: Text(
              titre,
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w800,
                color: AppColors.ink,
              ),
            ),
          ),
          if (appoint != null)
            Text(
              appoint!,
              style: TextStyle(fontSize: 12, color: AppColors.inkMuted),
            ),
        ],
      ),
    );
  }
}
