/// Formate un entier avec un espace comme séparateur de milliers
/// (ex. 9999999 → "9 999 999"), pour la lisibilité des grandes quantités
/// (litres de carburant, kilométrages...).
String formatMilliers(int n) {
  final negatif = n < 0;
  final chiffres = n.abs().toString();
  final buffer = StringBuffer();
  for (int i = 0; i < chiffres.length; i++) {
    if (i > 0 && (chiffres.length - i) % 3 == 0) buffer.write(' ');
    buffer.write(chiffres[i]);
  }
  return (negatif ? '-' : '') + buffer.toString();
}

/// « 12/12/2026 », ou « 12/12/2026 à 14 h 30 » quand la date porte une heure.
///
/// Le jour est formaté par l'appelant : chaque écran a le sien — « 12/12/2026 »
/// ici, « vendredi 12 décembre » là —, et il n'y a pas de raison de les
/// unifier. Ce qui est commun, et qui ne doit exister qu'ici, c'est la façon
/// de coller l'heure derrière.
///
/// ⚠ Minuit veut dire « sans heure » : voir `porteUneHeure` dans
/// `modules/scolarite/models/cours.dart`. Écrire « à 00 h 00 » se lirait
/// comme une échéance à la minute près, alors que c'est l'inverse qui est
/// voulu — la journée entière.
String jourEtHeure(DateTime quand, String jourFormate) {
  if (quand.hour == 0 && quand.minute == 0) return jourFormate;
  final h = quand.hour.toString().padLeft(2, '0');
  final m = quand.minute.toString().padLeft(2, '0');
  return '$jourFormate à ${h}h$m';
}
