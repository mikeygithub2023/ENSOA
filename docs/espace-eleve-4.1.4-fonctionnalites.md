# Espace Élève — ce que fait l'application

**Version 4.1.4** (code 2007) · `ci.ensoa.espace_eleve` · 58,7 Mo · Android 7 et au-delà
École Nationale des Sous-Officiers d'Active — 11 décembre 2026

---

## En une phrase

Une application réservée aux élèves, installée sur leur téléphone, par laquelle ils
consultent leurs leçons, composent leurs devoirs et suivent leur progression —
**sans jamais voir une note chiffrée**, et **sans pouvoir photographier leur écran**.

---

## 1. Les cinq rubriques

L'application s'ouvre sur cinq onglets en bas de l'écran.

| Onglet | Ce que l'élève y trouve |
|---|---|
| **Accueil** | Son tableau de bord : ce qu'il doit faire maintenant, ses statistiques, son avancement, son niveau par matière |
| **Cours** | Les leçons de sa phase, avec le document joint quand l'instructeur en a déposé un |
| **Exercices** | Les exercices d'application, présentés de la même façon |
| **Devoirs** | Ce qu'il a à rendre, ce qu'il a déjà remis, et le bouton pour composer |
| **Moi** | Son assiduité, ses absences, ses permissions, sa fiche personnelle |

---

## 2. Le tableau de bord

### « À faire maintenant »
L'application lit la situation de l'élève et lui dit **ce qui l'attend**, dans l'ordre
d'urgence :

- une composition **déjà ouverte** — le chronomètre court, même écran fermé ;
- un devoir **hors délai** ;
- un devoir dont **l'échéance approche** (trois jours) ;
- les devoirs **en attente** ;
- ou, quand il n'y a rien : **il est à jour**.

Chaque mention mène directement à l'endroit où agir.

### « Mes statistiques »
Quatre compteurs : cours, exercices, devoirs à rendre (dont ceux déjà commencés) et
absences (dont les non justifiées). Des quantités, pas des appréciations.

### « Mon avancement »
Une courbe par matière, qui montre **comment son niveau a évolué** au fil de ses
contrôles. Trois hauteurs seulement : **Haut, Moyen, Faible**.

Neuf contrôles sont visibles à la fois ; au-delà, la courbe **coulisse horizontalement**
et s'ouvre sur les plus récents. L'échelle reste affichée à gauche pendant le défilement.

### « Mon niveau par matière »
Chaque matière avec son palier : **Point fort**, **Acquis**, ou **À renforcer**.
Les matières sont rangées de la plus solide à la plus fragile — c'est le seul
classement dont l'élève dispose.

---

## 3. Composer un devoir

L'élève ouvre le sujet depuis l'onglet **Devoirs**. Ce qu'il faut savoir :

- **Le chronomètre ne lui appartient pas.** Le temps restant vient du serveur à
  l'ouverture. Reculer l'horloge du téléphone ne rend pas une minute ; fermer
  l'application ne l'arrête pas.
- **L'ordre des questions et des propositions lui est propre.** Son voisin n'a pas le
  même sujet affiché dans le même ordre.
- **Une seule composition par devoir.** Une fois la copie remise, elle ne se reprend pas.
- **À zéro, la copie part** avec les réponses cochées.
- **Aucune bonne réponse ne quitte la base.** L'application ne sait pas corriger : elle
  ne reçoit jamais quelle proposition est juste.
- **La note est établie par le serveur**, à partir des identifiants cochés. Un élève ne
  peut pas s'attribuer une note, quoi qu'il envoie.

Depuis le 11 décembre, un devoir peut porter **une heure de début et une heure de fin**,
et non plus seulement une date. Une borne sans heure vaut toute la journée.

> **L'échéance n'est pas bloquante.** Rien n'empêche techniquement un élève de composer
> après l'heure ; l'écran l'invite même à le faire et à le signaler à son instructeur.
> L'heure précise l'attente, elle ne ferme pas l'épreuve.

---

## 4. Deux règles qui gouvernent toute l'application

### Aucune note chiffrée, nulle part
L'élève ne voit **jamais** un nombre tiré de ses notes. Ni moyenne, ni rang, ni la note
de la copie qu'il vient de remettre. Il voit des **paliers** — Point fort, Acquis, à
renforcer — et des **courbes à trois hauteurs**.

C'est une décision de l'école, et elle est tenue jusque dans le transport des données :
le serveur ne renvoie pas la note à l'application. Ce n'est pas un écran qui la cache,
c'est une donnée qui n'arrive pas.

### L'écran ne peut pas être capturé
`FLAG_SECURE` est actif sur toute l'application. Il ferme d'un seul geste :

- la capture d'écran,
- l'enregistrement vidéo,
- le partage d'écran,
- la vignette dans la liste des applications récentes.

**Pourquoi :** un élève qui compose un QCM photographiait son écran pour demander les
réponses à une intelligence artificielle.

**Ce que le drapeau ne fait pas, et qu'il faut savoir avant de s'y fier :** il
n'empêche pas de photographier l'écran **avec un autre appareil**. Aucun réglage
logiciel ne le peut. C'est une mesure de discipline, pas de technique.

La protection est vérifiée **avant chaque compilation** : l'outil de construction refuse
de produire l'APK si elle n'est pas active.

---

## 5. L'onglet « Moi »

- **Mon assiduité** : le compte de ses absences et de ses permissions.
- **Mes absences** : chacune datée, marquée **Justifiée** ou **Non justifiée**.
- **Mes permissions** : chacune avec sa période.
- **Ma fiche** : matricule, téléphone, et les renseignements qui le concernent.

Des faits, sans appréciation.

---

## 6. Connexion

L'élève se connecte avec le compte qui lui a été remis. **Au premier accès, il doit
changer son mot de passe** avant d'atteindre son espace.

L'application n'affiche jamais le détail d'une erreur du serveur : un message clair
remplace le message technique, qui n'apprendrait rien d'utile à l'élève et en dirait
trop à qui chercherait une faille.

---

## 7. Installation

L'application **n'est pas publiée sur le Play Store**. Elle se transmet en fichier APK
et s'installe en autorisant, sur le téléphone, les sources inconnues.

Elle vit **à côté** de l'ERP des cadres, qui porte un identifiant différent
(`ci.ensoa.sig_ensoa`) : les deux peuvent cohabiter sur un même appareil sans se
remplacer.

---

*Document établi le 11 décembre 2026 à partir du code de la version 4.1.4+2007.*
