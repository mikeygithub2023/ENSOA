import 'dart:typed_data';

/// Un document réduit à ce qui se lit.
///
/// Word, PowerPoint et Excel n'ont rien en commun dans leurs fichiers, mais
/// tout en commun à l'écran : des titres, des paragraphes, des listes, des
/// tableaux, des images. Chaque lecteur rend donc cette même suite de blocs,
/// et un seul widget les affiche. Ajouter un format, c'est écrire un lecteur
/// de plus — jamais un écran de plus.
///
/// ⚠ CE N'EST PAS UNE COPIE DE LA MISE EN PAGE. Word pagine, place en
/// colonnes, choisit ses polices ; nous ne rendons que le texte, son relief
/// et son ordre. Sur un téléphone c'est d'ailleurs préférable : le texte se
/// replie à la largeur de l'écran au lieu d'obliger à balayer une page A4.
/// Ce que nous promettons est **lisible et fidèle au contenu**, pas
/// identique à l'impression.
sealed class Bloc {
  const Bloc();
}

/// Un intertitre. [niveau] vaut 1 pour le plus grand, 3 au plus profond :
/// au-delà, Word distingue des degrés qu'un téléphone ne saurait rendre.
class Titre extends Bloc {
  const Titre(this.texte, {this.niveau = 1});

  final String texte;
  final int niveau;
}

/// Un paragraphe, découpé en fragments parce que le relief change en cours
/// de phrase : un seul mot peut être en gras.
class Paragraphe extends Bloc {
  const Paragraphe(this.fragments, {this.puce = false, this.retrait = 0});

  final List<Fragment> fragments;

  /// Un élément de liste — à puce ou numéroté, la distinction se perd et
  /// c'est sans conséquence pour la lecture.
  final bool puce;

  /// Profondeur d'imbrication de la liste, 0 au premier niveau.
  final int retrait;

  String get texte => fragments.map((f) => f.texte).join();

  bool get estVide => texte.trim().isEmpty;
}

/// Un morceau de texte d'un seul tenant typographique.
class Fragment {
  const Fragment(
    this.texte, {
    this.gras = false,
    this.italique = false,
    this.souligne = false,
  });

  final String texte;
  final bool gras;
  final bool italique;
  final bool souligne;

  /// Deux fragments de même relief se recollent : Word découpe souvent une
  /// phrase en dix morceaux identiques, un par correction orthographique
  /// passée dessus.
  bool memeRelief(Fragment autre) =>
      gras == autre.gras &&
      italique == autre.italique &&
      souligne == autre.souligne;
}

/// Une image du document, telle qu'elle y est rangée.
class ImageIncluse extends Bloc {
  const ImageIncluse(this.octets, {this.nom});

  final Uint8List octets;

  /// Le nom du fichier dans l'archive — sert au diagnostic, pas à l'écran.
  final String? nom;
}

/// Un tableau. Chaque cellule est réduite à son texte : un tableau Word peut
/// contenir des paragraphes entiers, mais les rendre ici demanderait une
/// colonne de largeur inconnue dans un écran de téléphone.
class TableauBloc extends Bloc {
  const TableauBloc(this.lignes, {this.premiereLigneEnTete = true});

  final List<List<String>> lignes;
  final bool premiereLigneEnTete;
}

/// Ce qui sépare deux parties d'un document composite : une diapositive de
/// la suivante, une feuille de calcul de la suivante.
class Separateur extends Bloc {
  const Separateur(this.titre, {this.rang});

  final String titre;

  /// Le numéro affiché — « Diapositive 3 » — quand il y en a un.
  final int? rang;
}

/// Ce qu'un lecteur rend : les blocs, et ce qu'il n'a pas su lire.
///
/// Le second compte autant que le premier. Un document dont une partie
/// échappe au lecteur doit le dire à l'élève, sans quoi il réviserait sur un
/// cours amputé en croyant l'avoir lu en entier.
class Document {
  const Document(this.blocs, {this.avertissements = const []});

  final List<Bloc> blocs;
  final List<String> avertissements;

  bool get estVide => blocs.isEmpty;
}
