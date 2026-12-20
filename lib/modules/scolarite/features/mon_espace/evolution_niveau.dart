// L'évolution du palier de l'élève — sans réseau, sans écran, sans Supabase.
//
// CE FICHIER EST LE FRÈRE DE `niveaux_matieres.dart`. Celui-là dit OÙ
// l'élève en est aujourd'hui, matière par matière. Celui-ci dit S'IL
// PROGRESSE : une courbe générale et une courbe par matière, décision de
// l'école du 11/12/2026.
//
// ⚠ LA COURBE N'A QUE TROIS HAUTEURS, ET CE N'EST PAS UNE LIMITE TECHNIQUE.
// Toute courbe CONTINUE du niveau est la note déguisée : une hauteur qui
// croît avec la moyenne s'inverse dès qu'on connaît la formule, et la
// formule voyage dans l'APK, sur le téléphone de l'élève. Un « indice sur
// 100 » rendrait exactement ce que l'école a décidé de taire.
//
// La courbe ne monte donc que par marches — faible, moyen, fort — et
// `hauteur` ne prend que 1, 2 ou 3. **N'interpolez pas entre deux points
// pour adoucir le tracé** : une valeur intermédiaire n'existe pas, et la
// dessiner reviendrait à inventer une précision que le serveur refuse de
// donner.
//
// CHAQUE POINT EST UN CUMUL, PAS UN CONTRÔLE. Le serveur rend le palier de
// la moyenne pondérée depuis le premier contrôle, pas celui du contrôle
// seul. La courbe montre donc une trajectoire, et non une suite de résultats
// isolés — c'est voulu : un accident de parcours ne doit pas se lire comme
// une chute, et aucun point au-delà du premier ne se rapporte à une note.
//
// L'ABSCISSE EST LE RANG, PAS LA DATE. Deux contrôles enregistrés le même
// jour occupent deux abscisses distinctes ; à l'échelle des jours la courbe
// se replierait sur elle-même. `quand` ne sert qu'à étiqueter.
//
// Voir `supabase/migrations/20261211000000_le_niveau_de_leleve_se_suit_dans_
// le_temps.sql` : c'est là, et là seulement, que vivent les seuils.

import 'niveaux_matieres.dart';

/// Le sens dans lequel va la courbe, du premier point au dernier.
///
/// Nul quand la courbe n'a qu'un point : un seul contrôle ne dessine aucune
/// tendance, et en annoncer une serait mentir.
enum TendanceNiveau { progression, stabilite, recul }

extension LibellesTendance on TendanceNiveau {
  /// Ce que l'élève lit sous la courbe. Jamais un reproche : « recul » décrit
  /// le tracé, et la phrase qui l'accompagne dit quoi faire.
  String get libelle => switch (this) {
    TendanceNiveau.progression => 'En progression',
    TendanceNiveau.stabilite => 'Stable',
    TendanceNiveau.recul => 'En baisse',
  };

  String get explication => switch (this) {
    TendanceNiveau.progression =>
      'Votre palier a monté depuis le premier contrôle. Ce que vous faites '
          'fonctionne : continuez.',
    TendanceNiveau.stabilite =>
      'Votre palier n’a pas changé depuis le premier contrôle.',
    TendanceNiveau.recul =>
      'Votre palier a baissé depuis le premier contrôle. Reprenez les leçons '
          'et parlez-en à votre instructeur : c’est le moment, pas plus tard.',
  };
}

/// Un point de courbe : un rang, un palier, et la date qui l'étiquette.
class PointNiveau {
  const PointNiveau({required this.rang, required this.niveau, this.quand});

  /// Le numéro du point dans sa propre courbe, à partir de 1. C'est
  /// l'abscisse.
  final int rang;

  final NiveauMatiere niveau;

  /// Le jour où le contrôle a été enregistré. Nul si le serveur ne l'a pas
  /// rendu — l'étiquette se tait alors, la courbe se trace quand même.
  final DateTime? quand;

  /// La hauteur du tracé : 1 faible, 2 moyen, 3 fort.
  ///
  /// Trois valeurs entières, et pas une de plus. Voir l'avertissement en tête
  /// de fichier.
  int get hauteur => switch (niveau) {
    NiveauMatiere.faible => 1,
    NiveauMatiere.moyen => 2,
    NiveauMatiere.fort => 3,
  };
}

/// Une courbe complète : celle d'une matière, ou la générale.
class CourbeNiveau {
  const CourbeNiveau({required this.points, this.matiere, this.code});

  /// Les points, du premier contrôle au dernier. Jamais vide : une courbe
  /// sans point n'est pas construite.
  final List<PointNiveau> points;

  /// Le nom de la matière. **Nul pour la courbe générale** — c'est ce qui la
  /// distingue, et le serveur emploie la même convention.
  final String? matiere;

  final String? code;

  bool get estGenerale => matiere == null;

  /// Le titre affiché au-dessus du tracé.
  String get titre => matiere ?? 'Toutes matières';

  /// Le palier d'aujourd'hui : celui du dernier point.
  NiveauMatiere get niveauActuel => points.last.niveau;

  /// Combien de contrôles composent la courbe.
  int get nombrePoints => points.length;

  /// Le sens du tracé, ou nul s'il n'y a qu'un point.
  TendanceNiveau? get tendance {
    if (points.length < 2) return null;
    final depart = points.first.hauteur;
    final arrivee = points.last.hauteur;
    if (arrivee > depart) return TendanceNiveau.progression;
    if (arrivee < depart) return TendanceNiveau.recul;
    return TendanceNiveau.stabilite;
  }
}

/// Lit les lignes rendues par `scolarite.mon_evolution_niveau()`.
///
/// **L'ordre d'arrivée est conservé** : le serveur rend la courbe générale en
/// premier, puis les matières. Le retrier ici déplacerait la générale au
/// milieu des autres.
///
/// Une ligne dont le palier est inconnu est écartée, comme dans
/// `niveauxParMatiere` et pour la même raison : mieux vaut un point manquant
/// qu'un point placé au hasard sur une hauteur qui n'est pas la sienne. Si un
/// palier s'ajoute un jour à la base, ce fichier est à compléter et
/// `test/evolution_niveau_test.dart` tient la marche.
///
/// Une courbe qui se retrouverait sans aucun point valide n'est pas rendue.
List<CourbeNiveau> courbesDeNiveau(Iterable<Map<String, dynamic>> lignes) {
  // La clé nulle est la courbe générale. `LinkedHashMap` par défaut en Dart :
  // l'ordre d'insertion est l'ordre d'arrivée, et c'est ce qu'on veut.
  final parCourbe = <String?, List<PointNiveau>>{};
  final codes = <String?, String?>{};

  for (final ligne in lignes) {
    final niveau = _niveauDe(ligne['niveau_atteint']);
    if (niveau == null) continue;

    final rang = (ligne['rang'] as num?)?.toInt();
    if (rang == null) continue;

    final brutNom = (ligne['matiere_nom'] as String?)?.trim();
    final nom = brutNom == null || brutNom.isEmpty ? null : brutNom;

    final brutCode = (ligne['matiere_code'] as String?)?.trim();
    codes[nom] ??= brutCode == null || brutCode.isEmpty ? null : brutCode;

    parCourbe
        .putIfAbsent(nom, () => <PointNiveau>[])
        .add(
          PointNiveau(
            rang: rang,
            niveau: niveau,
            quand: _dateDe(ligne['quand']),
          ),
        );
  }

  final courbes = <CourbeNiveau>[];
  for (final entree in parCourbe.entries) {
    final points = entree.value..sort((a, b) => a.rang.compareTo(b.rang));
    if (points.isEmpty) continue;
    courbes.add(
      CourbeNiveau(
        points: points,
        matiere: entree.key,
        code: codes[entree.key],
      ),
    );
  }
  return courbes;
}

/// La courbe générale, ou nulle si le serveur n'en a pas rendu.
CourbeNiveau? courbeGenerale(Iterable<CourbeNiveau> courbes) {
  for (final courbe in courbes) {
    if (courbe.estGenerale) return courbe;
  }
  return null;
}

/// Les courbes des matières, sans la générale, dans l'ordre d'arrivée.
List<CourbeNiveau> courbesParMatiere(Iterable<CourbeNiveau> courbes) =>
    courbes.where((c) => !c.estGenerale).toList();

/// Le résumé en une ligne, pour l'appoint du titre de section.
///
/// Il ne compte que les contrôles de la courbe générale : c'est le seul
/// nombre qui vaille pour l'ensemble, les matières se recoupant.
String? resumeDeLevolution(Iterable<CourbeNiveau> courbes) {
  final generale = courbeGenerale(courbes);
  if (generale == null) return null;

  final nb = generale.nombrePoints;
  final controles = nb == 1 ? '1 contrôle' : '$nb contrôles';
  final tendance = generale.tendance;
  return tendance == null ? controles : '$controles · ${tendance.libelle}';
}

NiveauMatiere? _niveauDe(Object? brut) => switch (brut) {
  'fort' => NiveauMatiere.fort,
  'moyen' => NiveauMatiere.moyen,
  'faible' => NiveauMatiere.faible,
  _ => null,
};

/// Le serveur rend une `date`. Selon le transport elle arrive en texte
/// (« 2026-12-11 ») ou déjà construite. Une date illisible n'est pas une
/// raison de perdre le point : elle devient nulle, et l'étiquette se tait.
DateTime? _dateDe(Object? brut) => switch (brut) {
  DateTime date => date,
  String texte => DateTime.tryParse(texte),
  _ => null,
};
