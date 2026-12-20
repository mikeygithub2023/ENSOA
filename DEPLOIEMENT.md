# Déploiement de la PWA — SIG ENSOA

L'application est désormais une **PWA** (Progressive Web App) : une page web
installable qui se met à jour toute seule. Plus d'APK ni d'EXE à redistribuer.

## 1. Construire la version web

```bash
flutter build web --release
```

Le résultat est dans `build/web/`. C'est **tout le contenu de ce dossier** qui
est publié chez l'hébergeur.

> Déploiement à la racine d'un domaine (le cas d'un hébergeur statique dédié) :
> la commande ci-dessus suffit. Pour un sous-dossier (`exemple.com/ensoa/`),
> construire avec `flutter build web --release --base-href /ensoa/`.

## 2. Publier chez un hébergeur statique gratuit

Trois choix équivalents, tous en HTTPS (obligatoire pour une PWA) :

### Cloudflare Pages (recommandé)
1. Créer un compte sur [pages.cloudflare.com](https://pages.cloudflare.com).
2. « Upload assets » → glisser le dossier `build/web`, ou connecter le dépôt
   Git avec la commande de build `flutter build web --release` et le dossier de
   sortie `build/web`.
3. L'URL `https://sig-ensoa.pages.dev` (ou un domaine propre) est prête.

### Netlify
- Glisser `build/web` sur [app.netlify.com/drop](https://app.netlify.com/drop),
  ou `netlify deploy --prod --dir build/web` avec la CLI.
- Le fichier `web/_redirects` (déjà présent, copié dans `build/web`) gère le
  repli SPA.

### Vercel
- `vercel --prod` en pointant le dossier `build/web`.
- Ajouter un `vercel.json` avec une règle de réécriture vers `/index.html` si
  l'on passe un jour aux URL « propres » (actuellement inutile : routage par
  hash `#`).

## 3. Installer l'application (côté utilisateur)

- **Android / tablette** : ouvrir l'URL dans Chrome → menu ⋮ → « Installer
  l'application » (ou « Ajouter à l'écran d'accueil » selon la version de
  Chrome). L'icône de l'ENSOA apparaît comme une vraie appli, en paysage et
  sans barre d'adresse — `web/manifest.json` l'impose. **C'est la voie la plus
  simple pour équiper une tablette**, et elle ne demande aucun fichier à
  transporter. Quand le Chrome de l'appareil ne propose pas l'installation, ou
  qu'il faut remettre un fichier en main propre, l'APK `SIG ENSOA` ci-dessous
  fait la même chose.
- **Windows / poste de travail** : ouvrir l'URL dans Edge ou Chrome → icône
  d'installation dans la barre d'adresse (ou menu → « Installer SIG ENSOA »).
  L'appli s'ouvre dans sa propre fenêtre, sans barre de navigateur.

### Les deux installables Android, et ce qui les sépare

Il y en a deux, et **ils ne sont pas de la même nature**. Confondre les deux
coûte soit une mise à jour qui n'arrive jamais, soit une protection qui ne
protège rien.

| | **SIG ENSOA** (cadres) | **Espace Élève** |
|---|---|---|
| Nature | coquille TWA : elle **charge** la PWA | APK Flutter : il **contient** l'application |
| Taille | ~3 Mo | ~58 Mo |
| Identifiant | `ci.ensoa.sig_ensoa` | `ci.ensoa.espace_eleve` |
| Mise à jour | **seule**, à chaque déploiement | à la main, appareil par appareil |
| Hors ligne | non : rien à démarrer sans réseau | oui |
| Exige Chrome | oui, il prête son moteur | non |
| Captures d'écran | ouvertes (signaler une anomalie) | **fermées** (`FLAG_SECURE`) |
| Construire | `.\outils\apk_cadres.ps1` | `.\outils\apk_eleves.ps1` |

Les deux portent la **même clé de signature**, `~/.android/debug.keystore`.
La perdre, c'est ne plus pouvoir mettre à jour un appareil sans le
désinstaller d'abord — et désinstaller efface la session. **Sauvegardez-la.**

#### SIG ENSOA : un APK qui se comporte comme la PWA

```powershell
.\outils\apk_cadres.ps1
```

`android-twa/` est une « Trusted Web Activity » : une coquille qui ouvre
`https://sig-ensoa.pages.dev` en plein écran, en paysage, sans barre
d'adresse, sous l'icône et le nom de l'école. Pour le cadre c'est une
application ; pour le serveur c'est la PWA. C'est le pendant Android de
`windows-pwa/`, décrit plus bas.

D'où sa qualité principale : **il n'est jamais à redistribuer.** Un correctif
mis en ligne arrive seul sur les appareils déjà équipés.

⚠ **CE QUI FAIT TENIR LE PLEIN ÉCRAN, ET RIEN D'AUTRE :**
`web/.well-known/assetlinks.json`, qui porte l'empreinte SHA-256 de la clé de
signature. Si le site ne la déclare pas, Chrome ouvre la coquille en onglet
ordinaire, barre d'adresse comprise — l'échec le plus difficile à
diagnostiquer du projet, parce que **rien n'échoue**. `apk_cadres.ps1` compare
les deux avant de construire et refuse si elles divergent. Et un 200 sur
`/.well-known/assetlinks.json` ne prouve pas que le fichier existe : le repli
SPA de Cloudflare rend `index.html` pour tout chemin inconnu. Vérifiez le
`Content-Type`.

Il s'installe **par-dessus** l'ancienne application Flutter des cadres — même
identifiant, même clé — sans désinstallation. La session ouverte sera perdue :
elle vivait dans l'application Flutter, la coquille lit celle de Chrome. Le
cadre se reconnecte une fois, et une seule.

Le `versionCode` doit **monter à chaque construction**, et partir au-dessus de
2002 : les APK Flutter de novembre 2026 ont été construits avec
`--split-per-abi`, qui ajoute 1000 × l'index de l'architecture, si bien qu'un
appareil de l'école porte déjà 2001. La coquille part donc de 3001.

#### Espace Élève : le seul APK qui contienne l'application

```powershell
.\outils\apk_eleves.ps1
```

Sa raison d'être tient en un mot : **`FLAG_SECURE`**, qui ferme la capture
d'écran pendant qu'un élève compose un QCM. Ni une PWA ni une coquille TWA ne
peut le porter — le contenu y est dessiné par le navigateur, dans une fenêtre
que ce drapeau n'atteint pas. C'est le seul cas où le coût d'un APK (se
redistribuer à la main, téléphone par téléphone) se justifie.

### Sur les postes Windows : l'application de bureau

Un poste Windows peut installer la PWA directement depuis Edge ou Chrome, et
c'est le plus simple. `windows-pwa/` reste une solution de rechange pour un
poste où cette installation n'est pas souhaitée : une petite application
(C#, .NET Framework 4.8 livré avec Windows) qui ouvre la PWA dans sa propre
fenêtre, avec le moteur d'Edge (WebView2) — sans barre d'adresse. Quand le
serveur ne répond pas et que l'application n'est pas encore en cache, elle
affiche un écran ENSOA « Connexion impossible » avec « Réessayer ».

```powershell
.\outils\installateur_bureau.ps1
```

produit `build\installateur\SIG-ENSOA-<version>-bureau.exe` (environ 2 Mo).
Il reprend l'identifiant de l'ancien installateur Flutter : sur un poste qui
l'avait, il le remplace et efface ses fichiers. Il n'est pas à redistribuer à
chaque version : il ne contient pas l'application, il l'ouvre — les mises à
jour passent par la PWA.

## 4. Mettre à jour

C'est là tout l'intérêt du changement :

1. Modifier le code.
2. `flutter build web --release`.
3. Republier `build/web` (re-glisser, ou `git push` si le dépôt est connecté).

Au prochain lancement, chaque appareil télécharge la nouvelle version en
arrière-plan et l'applique **sans réinstallation**. Le service worker
(`flutter_service_worker.js`, enregistré depuis `index.html`) détecte le
changement grâce à l'empreinte des fichiers.

## Limites de cette étape (niveau A)

- **Connexion requise** : l'application se charge hors-ligne, mais les données
  (Supabase) exigent Internet. La consultation et la saisie hors-ligne
  (niveaux B et C) restent à faire.
- **Biométrie** : masquée sur web (navigateur sans équivalent). Connexion par
  matricule + mot de passe.
- **Notifications poussées** : désarmées sur web. Le push navigateur
  demanderait un service worker dédié et une clé VAPID — à traiter plus tard.
- **Appareil photo** (inscription) : le bouton « prendre une photo » est
  remplacé par le choix de fichier, qui ouvre la caméra là où le navigateur le
  permet.
