// Les adresses de l'espace élève, déclarées une fois pour les deux
// applications.
//
// Ces écrans servent dans deux binaires : l'ERP des cadres, où l'espace élève
// est une page parmi quarante, et l'application de l'élève, où il est tout.
// Les deux routeurs — `router.dart` et `routeur_eleve.dart` — déclarent donc
// les mêmes chemins, et les écrans n'en connaissent pas d'autres.
//
// La raison d'en faire des constantes plutôt que de recopier les chaînes :
// un chemin recopié dans deux routeurs et deux écrans se corrige à trois
// endroits sur quatre. Le quatrième donne un écran blanc dans une seule des
// deux applications, sans la moindre erreur à l'écran ni dans les journaux.
abstract final class AdressesEspaceEleve {
  /// Les trois rubriques : mes cours, mes devoirs, ma situation.
  static const espace = '/scolarite/mon-espace';

  /// La composition d'un devoir. Le sujet se passe par `extra`, jamais dans
  /// le chemin : un identifiant collé dans une barre d'adresse n'ouvre rien.
  static const devoir = '/scolarite/mon-espace/devoir';
}
