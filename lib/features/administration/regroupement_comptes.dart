import '../../core/postes.dart';
import '../../models/profil.dart';
import '../../modules/scolarite/models/division.dart';

/// Le poste d'un compte, su de ses rôles et de sa division.
///
/// Les rôles seuls ne suffisent pas : commander une division qui instruit et
/// commander la Division de Commandement et Logistique posent le même rôle
/// `chef_division`. C'est la division rattachée au compte qui les sépare, et
/// [divisions] sert à la reconnaître. Tant qu'elle n'est pas lue, le poste
/// ordinaire est rendu — la liste se corrigera d'elle-même au chargement.
Poste? posteDuCompte(Profil compte, List<Division>? divisions) =>
    posteDepuisRoles(
      compte.roleScolarite,
      compte.roleLogistique,
      divisionInstruit: divisionInstruit(compte.divisionId, divisions),
    );

/// La cellule où l'on cherche un compte : on pense « le garage », « la
/// santé », pas « le compte n° 27 ». Les comptes de l'école ne portent pas
/// de cellule en base ; c'est leur poste qui la dit, et pour un service créé
/// par l'administrateur, le nom de ce service.
String celluleDuPoste(Poste? poste) => switch (poste) {
  Poste.administrateur => 'Commandement et administration',
  Poste.chefDivision => 'Commandants de division',
  Poste.divisionCommandementLogistique =>
    'Division de Commandement et Logistique',
  Poste.commandantPromotion => 'Commandants de promotion',
  Poste.commandantBrigade => 'Commandants de brigade',
  Poste.infirmerie => 'Service de santé',
  Poste.eleveStagiaire => 'Élèves / Stagiaires',
  Poste.chefSoutienTechnique => 'État-major Soutien technique',
  Poste.soutienPetrolier => 'Soutien pétrolier',
  Poste.garage => 'Garage',
  Poste.armurerie => 'Armurerie',
  Poste.postePolice => 'Poste de Police',
  Poste.officierAdjoint => 'Officiers adjoints',
  Poste.profilPersonnalise => 'Service non précisé',
  null => 'Poste non reconnu',
};

/// Les comptes rangés par cellule, dans l'ordre de l'organisation de
/// l'école ; les services créés suivent, par ordre alphabétique. Dans chaque
/// cellule, les comptes vont par ordre alphabétique du nom, puis du prénom.
///
/// [services] : le nom de chaque service créé, par identifiant.
/// [divisions] sert à reconnaître celui qui commande la Division de
/// Commandement et Logistique : son rôle est celui d'un commandant de
/// division, seule sa division le distingue. Laissée nulle, il se range avec
/// les commandants de division — ce qu'il est, après tout.
List<(String, List<Profil>)> regrouperComptes(
  List<Profil> comptes,
  Map<String, String> services, {
  List<Division>? divisions,
}) {
  final parCellule = <String, List<Profil>>{};
  final rang = <String, (int, String)>{};

  for (final c in comptes) {
    final poste = posteDuCompte(c, divisions);
    final service = poste == Poste.profilPersonnalise
        ? services[c.profilPersonnaliseId]
        : null;
    final cellule = service ?? celluleDuPoste(poste);
    parCellule.putIfAbsent(cellule, () => []).add(c);
    rang[cellule] = poste == null
        ? (Poste.values.length + 1, '')
        : poste == Poste.profilPersonnalise
        ? (Poste.values.length, _cle(cellule))
        : (poste.index, '');
  }

  int parNom(Profil a, Profil b) {
    final noms = _cle(a.nom).compareTo(_cle(b.nom));
    return noms != 0 ? noms : _cle(a.prenom).compareTo(_cle(b.prenom));
  }

  final cellules = parCellule.keys.toList()
    ..sort((a, b) {
      final (ra, ca) = rang[a]!;
      final (rb, cb) = rang[b]!;
      return ra != rb ? ra.compareTo(rb) : ca.compareTo(cb);
    });
  return [for (final k in cellules) (k, parCellule[k]!..sort(parNom))];
}

/// « Élodie » se range avec les E, et « kone » avec « KONE ».
String _cle(String texte) {
  const accents = {
    'à': 'a',
    'â': 'a',
    'ä': 'a',
    'á': 'a',
    'é': 'e',
    'è': 'e',
    'ê': 'e',
    'ë': 'e',
    'î': 'i',
    'ï': 'i',
    'í': 'i',
    'ô': 'o',
    'ö': 'o',
    'ó': 'o',
    'ù': 'u',
    'û': 'u',
    'ü': 'u',
    'ú': 'u',
    'ç': 'c',
    'ÿ': 'y',
    'œ': 'oe',
    'æ': 'ae',
  };
  final b = StringBuffer();
  for (final ch in texte.trim().toLowerCase().split('')) {
    b.write(accents[ch] ?? ch);
  }
  return b.toString();
}
