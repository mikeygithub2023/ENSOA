// Le niveau de l'élève par matière — sans réseau, sans écran, sans Supabase.
//
// POURQUOI CE FICHIER EXISTE, ET CE QU'IL CHANGE À LA RÈGLE DE L'ÉCOLE.
// L'élève ne voit aucune note, et cela ne change pas : ni moyenne, ni rang,
// ni note de contrôle, ni note de devoir. Mais une règle qui ne dit rien du
// tout laissait l'élève travailler à l'aveugle — il ne savait pas où porter
// son effort. L'école a tranché : il doit connaître, **matière par matière**,
// s'il est fort, moyen ou faible. Rien de plus.
//
// LE CHIFFRE NE QUITTE PAS LE SERVEUR. C'est `scolarite.mon_profil_matieres()`
// (migration `…042_profil_matieres_eleve.sql`) qui calcule la moyenne de
// chaque matière et ne rend que le palier atteint. Les seuils de l'école, sur
// 20, y sont écrits une seule fois :
//
//     14 et plus → fort     10 à 14 → moyen     moins de 10 → faible
//
// **Ne recalculez jamais ces seuils ici.** Le téléphone ne reçoit pas de
// note : il n'a rien à seuiller. Les écrire en double, c'est garantir qu'un
// jour les deux divergeront, et que l'élève lira un palier que son bulletin
// contredit.
//
// CE QU'ON NE PEUT PAS RECONSTITUER depuis ce qui arrive ici. Le palier, le
// nom de la matière, et le nombre de notes qui la composent. Pas la moyenne,
// pas les notes, et rien d'un camarade — la fonction ne lit que les notes de
// l'appelant, quelle que soit la main qui l'appelle.
//
// ⚠ UNE MATIÈRE SANS NOTE N'EST PAS UN POINT FAIBLE. Le serveur ne la rend
// pas du tout : elle n'a pas encore été évaluée. L'écran doit la taire, pas
// la ranger dans les faibles.

/// Le palier atteint dans une matière.
///
/// L'ordre de déclaration **est** l'ordre d'affichage : ce qui est tenu
/// d'abord, ce qui reste à faire ensuite. Les noms reprennent exactement les
/// valeurs rendues par `mon_profil_matieres()` — voir [niveauxParMatiere].
enum NiveauMatiere { fort, moyen, faible }

extension LibellesNiveau on NiveauMatiere {
  /// La marque posée en regard de la matière, sur une pastille.
  String get libelle => switch (this) {
    NiveauMatiere.fort => 'Point fort',
    NiveauMatiere.moyen => 'Acquis',
    NiveauMatiere.faible => 'À renforcer',
  };

  /// Le titre du groupe.
  ///
  /// Aucun de ces mots ne juge l'élève : « à renforcer » dit ce qu'il y a à
  /// faire, « insuffisant » dirait ce qu'il vaut. La différence n'est pas
  /// cosmétique — c'est elle qui permet à l'école de montrer un palier sans
  /// rompre sa règle.
  String get titreGroupe => switch (this) {
    NiveauMatiere.fort => 'Vos points forts',
    NiveauMatiere.moyen => 'Ce qui est acquis',
    NiveauMatiere.faible => 'Où porter votre effort',
  };

  /// Ce que l'élève peut en faire. Jamais un reproche.
  String get conseil => switch (this) {
    NiveauMatiere.fort =>
      'Vous y êtes au-dessus de l’attendu. Tenez ce niveau.',
    NiveauMatiere.moyen =>
      'Le niveau est atteint. Un peu de travail régulier le consolide.',
    NiveauMatiere.faible =>
      'C’est ici que l’effort compte le plus : reprenez les leçons et les '
          'exercices de la matière, et demandez à votre instructeur.',
  };
}

/// Une matière et le palier qu'y atteint l'élève. Sans aucun chiffre tiré de
/// ses notes, hormis leur nombre.
class NiveauParMatiere {
  const NiveauParMatiere({
    required this.matiere,
    required this.niveau,
    required this.nombreNotes,
    this.code,
  });

  final String matiere;
  final NiveauMatiere niveau;

  /// Combien de notes composent le palier. Ce n'est pas une note : c'est ce
  /// qui dit à l'élève si le palier repose sur une évaluation ou sur dix.
  final int nombreNotes;

  /// Le code de la matière au catalogue. Nul quand elle n'en porte pas.
  final String? code;
}

/// Lit les lignes rendues par `scolarite.mon_profil_matieres()`.
///
/// **L'ordre d'arrivée est conservé** : le serveur range les matières de la
/// plus forte à la plus faible, et c'est le seul classement dont l'élève
/// dispose. Le retrier par nom le lui enlèverait.
///
/// Une ligne dont le palier est inconnu est écartée. C'est délibéré : si un
/// jour la base ajoute un palier, mieux vaut une matière manquante qu'une
/// matière rangée au hasard dans un palier qui n'est pas le sien. Ce fichier
/// est alors à compléter, et `test/niveaux_matieres_test.dart` tient la
/// marche.
List<NiveauParMatiere> niveauxParMatiere(
  Iterable<Map<String, dynamic>> lignes,
) {
  final trouves = <NiveauParMatiere>[];
  for (final ligne in lignes) {
    final niveau = _niveauDe(ligne['niveau_atteint']);
    if (niveau == null) continue;

    final nom = (ligne['matiere_nom'] as String?)?.trim();
    if (nom == null || nom.isEmpty) continue;

    final code = (ligne['matiere_code'] as String?)?.trim();

    trouves.add(
      NiveauParMatiere(
        matiere: nom,
        niveau: niveau,
        nombreNotes: (ligne['nombre_notes'] as num?)?.toInt() ?? 0,
        code: code == null || code.isEmpty ? null : code,
      ),
    );
  }
  return trouves;
}

NiveauMatiere? _niveauDe(Object? brut) => switch (brut) {
  'fort' => NiveauMatiere.fort,
  'moyen' => NiveauMatiere.moyen,
  'faible' => NiveauMatiere.faible,
  _ => null,
};

/// Range les matières par palier, dans l'ordre de [NiveauMatiere], et
/// **omet les paliers vides** : un groupe « Où porter votre effort » sans
/// matière se lirait comme une panne, pas comme une bonne nouvelle.
///
/// À l'intérieur d'un groupe, l'ordre d'arrivée est conservé.
Map<NiveauMatiere, List<NiveauParMatiere>> parNiveau(
  Iterable<NiveauParMatiere> matieres,
) {
  final groupes = <NiveauMatiere, List<NiveauParMatiere>>{};
  for (final niveau in NiveauMatiere.values) {
    final duNiveau = matieres.where((m) => m.niveau == niveau).toList();
    if (duNiveau.isNotEmpty) groupes[niveau] = duNiveau;
  }
  return groupes;
}

/// Le résumé en une ligne, pour l'appoint du titre de section.
///
/// Il ne nomme que ce qui existe : « 3 points forts » quand il n'y a rien à
/// renforcer, et rien du tout quand il n'y a aucune matière évaluée.
String? resumeDesNiveaux(Iterable<NiveauParMatiere> matieres) {
  final groupes = parNiveau(matieres);
  if (groupes.isEmpty) return null;

  final morceaux = <String>[];
  final forts = groupes[NiveauMatiere.fort]?.length ?? 0;
  final moyens = groupes[NiveauMatiere.moyen]?.length ?? 0;
  final faibles = groupes[NiveauMatiere.faible]?.length ?? 0;

  if (forts > 0) morceaux.add(forts == 1 ? '1 point fort' : '$forts points forts');
  if (moyens > 0) morceaux.add('$moyens acquise${moyens == 1 ? '' : 's'}');
  if (faibles > 0) morceaux.add('$faibles à renforcer');

  return morceaux.join(' · ');
}
