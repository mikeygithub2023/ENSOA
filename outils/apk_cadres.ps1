# Construit l'APK de **SIG ENSOA**, l'application de l'encadrement.
#
#   .\outils\apk_cadres.ps1
#
# CE SCRIPT EXISTE PARCE QUE `flutter build apk` NU NE MARCHE PLUS. Depuis que
# le projet porte deux déclinaisons — `cadre` et `eleve` —, Gradle exige d'en
# nommer une à chaque construction, et la commande sans `--flavor` échoue avec
# un message qui n'explique pas pourquoi. C'est le prix d'avoir deux
# applications sur un seul code ; voir `android/app/build.gradle.kts`.
#
# Pour l'application des élèves, c'est `outils\apk_eleves.ps1`, et surtout pas
# ce script-ci : les deux produisent des fichiers différents, qui portent des
# identifiants différents et ne s'écrasent pas.
#
# CE QU'IL FAUT SAVOIR AVANT DE DISTRIBUER CELUI-CI :
#
#  - **Il remplace l'application déjà installée** sur les tablettes et
#    téléphones de l'école : même identifiant `ci.ensoa.sig_ensoa`, même clé
#    de signature. La mise à jour se fait sans désinstaller, et la session
#    reste ouverte.
#  - **Il ne se met pas à jour tout seul.** La PWA s'actualise au
#    rechargement ; un APK se redistribue à la main. Un correctif urgent
#    n'atteindra pas un cadre qui n'a pas réinstallé. Si l'école n'a pas
#    besoin du mode hors-ligne, la PWA reste le meilleur choix pour eux.
#  - **Les captures d'écran y restent ouvertes**, volontairement : un cadre
#    doit pouvoir photographier une anomalie pour la signaler. C'est la
#    déclinaison des élèves qui les ferme. Pour retourner cette décision,
#    passez `ecran_protege` à `true` dans la déclinaison `cadre` de
#    `build.gradle.kts` — et sachez que cela retirera aussi ce moyen de
#    signalement.

$ErrorActionPreference = 'Stop'
$racine = Split-Path -Parent $PSScriptRoot
Set-Location $racine

# -- Garde 1 : le numéro de version ------------------------------------------
#
# Android refuse d'installer un numéro inférieur à celui déjà posé, et c'est
# le piège de ce projet : les APK construits en novembre 2026 l'étaient avec
# `--split-per-abi`, qui AJOUTE 1000 x l'index de l'architecture au numéro de
# base (arm32 = 1, arm64 = 2, x86_64 = 4). Un téléphone de l'école porte donc
# versionCode 2001 — base 1, arm64 — et non 1. Un APK « 4 » y serait refusé
# comme une rétrogradation, avec un message qui n'explique rien.
#
# Le plancher est donc 2002 : au-dessus du plus haut numéro posé sur le
# terrain. Relevé sur un Pixel 7 Pro le 30/11/2026.
#
# Cette garde ne concerne QUE les cadres. L'application des élèves est neuve :
# aucun numéro n'est encore posé pour `ci.ensoa.espace_eleve`.
$PLANCHER = 2002
$version = (Select-String -Path 'pubspec.yaml' -Pattern '^version:\s*(.+)$').Matches[0].Groups[1].Value.Trim()
$numero = [int]($version -split '\+')[1]
if ($numero -lt $PLANCHER) {
    Write-Host ''
    Write-Host "REFUS : pubspec.yaml porte le numero de version $numero." -ForegroundColor Red
    Write-Host "Les telephones de l'ecole portent deja versionCode 2001"
    Write-Host "(construit en --split-per-abi : 1000 x 2 pour arm64, + 1)."
    Write-Host "Android refuserait $numero comme une retrogradation."
    Write-Host "Montez le numero de build a $PLANCHER ou plus."
    exit 1
}
Write-Host "Version $version — au-dessus des $PLANCHER poses sur le terrain." -ForegroundColor Green

# -- Garde 2 : la déclinaison « cadre » porte bien l'identifiant historique ---
#
# Changer cet identifiant ferait de la mise à jour une nouvelle installation :
# l'ancienne application resterait sur l'appareil, inaccessible, et il
# faudrait se reconnecter sur la nouvelle. On vérifie donc qu'il n'a pas
# bougé.
$gradle = Get-Content 'android\app\build.gradle.kts' -Raw
$bloc = [regex]::Match(
    $gradle,
    'create\("cadre"\)\s*\{(?<corps>(?:[^{}]|\{[^{}]*\})*)\}'
)
if (-not $bloc.Success) {
    Write-Host ''
    Write-Host 'REFUS : la declinaison "cadre" est introuvable dans build.gradle.kts.' -ForegroundColor Red
    exit 1
}
if ($bloc.Groups['corps'].Value -notmatch 'applicationId\s*=\s*"ci\.ensoa\.sig_ensoa"') {
    Write-Host ''
    Write-Host 'REFUS : la declinaison "cadre" ne porte plus ci.ensoa.sig_ensoa.' -ForegroundColor Red
    Write-Host "Les appareils de l'ecole ne verraient pas cet APK comme une"
    Write-Host "mise a jour, mais comme une seconde application."
    exit 1
}
Write-Host 'Declinaison "cadre" : identifiant historique intact.' -ForegroundColor Green

# -- La compilation -----------------------------------------------------------
Write-Host ''
Write-Host 'Compilation...' -ForegroundColor Cyan
# ⚠ `$ErrorActionPreference = 'Stop'` FAIT ECHOUER LA COMPILATION SUR UN
# SIMPLE AVERTISSEMENT. Gradle ecrit sur la sortie d'erreur un avis sans
# gravite (« Your app uses the following plugins that apply Kotlin Gradle
# Plugin ») ; PowerShell 5.1 emballe chaque ligne de stderr d'un programme
# natif dans un ErrorRecord, et avec 'Stop' le script s'arrete la, APK
# construit ou non. Releve le 10/12/2026 : le script refusait d'aller au
# bout alors que la compilation avait reussi.
#
# On rend donc la main au temps de l'appel, et on juge sur le CODE DE
# RETOUR, seul signe fiable.
$avant = $ErrorActionPreference
$ErrorActionPreference = 'Continue'
flutter build apk --release --flavor cadre -t lib/main.dart
$code = $LASTEXITCODE
$ErrorActionPreference = $avant
if ($code -ne 0) { exit $code }

$apk = 'build\app\outputs\flutter-apk\app-cadre-release.apk'
if (-not (Test-Path $apk)) {
    Write-Host "REFUS : l'APK attendu est absent : $apk" -ForegroundColor Red
    Write-Host "Listez build\app\outputs\flutter-apk\ pour voir ce qui a ete produit."
    exit 1
}

# -- Garde 3 : l'identifiant, lu sur l'APK et non sur la source ---------------
$aapt = Get-ChildItem "$env:LOCALAPPDATA\Android\Sdk\build-tools" -Filter 'aapt2.exe' -Recurse -ErrorAction SilentlyContinue |
    Sort-Object FullName -Descending | Select-Object -First 1
if ($aapt) {
    $badging = & $aapt.FullName dump badging $apk
    $paquet = ($badging | Select-String -Pattern "package: name='([^']+)'").Matches[0].Groups[1].Value
    if ($paquet -ne 'ci.ensoa.sig_ensoa') {
        Write-Host ''
        Write-Host "REFUS : l'APK porte l'identifiant $paquet." -ForegroundColor Red
        Write-Host "Attendu : ci.ensoa.sig_ensoa."
        exit 1
    }
    Write-Host "Identifiant verifie sur l'APK : $paquet" -ForegroundColor Green
} else {
    Write-Host "aapt2 introuvable : l'identifiant n'a pas pu etre verifie sur" -ForegroundColor Yellow
    Write-Host "l'APK lui-meme. Les gardes sur la source sont passees." -ForegroundColor Yellow
}

$date = Get-Date -Format 'dd-MM-yyyy'
$sortie = "build\app\outputs\flutter-apk\SIG-ENSOA-cadres-$date.apk"
Copy-Item $apk $sortie -Force

Write-Host ''
Write-Host "APK pret : $sortie" -ForegroundColor Green
Write-Host ("Taille : {0:N1} Mo" -f ((Get-Item $sortie).Length / 1MB))
Write-Host ''
Write-Host "Il remplace l'application deja installee sur les appareils de"
Write-Host "l'ecole, sans desinstallation et sans perte de session."
