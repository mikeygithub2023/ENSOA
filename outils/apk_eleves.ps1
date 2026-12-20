# Construit l'APK de l'application **Espace Élève**.
#
#   .\outils\apk_eleves.ps1
#
# C'est une APPLICATION À PART, et non l'ERP remis aux élèves. Elle porte son
# propre identifiant — `ci.ensoa.espace_eleve`, là où l'ancienne application
# des cadres porte `ci.ensoa.sig_ensoa` —, donc elle s'installe à côté d'elle
# sans l'écraser, avec son nom et son icône au fond bleu marine.
#
# C'EST LE SEUL APK QUI CONTIENNE L'APPLICATION. La declinaison Flutter
# `cadre` a ete retiree le 10/12/2026. Les cadres ont un installable, mais
# d'une autre nature : `outils\apk_cadres.ps1` construit une coquille TWA
# qui CHARGE la PWA au lieu de l'embarquer. Elle ne peut donc pas porter
# FLAG_SECURE, et c'est pourquoi ce script-ci existe encore.
#
# Ce qu'elle contient : la connexion, le changement du mot de passe
# provisoire, puis les cinq rubriques de l'élève — Accueil (son tableau de
# bord : ce qu'il a à faire, ses statistiques), Cours, Exercices, Devoirs et
# Moi (son assiduité, sa fiche). Rien d'autre. Les écrans de cadre ne sont pas
# cachés, ils sont absents du binaire, parce que `lib/main_eleve.dart` ne mène
# à aucun d'eux.
#
# Ce qu'elle apporte que la PWA ne peut pas apporter, et sa raison d'être :
#
#   **FLAG_SECURE**, qui ferme la capture d'écran, l'enregistrement vidéo, le
#   partage d'écran et la vignette des applications récentes. Il ne fonctionne
#   que dans un APK Flutter natif. La PWA ouverte dans Chrome ne peut pas le
#   porter : le contenu y est dessiné par le navigateur, dans une fenêtre que
#   ce drapeau n'atteint pas. C'est la seule raison pour laquelle cette APK
#   existe encore, alors que tablettes et postes sont passés à la PWA.
#
# Ce que l'APK coûte en échange, et qu'il faut peser avant de le distribuer :
# **il ne se met plus à jour tout seul.** La PWA s'actualise au rechargement ;
# un APK se redistribue à la main, téléphone par téléphone. Un correctif
# urgent n'atteindra pas un élève qui n'a pas réinstallé.
#
# Et ce qu'il n'empêchera jamais : qu'on photographie l'écran avec un second
# téléphone. Aucun réglage logiciel ne le peut. C'est une mesure de
# discipline, pas de technique.
#
# Le script REFUSE de construire, ou de livrer, si l'une des quatre gardes
# tombe — livrer un APK qui ne protège rien serait pire que n'en livrer aucun.

$ErrorActionPreference = 'Stop'
$racine = Split-Path -Parent $PSScriptRoot
Set-Location $racine

# -- Garde 1 : la cloison entre les deux applications -------------------------
#
# Elle passe avant tout le reste, et pour une raison précise : c'est la seule
# qui puisse échouer à cause d'une ligne ajoutée ailleurs dans le dépôt, par
# quelqu'un qui ne pensait pas à l'application des élèves. Un import de trop
# dans un fichier partagé ferait entrer tout un pan de l'ERP dans leur APK,
# sans qu'aucune erreur ne paraisse.
Write-Host ''
Write-Host 'Verification de la cloison entre les deux applications...' -ForegroundColor Cyan
flutter test test/cloison_eleve_test.dart
if ($LASTEXITCODE -ne 0) {
    Write-Host ''
    Write-Host "REFUS : la cloison entre les deux applications a cede." -ForegroundColor Red
    Write-Host "L'APK des eleves embarquerait des ecrans de cadre."
    Write-Host "Lisez le message de l'epreuve ci-dessus : il nomme les fichiers."
    exit 1
}

# -- Garde 2 : FLAG_SECURE, dans la source ------------------------------------
#
# Deux choses à vérifier, et pas une : l'appel dans MainActivity.kt, et le
# booléen de la déclinaison `eleve` dans build.gradle.kts. L'appel est
# désormais CONDITIONNEL — il suit `R.bool.ecran_protege` —, donc sa seule
# présence ne prouve plus rien. C'est le piège de cette version du script par
# rapport à la précédente.
$activite = 'android\app\src\main\kotlin\ci\ensoa\sig_ensoa\MainActivity.kt'
$source = Get-Content $activite -Raw

# On cherche l'appel vivant, pas la chaîne « FLAG_SECURE » : elle figure aussi
# dans le commentaire qui l'explique, et passerait toujours.
if ($source -notmatch '(?m)^\s*window\.setFlags\(') {
    Write-Host ''
    Write-Host 'REFUS : FLAG_SECURE est commente dans MainActivity.kt.' -ForegroundColor Red
    Write-Host "L'APK construit laisserait les eleves capturer leur devoir."
    Write-Host 'De-commentez window.setFlags(...) puis relancez.'
    exit 1
}
if ($source -notmatch 'R\.bool\.ecran_protege') {
    Write-Host ''
    Write-Host "REFUS : MainActivity.kt ne lit plus R.bool.ecran_protege." -ForegroundColor Red
    Write-Host "La protection ne suit plus la declinaison : les deux"
    Write-Host "applications auraient le meme comportement, et ce script ne"
    Write-Host "peut plus garantir laquelle protege."
    exit 1
}
Write-Host 'FLAG_SECURE actif et conditionne par la declinaison.' -ForegroundColor Green

# -- Garde 3 : la declinaison « eleve » ---------------------------------------
#
# On lit les RESSOURCES de la declinaison, et non build.gradle.kts : depuis
# AGP 9, `resValue(...)` est desactive par defaut, et le nom comme la
# protection de l'ecran sont declares dans des fichiers de ressources.
#
# C'est le fichier de la declinaison `eleve` qu'on ouvre, et lui seul : un
# `ecran_protege` trouve ailleurs dans le projet ne prouverait rien sur ce qui
# finit dans CET APK.
$declinaison = 'android\app\src\eleve\res\values\declinaison.xml'
if (-not (Test-Path $declinaison)) {
    Write-Host ''
    Write-Host "REFUS : les ressources de la declinaison eleve sont absentes :" -ForegroundColor Red
    Write-Host "  $declinaison"
    Write-Host "Sans elles, la construction echouerait sur app_label introuvable."
    exit 1
}
$ressources = Get-Content $declinaison -Raw
if ($ressources -notmatch '(?s)<bool\s+name="ecran_protege"\s*>\s*true\s*</bool>') {
    Write-Host ''
    Write-Host 'REFUS : la declinaison eleve ne met pas ecran_protege a true.' -ForegroundColor Red
    Write-Host "Les eleves pourraient capturer leur devoir."
    Write-Host "Corrigez $declinaison puis relancez."
    exit 1
}

$gradle = Get-Content 'android\app\build.gradle.kts' -Raw
$bloc = [regex]::Match(
    $gradle,
    'create\("eleve"\)\s*\{(?<corps>(?:[^{}]|\{[^{}]*\})*)\}'
)
if (-not $bloc.Success) {
    Write-Host ''
    Write-Host 'REFUS : la declinaison "eleve" est introuvable dans build.gradle.kts.' -ForegroundColor Red
    exit 1
}
if ($bloc.Groups['corps'].Value -notmatch 'applicationId\s*=\s*"ci\.ensoa\.espace_eleve"') {
    Write-Host ''
    Write-Host 'REFUS : la declinaison "eleve" ne porte pas ci.ensoa.espace_eleve.' -ForegroundColor Red
    Write-Host "L'APK s'installerait par-dessus l'application des cadres."
    exit 1
}
Write-Host 'Declinaison "eleve" : identifiant propre, ecran protege.' -ForegroundColor Green

# -- La compilation -----------------------------------------------------------
#
# `--flavor eleve` et `-t lib/main_eleve.dart` sont tous les deux
# indispensables, et pour des raisons différentes : la déclinaison donne
# l'identifiant, le nom, l'icône et FLAG_SECURE ; le point d'entrée décide de
# ce qui entre dans le binaire. L'un sans l'autre donne une application
# fausse, et qui démarre quand même — avec le menu complet des cadres sous
# l'icône de l'élève, ou l'inverse.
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
flutter build apk --release --flavor eleve -t lib/main_eleve.dart
$code = $LASTEXITCODE
$ErrorActionPreference = $avant
if ($code -ne 0) { exit $code }

$apk = 'build\app\outputs\flutter-apk\app-eleve-release.apk'
if (-not (Test-Path $apk)) {
    Write-Host "REFUS : l'APK attendu est absent : $apk" -ForegroundColor Red
    Write-Host "Gradle a peut-etre change le nom des sorties. Listez"
    Write-Host "build\app\outputs\flutter-apk\ pour voir ce qui a ete produit."
    exit 1
}

# -- Garde 4 : sur l'APK construit, et non sur la source ----------------------
#
# Les trois gardes précédentes lisent le dépôt. Celle-ci lit le fichier qu'on
# va distribuer, ce qui n'est pas la même chose : une ressource mal fusionnée,
# une construction reprise d'un cache, un mauvais `--flavor` passé à la main
# ne se voient que là.
Add-Type -AssemblyName System.IO.Compression.FileSystem
$archive = [System.IO.Compression.ZipFile]::OpenRead((Resolve-Path $apk))
try {
    $appel = $false
    foreach ($entree in $archive.Entries) {
        if ($entree.FullName -notlike 'classes*.dex') { continue }
        $flux = $entree.Open()
        try {
            $memoire = New-Object System.IO.MemoryStream
            $flux.CopyTo($memoire)
            $texte = [System.Text.Encoding]::ASCII.GetString($memoire.ToArray())
            if ($texte.Contains('setFlags')) { $appel = $true; break }
        } finally { $flux.Dispose() }
    }
} finally { $archive.Dispose() }

if (-not $appel) {
    Write-Host ''
    Write-Host "REFUS : l'appel setFlags est introuvable dans l'APK compile." -ForegroundColor Red
    Write-Host "Ne distribuez pas ce fichier : rien ne prouve qu'il protege."
    exit 1
}
Write-Host "L'appel setFlags figure dans le code compile." -ForegroundColor Green

# L'identifiant, lu sur l'APK. C'est la vérification qui aurait évité de
# préparer, le 30/11/2026, un fichier nomme « eleves » qui portait en réalité
# l'identifiant des cadres et se serait installe par-dessus leur application.
$aapt = Get-ChildItem "$env:LOCALAPPDATA\Android\Sdk\build-tools" -Filter 'aapt2.exe' -Recurse -ErrorAction SilentlyContinue |
    Sort-Object FullName -Descending | Select-Object -First 1
if ($aapt) {
    $badging = & $aapt.FullName dump badging $apk
    $paquet = ($badging | Select-String -Pattern "package: name='([^']+)'").Matches[0].Groups[1].Value
    if ($paquet -ne 'ci.ensoa.espace_eleve') {
        Write-Host ''
        Write-Host "REFUS : l'APK porte l'identifiant $paquet." -ForegroundColor Red
        Write-Host "Attendu : ci.ensoa.espace_eleve. Ce fichier s'installerait"
        Write-Host "par-dessus l'application des cadres et l'ecraserait."
        exit 1
    }
    Write-Host "Identifiant verifie sur l'APK : $paquet" -ForegroundColor Green
} else {
    Write-Host "aapt2 introuvable : l'identifiant n'a pas pu etre verifie sur" -ForegroundColor Yellow
    Write-Host "l'APK lui-meme. Les gardes sur la source sont passees." -ForegroundColor Yellow
}

$date = Get-Date -Format 'dd-MM-yyyy'
$sortie = "build\app\outputs\flutter-apk\ESPACE-ELEVE-$date.apk"
Copy-Item $apk $sortie -Force

Write-Host ''
Write-Host "APK pret : $sortie" -ForegroundColor Green
Write-Host ("Taille : {0:N1} Mo" -f ((Get-Item $sortie).Length / 1MB))
Write-Host ''
Write-Host "Il s'installe A COTE de l'application des cadres, pas par-dessus :"
Write-Host "identifiant ci.ensoa.espace_eleve, nom « Espace Eleve », icone a"
Write-Host "fond bleu marine."
Write-Host ''
Write-Host "La cle de signature est ~/.android/debug.keystore, la meme que"
Write-Host "pour les cadres. La perdre, c'est ne plus pouvoir mettre a jour"
Write-Host "un telephone sans desinstaller d'abord — et desinstaller effacera"
Write-Host "la session de l'eleve. Sauvegardez-la."
