# SIG ENSOA

ERP de l'École Nationale des Sous-Officiers d'Active. Scolarité, soutien
technique, santé et armement tiennent dans une seule application Flutter,
adossée à une base Supabase unique (schémas `socle`, `scolarite`,
`logistique`).

- Déploiement : [DEPLOIEMENT.md](DEPLOIEMENT.md)
- Base de données et migrations : [supabase/README.md](supabase/README.md)

```bash
flutter analyze && flutter test
```

---

# Journal

## 6 novembre 2026 — le menu se resserre

Quatre chantiers, un même fil : **une seule place par sujet**. L'application
avait grandi par ajouts successifs, et le même objet se retrouvait derrière
deux entrées de menu qui ne disaient pas tout à fait la même chose.

Le regroupement se fait toujours **par permission, jamais par rôle** : une
entrée est masquée pour qui voit déjà la même chose ailleurs, regroupée. Le
super administrateur tient donc la scolarité sous une rubrique à onglets,
tandis que l'instructeur garde ses entrées séparées — sans que personne n'ait
à rouvrir `nav_items.dart` chaque fois qu'un rôle s'ajoute.

### Un seul tableau de bord, derrière le premier bouton (`1f1d29e`)

L'accueil et le tableau de bord se répétaient **et se contredisaient**. Ils se
lisent désormais sur une seule page, et le deuxième bouton du menu disparaît.

Trois défauts corrigés au passage, tous les trois des chiffres faux — ce qui
est pire qu'un chiffre absent :

| Défaut | Ce qu'on voyait |
|---|---|
| Les compteurs d'accueil incluaient les véhicules, armes et munitions **supprimés** | 16/27 au lieu de 12/22 |
| La carte « carburant du jour » cumulait **tout l'historique** | un chiffre qui ne baissait jamais |
| L'icône du fusil | réduite à un trait |

La carte carburant traînait depuis un moment : elle avait été signalée sans
être reprise, faute d'occasion. L'occasion était là.

### La scolarité en une seule rubrique (`071d2ee`)

Élèves et stagiaires, cours, matières et bulletins passent sous une entrée
**Scolarité** à onglets, comme le soutien technique l'était déjà. Les autres
postes gardent leurs entrées de menu.

### La santé en une seule rubrique (`fcbd261`)

Consultations, visites médicales, pharmacie et dépenses passent sous une
entrée **Santé**. Le médecin, lui, garde ses entrées séparées : c'est son
métier entier, pas une rubrique parmi d'autres.

Le cadre à onglets, écrit pour la scolarité, est devenu commun
(`lib/shared/widgets/rubrique_a_onglets.dart`) : deux rubriques qui se
ressemblent et qu'on fait vivre séparément finissent par ne plus se
ressembler.

### Une seule page Tâches, et les tâches quotidiennes (`dc4d8a4`)

Activités, Tâches de l'équipe et Mes tâches se réunissent sous un seul menu.
La page présente ensemble les tâches rattachées à une activité et une
**nouvelle liste quotidienne**, que chacun tient pour soi ou qu'un
administrateur impute à une personne.

Nouvelle table `logistique.tache_quotidienne`
(migration `20261106000000_…_028_taches_quotidiennes.sql`), avec ses
politiques de sécurité par ligne : on tient ses propres tâches, un
administrateur tient celles de tout le monde.

### Les tâches quotidiennes, suite

La table venait d'être créée et **l'API ne la voyait pas** : PostgREST tient
un cache du schéma, qu'une nouvelle table ne suffit pas à rafraîchir. La
migration se termine maintenant par `notify pgrst, 'reload schema'`.

Et surtout — c'est le correctif qui compte — l'échec de lecture **se dit à
l'écran** au lieu d'afficher une liste vide. Une liste vide est une réponse :
« vous n'avez rien à faire aujourd'hui ». Ce n'était pas la réponse. Les
tâches d'activité, qui se chargent à part, ne sont plus privées d'affichage
par cet échec.

### Le soutien technique rendu entier

Le regroupement du matin avait une suite fâcheuse. « Soutien technique »
masque les trois entrées de menu séparées — Garage, Carburant, Armement — et
n'en montrait que les **tableaux de bord**. Le Garage, lui, donnait son espace
complet à onglets. Les deux autres services étaient donc **fermés au
commandant** : il en avait le droit, plus le chemin.

Chacun porte maintenant son espace entier, et chacun ouvre sur son tableau de
bord, comme le Garage :

| Service | Onglets |
|---|---|
| Garage | Tableau de bord · Liste des véhicules · Ordres de mission · Demandes de réparation · Réparations |
| Soutien pétrolier | Tableau de bord · Soute · Dépotage · Ventilation · Répartitions · Distributions |
| Armurerie | Tableau de bord · Armement · Munitions · Équipements |

Le tableau de bord entre aussi dans `/logistique/carburant` et
`/logistique/armement` : les chefs de service y gagnent la même entrée en
matière que le garagiste.

Trois niveaux d'onglets se superposent alors dans l'armurerie — le service, la
rubrique, la sous-rubrique. Chacun a son dessin pour qu'on lise d'un coup
d'œil celui qu'on manœuvre : bandeau-pilule, onglets soulignés, onglets
soulignés plus menus et bleus. L'armement bascule du bandeau-pilule aux
onglets soulignés quand il est emboîté : le niveau le plus haut est déjà pris
par les trois services.

### Le menu dit son nom

Une icône seule se devine ; elle ne se lit pas. L'infobulle, elle, oblige à
s'arrêter dessus et ne paraît jamais au doigt. Dès que la fenêtre dépasse 900
pixels de large, chaque entrée écrit donc son nom à côté de son icône ; en
dessous — téléphone, petite tablette — la barre se referme sur ses icônes et
l'infobulle reprend son office : la place y vaut mieux au contenu.

L'entrée ouverte se peint en pilule foncée, nom en blanc. Elle avait d'abord
disparu : la pilule se dessinait avec `Ink`, dont la décoration va sur la
couche d'encre du `Material` — c'est-à-dire **sous** le fond opaque de la
barre. Texte blanc sur blanc. Elle se peint maintenant sur place, dans un
`Container`, le `Material` transparent ne gardant que l'onde au toucher.

L'entrée `/logistique/taches` s'appelle désormais **Activités** — le nom de ce
qu'on y organise — et remonte juste avant le **Poste de Police**. Elle fermait
la marche, loin de ce à quoi elle sert. Le rail parcourt `elementsNav` dans
l'ordre de déclaration : c'est en déplaçant la déclaration qu'on déplace le
bouton.

### L'application de bureau vide son cache avant d'ouvrir

Deux caches retiennent la PWA sur le poste : celui du moteur web
(`DiskCache`) et celui du service worker (`CacheStorage`). Tant qu'ils
gardent l'ancienne version, un déploiement passe inaperçu — c'est ce qui est
arrivé ce matin, où il a fallu les effacer à la main sur le poste du
commandant.

`windows-pwa/FenetrePrincipale.cs` les efface maintenant au lancement, avant
de charger la page. Deux précautions :

- **la session reste ouverte.** On n'efface que ces deux caches ; les cookies
  et le stockage local — où vit la session Supabase — ne sont pas touchés.
- **hors réseau, on n'efface rien.** Le cache du service worker est alors
  tout ce qui permet encore d'ouvrir l'application. Un appel `HEAD` de deux
  secondes dit si le serveur répond ; s'il ne répond pas, on ouvre sans
  effacer.

Le prix : environ 6 Mo retéléchargés à chaque lancement sur un poste
connecté. Sur le réseau de l'école c'est une seconde ou deux, et cela vaut
mieux qu'une version périmée qu'on ne voit pas.

### Le sport dit la performance, pas seulement la note

La fiche de l'apprenant n'affichait que « 14 / 20 » par séance. Or cette note
est une lecture du barème : elle donne le rang, pas ce qui a été fait. Chaque
séance porte maintenant la performance sous son nom, dans l'unité de son
activité — `12′30″` pour un chrono, `12 rép.` pour une traction. Le calcul
de la note ne change pas.

Séance et performance ne se rejoignent par aucune clé étrangère : toutes deux
pendent du sous-module. `SportRepository.fetchPerformancesApprenant` les
rapproche en deux requêtes, et `performancesParSeance` met en forme —
fonction pure, donc vérifiable sans base (`test/sport_performance_test.dart`).
Une séance dont l'activité a disparu du catalogue est laissée de côté : sans
unité, un nombre nu induirait en erreur.

L'élève voit la même chose sur son propre profil : `MonProfilScreen` réutilise
`ApprenantDetailView`.

## 10 novembre 2026

### L'import porte toute la fiche, et non plus l'état civil seul

Le modèle d'import ne prenait que nom, prénoms, sexe, téléphone, date et lieu
de naissance. La fiche de renseignement de l'école en porte bien davantage, et
l'application sait déjà tout stocker : douze colonnes se sont donc ajoutées à
la suite des précédentes — situation matrimoniale, enfants, père, mère,
e-mail, groupe sanguin, taille, poids, personne à prévenir, lien de parenté,
téléphone à prévenir, diplôme. Elles sont facultatives, et **un fichier écrit
pour l'ancien modèle reste lisible** : il s'arrête simplement plus tôt.

Ce qu'une cellule veut dire se lit dans `import_valeurs.dart`, à part du
dialogue et donc vérifiable (`test/import_apprenants_valeurs_test.dart`). La
règle y est la même partout : devant une valeur qu'on ne comprend pas, on rend
`null` plutôt que de trancher. Une case vide se complète ; une case fausse se
croit. « 1,73 M » et « 173 » donnent tous deux 173 cm — sous trois, la cellule
parle en mètres, personne ne mesure deux centimètres.

`outils/scinder_fiche_renseignement.py` découpe une fiche de promotion en un
classeur par division. Deux pièges s'y sont révélés, propres aux classeurs
écrits par openpyxl et non par Excel : la feuille y est désignée par un chemin
absolu que le lecteur de l'application ne sait pas suivre, et une cellule vide
s'y écrit `<c t="inlineStr" />`, forme sur laquelle il s'arrête net. Le script
corrige les deux. Le dialogue, lui, dit maintenant quoi faire quand un fichier
le déroute — le rouvrir dans Excel et l'y enregistrer à nouveau — au lieu de
rapporter « Null check operator used on a null value ».

### Le NOM avant le prénom

L'apprenant se lisait « ATSE ALEX AMIRAL ABE » : il fallait chercher le
patronyme au bout de trois ou quatre prénoms — la 37e promotion en compte qui
en portent quatre. C'est désormais « ABE ATSE ALEX AMIRAL », le nom d'usage
militaire, celui par lequel on appelle au rapport et par lequel les listes de
l'école sont tenues.

Un seul endroit construisait ce libellé, `Apprenant.nomComplet` : la liste,
les fiches, les feuilles de séance, les bulletins et les listes imprimées en
héritent d'un coup. Le tri des listes imprimées se faisait déjà par nom puis
prénom, et l'initiale de la pastille suit maintenant la même lettre que la
ligne.

`Profil` porte la même règle depuis toujours dans `nomDUsage`, mais son
`nomComplet` — celui que lit l'écran Administration — reste dans l'autre
ordre. À aligner le jour où l'on voudra la même lecture pour les comptes.

### Le grade suit la phase, et la division qui la donne

La Formation Commune de Base se fait des deux côtés de l'école. La règle
écrite le 1er septembre ne regardait que le nom de la phase : « FCB » donnait
« élève sous-officier d'active de première année » à tout le monde, spécialistes
compris. La division tranche désormais, dans l'application comme dans la base
(migration `20261110000000`), et la migration corrige au passage les élèves
déjà enregistrés sous le mauvais grade.

### La scolarité se partage entre deux bureaux

Proposition faite au commandement, et portée dans l'application : la scolarité
n'est pas un bureau mais deux.

- **Instruction** tient la notation — cours, matières, modules, contrôle
  continu, examens, bulletins, et les **résultats** qui s'en déduisent.
- **Ressources humaines** tiennent la personne — situation de prise d'armes,
  statistiques de l'effectif **sans les notes**, consultations, permissions,
  absences.

L'écran de l'effectif portait sept onglets pour tout le monde ; chacun n'y
avait affaire qu'à trois ou quatre. C'est le même écran, le même choix de
portée et la même liste nominative — qui reste aux deux bureaux, car c'est par
elle qu'on ouvre la fiche d'un élève —, mais le jeu d'onglets suit désormais le
bureau où l'on se trouve (`bureaux.dart`). Rien n'est retiré à personne : les
permissions ne bougent pas, seul le rangement change.

Le service **Santé** sort du même mouvement. Ses quatre écrans étaient logés
sous « Scolarité » faute de section à eux, alors qu'ils ne relèvent ni de l'un
ni de l'autre bureau. L'onglet « Consultations médicales » des RH reste la
lecture de ce que le service y a saisi.

La barre de gauche, elle, ne change pas d'allure. On avait essayé d'y écrire le
nom de chaque section au-dessus de ses entrées — `SectionNav` n'existait
jusqu'ici qu'en commentaire, sans rien afficher. Essayé et retiré : les
intertitres hachaient la lecture plus qu'ils n'éclairaient, et une colonne
d'icônes et de noms n'est pas un organigramme. La section reste la vérité de
rangement du menu, et `sectionsVues` permet de la vérifier en test plutôt qu'à
l'œil.

Chemins : `/instruction` (la rubrique groupée de l'administrateur, ex
`/scolarite/rubrique`) et `/ressources-humaines`. `/scolarite/apprenants` ne
bouge pas : il porte les fiches élèves et les contrôles en sous-routes.

### La quatrième division, et les sections

Deux manques relevés le même jour sur l'écran des Ressources humaines
(migration `20261119000000`).

**La Division de Commandement et Logistique.** L'école en compte quatre, le
référentiel n'en portait que trois. Celle-ci ne ressemble pas aux autres :
elle n'instruit personne, et n'a donc ni promotion ni stage — elle regroupe le
personnel de l'école. Ce personnel reçoit la **même fiche** que les élèves,
pour une raison simple : la prise d'armes du matin compte toute l'école,
cadres compris, et une permission, une consultation ou une absence se tiennent
de la même façon pour un adjudant que pour un élève. Plutôt qu'une seconde
table qui redirait la première en moins bien — et qu'il faudrait rebrancher sur
chacun des quatre registres —, le type d'apprenant s'ouvre à `personnel`. Ce
qu'il n'a pas : ni phase, ni promotion, ni section, ni note ; une contrainte
en base l'interdit, pour qu'un import maladroit n'inscrive pas le commandant de
l'école au FCB. L'enregistrement individuel, l'import Excel et la liste
imprimée s'ouvrent à lui sans phase ; les écrans qui créent des phases, des
stages ou des affectations de matières, eux, ne proposent plus cette division.

**Les sections.** Une promotion de deux cents élèves ne se commande pas d'un
bloc. La section s'attache à la **promotion**, pas à la phase : l'élève y
entre à l'incorporation et la garde du FCB jusqu'à sa sortie, tandis que les
phases se succèdent sous lui. C'est la même distinction que celle posée par la
migration 065 — la promotion rattache, la phase situe. L'arbre devient :

```
division
  ├── promotion
  │     ├── phase      (où l'élève se trouve aujourd'hui)
  │     └── section    (avec qui il sert, du premier au dernier jour)
  └── stage
```

La répartition se fait d'un seul écran (« Répartir en sections », sous une
promotion retenue) : les sections à gauche avec leur effectif, les élèves du
bucket regardé à droite, et un « Verser dans… » qui déplace la sélection. Le
volet s'ouvre sur « Sans section », là où est tout le monde le premier jour.
Supprimer une section ne supprime pas ses élèves : ils reviennent sans
section, et le message le dit — sans quoi on n'ose pas.

Une fois la section retenue, elle vaut pour tout l'écran : prise d'armes,
statistiques, consultations, permissions et absences ne portent plus que sur
elle. Comme elle traverse les phases de sa promotion, elle ne se dit pas en
`classe_id` : elle se transmet aux onglets par les élèves qu'elle tient,
nommément (`PorteeNominative`, à côté de `PorteePromotion`). Nulle vaut
« toute la promotion » ; un ensemble vide est une vraie restriction — une
section qu'on vient de créer n'a personne, et l'écran doit le montrer.

Répartir sa promotion est le travail du commandant de promotion et du
commandant de brigade : la RLS leur ouvre les sections de la leur, et d'elle
seule.

### Les fiches importées à moitié, et comment on les complète

Les 203 élèves de la 37e promotion ont été importés à 16 h par la version de
l'application qui ne lisait encore que **sept colonnes** — matricule, nom,
prénoms, sexe, téléphone, date et lieu de naissance. La version qui lit les
douze suivantes (filiation, contact d'urgence, données médicales, diplôme) est
partie en production à 16 h 02 : l'import l'avait précédée de peu. Le tableur
portait tout, l'application n'en a retenu que le début — ce qui se voit à
l'œil sur une fiche, coupée net après « Lieu de naissance ».

Plutôt que de supprimer puis réimporter 203 fiches,
`outils/completer_fiches_depuis_import.py` relit les mêmes classeurs et écrit
le SQL qui complète celles qui sont là. Trois instructions, sans table
temporaire : l'éditeur SQL du tableau de bord Supabase valide chaque
instruction à part, et une table temporaire — même `on commit drop` — ne passe
pas de l'une à l'autre. Les valeurs sont donc écrites en toutes lettres dans
chacune, qui se suffit à elle-même et se relance sans dommage. Le fichier
produit est relu par le parseur de PostgreSQL (`pglast`) avant d'être remis. Il reprend à l'identique les règles de
lecture de `import_valeurs.dart` — même normalisation de la taille, du groupe
sanguin, de la situation matrimoniale — et le SQL produit ne remplit que ce
qui est **vide** : une case corrigée à la main depuis l'import n'est pas
écrasée. Il se borne aux phases visées, et peut être rejoué.

Au passage : la fiche écrivait « Née le » à tout le monde. Elle écrit « Né(e)
le ».

### Les locaux disciplinaires

L'école relevait les absences et les permissions ; elle ne tenait nulle part
les punitions (migration `20261123000000`). Un élève aux arrêts était donc
compté **présent** à la prise d'armes du matin : il manquait aux rangs sans
que rien ne le dise, et le seul moyen de l'expliquer était de l'inscrire en
absence — ce qui confond une faute punie avec une absence constatée.

La rubrique prend place aux Ressources humaines, à côté des Absences. Une
ligne est un séjour : qui, depuis quand, **pour combien de jours**, pour quel
motif, et sur décision de qui. Ce qui la distingue d'une absence tient à ce
dernier point : une punition a une durée décidée d'avance, là où une absence
se constate après coup.

Le premier jour compte — trois jours à partir du lundi s'achèvent le mercredi
—, et la date de sortie prévue se calcule dans la base même, pour qu'une
correction du nombre de jours la corrige aussi. La sortie réelle se marque au
retour : plus tôt si la punition est levée, plus tard s'il faut. Une sortie
qu'on a oublié de noter ne retient personne au-delà du terme — on ne garde pas
un homme aux arrêts par défaut d'écriture —, mais la ligne porte alors
« Sortie à marquer ».

La Situation de Prise d'Armes gagne sa **septième case, « Aux arrêts »**,
placée après l'infirmerie et avant les absents : un puni que le médecin garde
est compté là où il est, et un puni n'est pas introuvable — on sait exactement
où il est.

`classe_id` y est facultatif : le personnel de la Division de Commandement et
Logistique ne suit aucune phase, et un sous-officier de l'école va aux arrêts
comme un élève. Les absences et les permissions l'ont suivie le même jour
(voir ci-dessous).

Punir est un acte de commandement : l'administrateur, le chef de division chez
lui, le commandant de promotion ou de brigade sur ses élèves. Un instructeur
ne met personne aux arrêts, et le médecin non plus — il le voit seulement.

### Le personnel s'absente aussi, et part en permission

Les deux registres les plus anciens — les permissions (migration 007) et les
absences (008) — ont été écrits quand l'école ne tenait que des élèves : la
phase y était **obligatoire**, en base comme dans le code. La Division de
Commandement et Logistique est arrivée depuis, avec 255 militaires qui ne
suivent aucune phase. Résultat : leurs fiches paraissaient dans les deux
onglets, mais le bouton d'enregistrement s'y taisait — et la base aurait de
toute façon refusé l'écriture.

Un adjudant de l'école s'absente comme un élève, et part en permission comme
lui. La migration `20261123010000` rend donc `classe_id` facultatif dans les
deux tables, comme il l'est déjà pour les locaux disciplinaires et pour la
fiche elle-même. La division, elle, reste obligatoire : c'est elle qui borne
la RLS, et les lignes déjà enregistrées gardent toutes leur phase.

Les deux boutons suivent maintenant la même règle que la fiche,
`ouvreUneFiche` : la division suffit au personnel, l'élève exige en plus une
phase ou un stage, et sous « Toutes » les boutons se taisent — faute de savoir
où écrire. Dans la boîte de saisie, l'en-tête annonce « Personnel · DCL » au
lieu d'une classe, et la liste déroulante dit « Militaire » plutôt que
« Élève / Stagiaire ».

Au passage, deux détails de la même famille :

- Sous « Toutes », l'onglet de l'effectif s'intitulait « Élèves/Stagiaires »
  alors que la liste réunit tout l'école, personnel compris. Il dit désormais
  **« Personnels/Élèves/Stagiaires »** — la règle est extraite dans
  `intituleDeLEffectif`, vérifiable sans monter l'écran.
- Le PDF de permission exigeait une classe qu'il n'imprimait jamais : cette
  exigence écartait silencieusement le personnel de l'impression de la
  sélection. Le champ est supprimé.
- La fiche d'un apprenant portait un bouton **« Imprimer le bulletin »**. Il
  faisait double emploi avec l'écran Bulletins, qui tire les bulletins par
  classe, par stage ou par élève avec le choix des contrôles. Le bouton est
  retiré ; rien n'est perdu.

## 25 novembre 2026

### La rubrique Carburant repart de zéro

- Les soutes, les quantités et les mouvements en base venaient des essais de
  recette. Avant d'y porter les données réelles de l'école, on fait table
  rase : `20261124000000_la_rubrique_carburant_repart_de_zero.sql` vide les
  cinq tables et remet les compteurs d'identité à 1.
- **Les deux référentiels restent** : Gasoil/Super, sans quoi aucun dépotage
  n'est possible, et la liste des répartitions, dont « Activités Ordinaires »
  qu'exige le déclencheur de création de soute.

### Les photos s'importent par dossier

- `apprenants.photo_path` et le dépôt `apprenant-photos` existaient depuis la
  migration 004, mais il fallait ouvrir le formulaire entier et traverser ses
  cinq étapes pour poser un visage. Deux cent cinquante-six fiches à ce
  régime-là restent sans photo.
- **Un bouton « Importer les photos »** dans la barre de chaque liste
  d'effectif, et **un bouton sur la fiche** à côté de « Modifier ». Le premier
  prend un dossier entier et rapproche chaque fichier de son militaire par le
  **matricule, le matricule solde, le numéro mécanographique ou le nom
  complet** — espaces, tirets, apostrophes et accents indifférents, et le
  « (1) » de Windows ignoré.
- **Rien n'est posé sans avoir été relu** : l'écran montre fichier par fichier
  à qui il sera rattaché, ce qu'il remplacerait, et pourquoi les autres
  restent de côté. Deux fichiers qui désignent le même homme sont tous deux
  écartés — rien ne dit lequel est le bon.
- La règle est en fonction pure (`import_photos.dart`), éprouvée par
  `test/import_photos_test.dart` : une photo sur la mauvaise fiche ne se voit
  pas.
- Limites annoncées à l'écran : **100 fichiers à la fois**, **3 Mo par
  photo**. Les octets tiennent en mémoire avant le premier envoi, et le dépôt
  de l'école n'est pas sans fond.

### Le dossier de pension, et les décorations

- Deux rubriques que l'école tenait sur le papier. Elles prennent la forme des
  autres registres du bureau : **un onglet** au niveau de la liste et **une
  section** sur la fiche.
- **Le dossier de pension liste des gens, pas des faits** : la question n'est
  pas « qu'est-il arrivé ? » mais « lesquels sont prêts ? ». L'ordre suit donc
  la date de retraite, celui qui part le plus tôt d'abord ; ceux dont la date
  n'est pas connue ferment la liste.
- **Trois états par pièce, pas deux** : présente, manquante, non vérifiée.
  Confondre les deux dernières, c'est accuser un bureau d'un manquement là où
  il n'y a qu'un travail non commencé.
- **Les décorations sont un registre d'attributions** : la même décoration
  peut revenir à deux dates, avec la référence du décret ou de l'arrêté.
- **Les deux catalogues sont livrés vides**, et c'est voulu : les pièces
  qu'exige la DORH et les décorations en usage à l'école ne sont pas de notre
  ressort. Un dossier déclaré complet parce qu'il contient les pièces qu'on
  avait supposées serait pire qu'un dossier non vérifié. L'administrateur les
  saisit depuis l'écran.
- `20261125000000_dossier_pension_et_decorations.sql` : quatre tables, vingt
  politiques, et **pas de `division_id` dénormalisée** contrairement aux
  autres registres — il n'y a pas ici de fait daté mais un état courant, et un
  militaire muté emporterait sinon un dossier que son nouveau chef ne verrait
  pas.

### L'état nominatif DORH relu, et ce qu'il révèle

- Le classeur du 15 mai 2026 porte **256 personnes**, mais la synthèse ne
  compte que **255** par position : la ligne « ETANT A DISPOSITION » manque à
  son tableau.
- **Ce n'est pas `POSITION` qui sépare le reversé du mis à disposition, c'est
  `UNITES`** : ENSOA sur 255 lignes, AFA sur une seule — le reversé, qui
  travaille ici et relève d'ailleurs. Les 7 « MIS A DISPOSITION » ont tous
  `UNITES` = ENSOA : de l'école, envoyés dehors.
- **L'import déclare cette colonne « non reprise »** et la base n'a pas de
  colonne pour elle : les 256 fiches sont entrées comme si toutes relevaient
  de l'ENSOA. Le reversé est aujourd'hui indistinguable — à corriger avant de
  pouvoir gérer les changements de statut.

### Un compte RH borné à la DCL

- L'école demandait « un utilisateur RH pour gérer que la DCL ». Vérification
  faite, **la base le bornait déjà** : `divisions_select` ne rend à un
  commandant que sa division, `apprenants_select_division_staff` que son
  effectif, et les deux registres nés ce matin que les dossiers de sa
  division par `releve_de_ma_division`. Ni vue ni fonction `security definer`
  d'agrégat n'existe dans la scolarité — aucun chemin de traverse.
- Ce qui manquait était la colonne de gauche : elle offrait au commandant de
  la DCL « Élèves & Stagiaires », « Cours » et « Matières », **trois écrans que
  sa division ne peut pas remplir** — `divisionsDuBureau` écarte déjà la DCL
  du bureau Instruction. La section Instruction ne paraît donc plus pour qui
  commande une division qui n'instruit personne.
- **Le doute ne retranche rien** : tant que la liste des divisions n'est pas
  lue, ou si le compte n'est rattaché à aucune, la colonne reste entière. Le
  menu se trompe du côté de l'ouverture, le serveur du côté du refus — ce
  n'est pas la barre qui protège.
- **Aucun rôle nouveau, aucune politique nouvelle.** Le compte s'ouvre au
  poste « Commandant de division » avec la DCL pour division : les
  soixante-dix-neuf règles d'accès qui nomment `chef_division` valent pour
  lui sans être réécrites. Seul son nom à l'écran change — le dialogue
  d'ouverture propose alors le titre **« Chef du bureau RH »**, et dit à
  l'administrateur ce que ce compte verra.

### La fiche montre enfin l'état nominatif

- Un lieutenant-colonel ouvrait sa fiche et n'y lisait que son type et son
  grade : la carte « Carrière » tenait deux lignes, et le reste de la page
  était vide. Pourtant **tout était déjà là** — la base porte les colonnes de
  l'état nominatif depuis la migration `20261119010000`, le modèle Dart les
  lit, et l'import les remplit. Seule la fiche ne les affichait pas.
- Quatre cartes neuves, et trois rubriques ajoutées aux anciennes :
  **Affectation** (unité, position statutaire, service, emploi tenu),
  **Carrière militaire** (numéro mécanographique, début de service,
  nomination au grade, départ à la retraite), **Formation militaire**
  (diplôme, date d'obtention, domaine de spécialité) et **Solde et régie**
  (matricule solde, régie DORH, régie solde). « Carrière » dit désormais la
  catégorie et le code grade, « Formation civile » le diplôme civil, et
  « Observations » ne paraît que lorsque la colonne OBS porte quelque chose.
- **Ces rubriques ne s'imposent pas à tout le monde.** `aUnEtatNominatif` les
  ouvre au personnel de l'école — chez qui un champ vide est une information,
  puisqu'il dit ce que la DORH n'a pas transmis — et à toute fiche dont une
  seule rubrique est renseignée. La fiche d'un élève fraîchement incorporé ne
  s'alourdit donc pas de quinze lignes de tirets.
- **L'âge se recalcule, il ne se range pas.** La colonne AGE du classeur n'est
  pas reprise en base : `ageEnAnnees` la recalcule à l'ouverture, sans quoi un
  âge lu en mai serait encore affiché en novembre. Il se lit à côté de la date
  de naissance.
- Les colonnes N° et DUREE EN UNITE restent de côté : la première numérote le
  classeur, la seconde se déduirait d'une date d'arrivée à l'école que l'état
  ne porte pas.

### Le poste « Division de Commandement et Logistique »

- L'école voulait ce poste dans la liste « Ouvrir un compte ». Il y est — et
  il **ne crée aucun droit nouveau** : il pose exactement les rôles d'un
  commandant de division, `chef_division` et rien côté soutien technique. Les
  soixante-dix-neuf règles d'accès qui nomment ce rôle valent pour lui sans
  être réécrites, et **la fonction serveur n'a pas à être redéployée** : elle
  reçoit `chef_division`, le seul nom qu'elle connaisse (`Poste.nomServeur`).
- Deux postes partagent donc le couple (chef de division, aucun rôle
  logistique). **C'est la division qui les sépare, pas les droits** :
  `posteDepuisRoles` prend un indice `divisionInstruit`, et traite ce cas
  avant sa boucle plutôt que de s'en remettre à l'ordre de la table — un jour
  quelqu'un la réordonnera.
- **Le doute rend le poste ordinaire.** Tant que la liste des divisions n'est
  pas lue, ou si le compte n'est rattaché à aucune, c'est « Commandant de
  division » qui paraît. Mieux vaut un libellé banal qu'un poste inventé.
- À l'ouverture du compte, **la division ne se choisit pas** : il n'y en a
  qu'une, `divisionDeCommandement` la retrouve par son code, et elle
  s'affiche sans pouvoir être changée. Si elle manque en base, le compte n'est
  pas ouvert — un commandant de division sans division ne voit rien. À la
  modification, seul celui des deux postes qui correspond à la division du
  compte est proposé : cette fenêtre ne déplace pas un compte d'une division
  à l'autre.
- Les comptes se rangent désormais sous leur propre cellule, « Division de
  Commandement et Logistique ».

### Scolarité d'un côté, Ressources humaines de l'autre

- L'ancienne entrée « Ressources humaines » tenait tout l'effectif de l'école
  sous un même filtre : trois divisions qui instruisent, et la Division de
  Commandement et Logistique qui n'instruit personne. Il fallait chaque fois
  se rappeler laquelle était laquelle. **Ce sont deux métiers ; ils ont
  maintenant deux entrées.**
  - **Scolarité** (`/scolarite`) — les élèves et les stagiaires, les trois
    divisions qui forment.
  - **Ressources humaines** (`/ressources-humaines`) — le personnel de
    l'école, et lui seul.
- Le bureau passe donc de deux à trois : `Bureau.instruction`,
  `Bureau.scolarite`, `Bureau.personnel`. Les deux derniers **montrent le même
  écran et les mêmes onglets** — prise d'armes, effectif, consultations,
  permissions, absences, locaux disciplinaires, dossier de pension,
  décorations. Seul l'effectif change, et `divisionsDuBureau` le dit en une
  ligne : la DCL est tout ce que les RH proposent, et la seule que les deux
  autres écartent.
- Le filtre n'est plus la seule barrière : **sous « Toutes » aussi**, chaque
  bureau ne retient que son monde. Les ressources humaines ne montrent que du
  personnel, la scolarité que ceux qui se forment.
- La colonne de gauche suit la même règle, dans les deux sens. Celui qui
  commande la DCL perd l'instruction **et** la scolarité ; celui qui commande
  une division qui instruit perd les ressources humaines — le personnel de
  l'école n'est pas le sien, et la RLS le lui refuserait. **Le doute ne
  retranche toujours rien** : tant qu'on ne sait pas, la colonne reste
  entière.
- Les sections de menu passent de quatre à cinq (`SectionNav.scolarite` et
  `SectionNav.personnel`). Elles ne s'écrivent nulle part dans la barre —
  elles restent la vérité de rangement, vérifiée par les tests plutôt qu'à
  l'œil.

### État à la fin de la journée

- `flutter analyze` : aucun avertissement
- **341 tests** passent, dont `test/fiche_etat_nominatif_test.dart` et
  `test/poste_dcl_test.dart`
- **283 tests** passaient auparavant, dont `test/import_photos_test.dart`,
  `test/pension_decorations_test.dart` et `test/cloisonnement_rh_test.dart`
- **232 tests** passaient la veille, dont
  `test/locaux_disciplinaires_test.dart` et
  `test/personnel_absences_permissions_test.dart`
- **177 tests** passaient auparavant, dont `test/bureaux_scolarite_test.dart`,
  né du découpage en bureaux
- **147 tests** passaient dans la journée, dont cinq fichiers nés aujourd'hui :
  `test/tableau_de_bord_test.dart`, `test/taches_test.dart`,
  `test/soutien_technique_onglets_test.dart`, `test/menu_libelles_test.dart`
  et `test/sport_performance_test.dart`
- Les captures de la fiche se prennent avec `outils/captures_fiche_test.dart`,
  qui dessine les écrans réels sous le harnais de test
- **Poussé sur `migration-pwa`** : GitHub Actions reconstruit la PWA et la
  publie sur Cloudflare Pages ; les appareils installés prennent la nouvelle
  version à leur prochain lancement (voir [DEPLOIEMENT.md](DEPLOIEMENT.md))
