/// Rend lisible un numéro de téléphone ivoirien — ou plusieurs dans le même
/// champ.
///
/// ⚠ POURQUOI CE FICHIER EXISTE. Le 10/12/2026, la fiche d'une élève affichait
/// son contact d'urgence ainsi :
///
///     07 47 28 37 37 01 01 00 43 61
///
/// Ce ne sont pas dix groupes : ce sont DEUX numéros, `0747283737` et
/// `0101004361`, qu'un formatage par paires avait soudés. L'œil ne pouvait
/// plus dire où le premier finissait — et c'est précisément ce qu'on demande à
/// ce champ : savoir qui appeler.
///
/// EN CÔTE D'IVOIRE UN NUMÉRO FAIT DIX CHIFFRES, depuis le passage à dix de
/// 2021. C'est cette règle qui permet de découper : une suite de vingt
/// chiffres est deux numéros, trente en est trois. Le code ne devine rien, il
/// compte.
///
/// Ce qui est délibérément conservé plutôt que rejeté : une suite dont la
/// longueur ne tombe pas juste (sept chiffres, douze chiffres) est rendue
/// telle quelle, groupée par paires. Un champ mal saisi doit rester LISIBLE et
/// corrigible, pas disparaître derrière un « — » qui ferait croire à une fiche
/// vide.
library;

/// Les séparateurs qu'une personne écrit entre deux numéros. Respectés quand
/// ils sont là ; le comptage prend le relais quand ils manquent.
final RegExp _separateurs = RegExp(r'[/,;|\n]');

final RegExp _pasUnChiffre = RegExp(r'\D');

/// Longueur d'un numéro ivoirien.
const int _longueurNumero = 10;

/// L'indicatif du pays, sous ses deux écritures.
const List<String> _indicatifs = ['00225', '225'];

/// Formate [valeur] pour l'affichage. Rend [vide] quand il n'y a rien.
///
/// Passez `vide: ''` là où le libellé doit disparaître avec sa valeur, et
/// laissez le tiret cadratin là où la fiche montre ses rubriques vides.
String telephoneLisible(String? valeur, {String vide = '—'}) {
  if (valeur == null || valeur.trim().isEmpty) return vide;

  final numeros = <String>[];
  for (final morceau in valeur.split(_separateurs)) {
    final chiffres = morceau.replaceAll(_pasUnChiffre, '');
    if (chiffres.isEmpty) continue;
    numeros.addAll(_decouper(chiffres));
  }

  // Un champ qui ne contient aucun chiffre — « néant », « voir le père » — est
  // rendu intact : c'est une information, même si ce n'est pas un numéro.
  if (numeros.isEmpty) return valeur.trim();
  return numeros.join(' / ');
}

/// Découpe une suite de chiffres en numéros entiers, quand elle s'y prête.
List<String> _decouper(String chiffres) {
  var corps = chiffres;
  var indicatif = '';

  // `+225` n'est retiré que s'il laisse derrière lui un compte juste. Sans
  // cette condition, un numéro local commençant par 225 serait amputé.
  for (final prefixe in _indicatifs) {
    if (corps.length > prefixe.length &&
        corps.startsWith(prefixe) &&
        (corps.length - prefixe.length) % _longueurNumero == 0) {
      indicatif = '+225 ';
      corps = corps.substring(prefixe.length);
      break;
    }
  }

  if (corps.length % _longueurNumero != 0) {
    return ['$indicatif${_parPaires(corps)}'];
  }

  final numeros = <String>[];
  for (var i = 0; i < corps.length; i += _longueurNumero) {
    final numero = _parPaires(corps.substring(i, i + _longueurNumero));
    numeros.add(i == 0 ? '$indicatif$numero' : numero);
  }
  return numeros;
}

/// « 0747283737 » → « 07 47 28 37 37 ».
String _parPaires(String chiffres) {
  final buffer = StringBuffer();
  for (var i = 0; i < chiffres.length; i += 2) {
    if (i > 0) buffer.write(' ');
    final fin = i + 2 > chiffres.length ? chiffres.length : i + 2;
    buffer.write(chiffres.substring(i, fin));
  }
  return buffer.toString();
}
