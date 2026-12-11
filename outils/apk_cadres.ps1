# Construit l'APK **SIG ENSOA** de l'encadrement : la coquille TWA.
#
#   .\outils\apk_cadres.ps1
#
# CE QUE CET APK EST, ET CE QU'IL N'EST PAS. Il ne contient pas
# l'application : il la CHARGE. C'est une « Trusted Web Activity » — une
# coquille Android de trois mégaoctets qui ouvre https://sig-ensoa.pages.dev
# en plein écran, en paysage, sans barre d'adresse, avec l'icône et le nom de
# l'école. Pour le cadre, c'est une application ; pour le serveur, c'est la
# PWA.
#
# D'où sa qualité principale : **il ne se redistribue jamais.** Chaque
# déploiement arrive seul sur les appareils déjà équipés, exactement comme
# dans un navigateur. C'est l'inverse de `outils\apk_eleves.ps1`, qui
# embarque l'application et doit être réinstallé téléphone par téléphone.
#
# CE QU'IL EXIGE EN ÉCHANGE, et qu'il faut peser avant de l'emporter en
# brousse :
#
#  - **Chrome sur l'appareil**, à jour. La coquille emprunte son moteur. Sans
#    lui, elle se replie sur un onglet Chrome ordinaire — barre d'adresse
#    comprise — et perd l'illusion.
#  - **Le réseau.** Rien ne démarre hors ligne : il n'y a rien dans l'APK à
#    démarrer. Le cache de la PWA adoucit une coupure en cours de route, il
#    ne remplace pas une première ouverture.
#
# LES CAPTURES D'ÉCRAN Y RESTENT OUVERTES, et c'est volontaire : un cadre doit
# pouvoir photographier une anomalie pour la signaler. `FLAG_SECURE` ne
# concerne que l'Espace Élève, et de toute façon aucune coquille web ne
# saurait le porter.
#
# IL S'INSTALLE PAR-DESSUS L'ANCIENNE APPLICATION DES CADRES : même
# identifiant `ci.ensoa.sig_ensoa`, même clé de signature. La mise à jour se
# fait sans désinstaller. **La session ouverte sera perdue** — elle vivait
# dans l'application Flutter, la coquille lit celle de Chrome : un cadre se
# reconnectera une fois, et une seule.
#
# Le script REFUSE de construire si l'une des gardes tombe. Livrer une
# coquille que le site ne reconnaît pas, c'est livrer un navigateur déguisé.

$ErrorActionPreference = 'Stop'
$racine = Split-Path -Parent $PSScriptRoot
Set-Location $racine

$PAQUET = 'ci.ensoa.sig_ensoa'
$PLANCHER = 2003
$projet = Join-Path $racine 'android-twa'
$liens = Join-Path $racine 'web\.well-known\assetlinks.json'
$cle = Join-Path $env:USERPROFILE '.android\debug.keystore'

function Refus($lignes) {
    Write-Host ''
    foreach ($ligne in $lignes) { Write-Host $ligne -ForegroundColor Red }
    exit 1
}

# Compare deux empreintes SHA-256 sans se soucier des deux-points ni de la
# casse : keytool les écrit « 21:FA:78 », apksigner « 21fa78 ».
function Nue($empreinte) {
    if (-not $empreinte) { return '' }
    return ($empreinte -replace '[^0-9A-Fa-f]', '').ToLowerInvariant()
}

if (-not (Test-Path $projet)) {
    Refus @(
        "REFUS : le projet de la coquille est absent : android-twa\",
        "Il a ete retire le 10/12/2026 puis retabli le 11/12/2026.",
        "Si vous lisez ceci, c'est qu'il a ete retire de nouveau."
    )
}

# -- Garde 1 : le numero de version -------------------------------------------
#
# Android refuse d'installer un numero inferieur a celui deja pose. Les APK
# Flutter des cadres construits en novembre 2026 l'etaient avec
# `--split-per-abi`, qui ajoute 1000 x l'index de l'architecture : un appareil
# de l'ecole porte versionCode 2001, et non 1. Le `versionCode 3` que
# bubblewrap avait genere y serait refuse comme une retrogradation.
Write-Host ''
Write-Host 'Lecture du numero de version de la coquille...' -ForegroundColor Cyan
$gradle = Get-Content (Join-Path $projet 'app\build.gradle') -Raw
$trouve = [regex]::Match($gradle, '(?m)^\s*versionCode\s+(\d+)')
if (-not $trouve.Success) {
    Refus @("REFUS : versionCode est introuvable dans android-twa\app\build.gradle.")
}
$numero = [int]$trouve.Groups[1].Value
if ($numero -lt $PLANCHER) {
    Refus @(
        "REFUS : la coquille porte versionCode $numero.",
        "Les appareils de l'ecole portent deja 2001 ou 2002 pour",
        "$PAQUET. Android refuserait $numero comme une",
        "retrogradation, avec un message qui n'explique rien.",
        "Montez versionCode a $PLANCHER ou plus dans",
        "android-twa\app\build.gradle, puis relancez."
    )
}
Write-Host "versionCode $numero (plancher $PLANCHER)." -ForegroundColor Green

# -- Garde 2 : la cle, et ce que le site declare reconnaitre -------------------
#
# C'EST LA GARDE QUI DECIDE DE TOUT. La barre d'adresse ne disparait que si le
# site declare reconnaitre l'APK : `web/.well-known/assetlinks.json` porte
# l'empreinte SHA-256 de la cle de signature. Une empreinte qui ne correspond
# pas donne une coquille qui s'installe, demarre, et ouvre un onglet Chrome
# ordinaire — l'echec le plus difficile a diagnostiquer de tout ce projet,
# parce que rien n'echoue.
if (-not (Test-Path $cle)) {
    Refus @(
        "REFUS : la cle de signature est absente :",
        "  $cle",
        "C'est la meme que celle de l'Espace Eleve. Sans elle, l'APK",
        "construit serait signe par une cle que le site ne reconnait pas.",
        "Restaurez-la depuis votre sauvegarde."
    )
}
if (-not (Test-Path $liens)) {
    Refus @(
        "REFUS : web\.well-known\assetlinks.json est absent.",
        "Sans ce fichier sur le site, Chrome ouvre la coquille en onglet,",
        "barre d'adresse comprise. Retablissez-le puis deployez le site",
        "AVANT de distribuer l'APK."
    )
}

$keytool = $null
foreach ($piste in @(
    'C:\Program Files\Android\Android Studio\jbr\bin\keytool.exe',
    'C:\Program Files\Eclipse Adoptium\jdk-17.0.16.8-hotspot\bin\keytool.exe'
)) {
    if (Test-Path $piste) { $keytool = $piste; break }
}
if (-not $keytool) {
    $commande = Get-Command keytool -ErrorAction SilentlyContinue
    if ($commande) { $keytool = $commande.Source }
}
if (-not $keytool) {
    Refus @(
        "REFUS : keytool est introuvable.",
        "Il vient avec le JDK d'Android Studio :",
        "  C:\Program Files\Android\Android Studio\jbr\bin\keytool.exe",
        "Sans lui, l'empreinte de la cle ne peut pas etre comparee a celle",
        "que le site declare — et c'est elle qui fait tenir le plein ecran."
    )
}

# keytool parle la langue du systeme : « SHA 256: » en francais, « SHA256: »
# ailleurs. Le motif accepte les deux, et ne retient que les 32 octets.
$listage = (& $keytool -list -v -keystore $cle -storepass android -alias androiddebugkey) -join "`n"
$trouve = [regex]::Match($listage, 'SHA[- ]?256\s*:\s*((?:[0-9A-Fa-f]{2}:){31}[0-9A-Fa-f]{2})')
if (-not $trouve.Success) {
    Refus @(
        "REFUS : l'empreinte SHA-256 de la cle n'a pas pu etre lue.",
        "Sortie de keytool ci-dessus. L'alias attendu est androiddebugkey."
    )
}
$empreinteCle = Nue $trouve.Groups[1].Value

$declare = Get-Content $liens -Raw | ConvertFrom-Json
$cible = $declare[0].target
if ($cible.package_name -ne $PAQUET) {
    Refus @(
        "REFUS : assetlinks.json declare le paquet $($cible.package_name).",
        "La coquille porte $PAQUET. Le site ne la reconnaitrait pas."
    )
}
$declarees = @($cible.sha256_cert_fingerprints | ForEach-Object { Nue $_ })
if ($declarees -notcontains $empreinteCle) {
    Refus @(
        "REFUS : le site ne declare pas l'empreinte de votre cle.",
        "Cle   : $($trouve.Groups[1].Value)",
        "Site  : $($cible.sha256_cert_fingerprints -join ', ')",
        "",
        "Corrigez sha256_cert_fingerprints dans",
        "web\.well-known\assetlinks.json avec l'empreinte de la cle,",
        "deployez le site, PUIS reconstruisez l'APK. Dans l'autre ordre,",
        "la coquille s'ouvrira en onglet Chrome sans rien signaler."
    )
}
Write-Host "Cle et site d'accord sur l'empreinte SHA-256." -ForegroundColor Green

# -- Le chemin du SDK, que Gradle lit dans local.properties -------------------
#
# Ce fichier n'est pas suivi par git (il nomme un chemin propre au poste) :
# on le reecrit a chaque fois plutot que de demander a l'operateur de le
# fabriquer.
$sdk = $env:ANDROID_SDK_ROOT
if (-not $sdk) { $sdk = $env:ANDROID_HOME }
if (-not $sdk) { $sdk = Join-Path $env:LOCALAPPDATA 'Android\Sdk' }
if (-not (Test-Path $sdk)) {
    Refus @(
        "REFUS : le SDK Android est introuvable :",
        "  $sdk",
        "Posez ANDROID_SDK_ROOT sur son chemin, puis relancez."
    )
}
Set-Content -Path (Join-Path $projet 'local.properties') `
    -Value ("sdk.dir=" + ($sdk -replace '\\', '/')) -Encoding ascii

$jbr = 'C:\Program Files\Android\Android Studio\jbr'
if (Test-Path $jbr) { $env:JAVA_HOME = $jbr }

# -- La compilation -----------------------------------------------------------
#
# ⚠ `$ErrorActionPreference = 'Stop'` FAIT ECHOUER LA COMPILATION SUR UN
# SIMPLE AVERTISSEMENT. Gradle ecrit des avis sans gravite sur la sortie
# d'erreur ; PowerShell 5.1 emballe chaque ligne de stderr d'un programme
# natif dans un ErrorRecord, et avec 'Stop' le script s'arrete la, APK
# construit ou non. On juge sur le CODE DE RETOUR, seul signe fiable. Le meme
# piege est documente dans apk_eleves.ps1.
Write-Host ''
Write-Host 'Compilation de la coquille (gradlew assembleRelease)...' -ForegroundColor Cyan
$avant = $ErrorActionPreference
$ErrorActionPreference = 'Continue'
Push-Location $projet
& (Join-Path $projet 'gradlew.bat') 'assembleRelease' '--console=plain'
$code = $LASTEXITCODE
Pop-Location
$ErrorActionPreference = $avant
if ($code -ne 0) { exit $code }

$apk = Join-Path $projet 'app\build\outputs\apk\release\app-release.apk'
if (-not (Test-Path $apk)) {
    Refus @(
        "REFUS : l'APK attendu est absent :",
        "  $apk",
        "Listez android-twa\app\build\outputs\apk\ pour voir ce qui a",
        "ete produit."
    )
}

# -- Garde 3 : sur l'APK construit, et non sur la source ----------------------
#
# Les gardes precedentes lisent le depot. Celle-ci lit le fichier qu'on va
# distribuer : identifiant, numero de version, et SURTOUT la cle qui l'a
# signe. Bubblewrap laissait `assembleRelease` rendre un APK non signe ; une
# ligne `signingConfig` perdue redonnerait silencieusement ce fichier-la.
$outils = Join-Path $sdk 'build-tools'
$aapt = Get-ChildItem $outils -Filter 'aapt2.exe' -Recurse -ErrorAction SilentlyContinue |
    Sort-Object FullName -Descending | Select-Object -First 1
if ($aapt) {
    $badging = & $aapt.FullName dump badging $apk
    $uneLigne = $badging -join "`n"
    $paquet = [regex]::Match($uneLigne, "package: name='([^']+)'").Groups[1].Value
    $vuNumero = [regex]::Match($uneLigne, "versionCode='(\d+)'").Groups[1].Value
    $libelle = [regex]::Match($uneLigne, "application-label:'([^']*)'").Groups[1].Value
    if ($paquet -ne $PAQUET) {
        Refus @(
            "REFUS : l'APK porte l'identifiant $paquet.",
            "Attendu : $PAQUET. Il ne remplacerait pas",
            "l'application des cadres, il s'installerait a cote."
        )
    }
    Write-Host "Identifiant verifie sur l'APK : $paquet" -ForegroundColor Green
    Write-Host "versionCode $vuNumero, nom affiche « $libelle »." -ForegroundColor Green
} else {
    Write-Host "aapt2 introuvable : l'identifiant n'a pas pu etre verifie sur" -ForegroundColor Yellow
    Write-Host "l'APK lui-meme." -ForegroundColor Yellow
}

$apksigner = Get-ChildItem $outils -Filter 'apksigner.bat' -Recurse -ErrorAction SilentlyContinue |
    Sort-Object FullName -Descending | Select-Object -First 1
if ($apksigner) {
    $ErrorActionPreference = 'Continue'
    $certs = (& $apksigner.FullName verify --print-certs $apk) -join "`n"
    $codeSignature = $LASTEXITCODE
    $ErrorActionPreference = $avant
    if ($codeSignature -ne 0) {
        Refus @(
            "REFUS : l'APK n'est pas signe, ou sa signature est invalide.",
            "Un APK non signe ne s'installe pas. Verifiez que le",
            "bloc release de android-twa\app\build.gradle porte toujours",
            "signingConfig signingConfigs.debug."
        )
    }
    $signe = Nue ([regex]::Match($certs, 'SHA-256 digest:\s*([0-9A-Fa-f]{64})').Groups[1].Value)
    if ($signe -ne $empreinteCle) {
        Refus @(
            "REFUS : l'APK est signe par une autre cle que celle declaree",
            "par le site. Chrome l'ouvrira en onglet, barre d'adresse",
            "comprise. Ne le distribuez pas."
        )
    }
    Write-Host "Signature verifiee : la cle est celle que le site reconnait." -ForegroundColor Green
} else {
    Write-Host "apksigner introuvable : la signature n'a pas pu etre verifiee." -ForegroundColor Yellow
}

$date = Get-Date -Format 'dd-MM-yyyy'
$dossier = Join-Path $racine 'build\app\outputs\flutter-apk'
if (-not (Test-Path $dossier)) { New-Item -ItemType Directory -Force $dossier | Out-Null }
$sortie = Join-Path $dossier "SIG-ENSOA-$date.apk"
Copy-Item $apk $sortie -Force

Write-Host ''
Write-Host "APK pret : $sortie" -ForegroundColor Green
Write-Host ("Taille : {0:N1} Mo" -f ((Get-Item $sortie).Length / 1MB))
Write-Host ''
Write-Host "Il s'installe PAR-DESSUS l'ancienne application des cadres"
Write-Host "($PAQUET), sans desinstallation. La session ouverte"
Write-Host "sera perdue : le cadre se reconnectera une fois."
Write-Host ''
Write-Host "Il ne contient pas l'application : il charge"
Write-Host "https://sig-ensoa.pages.dev. Les mises a jour arrivent donc"
Write-Host "seules, et ce fichier n'est PAS a redistribuer a chaque"
Write-Host "deploiement."
Write-Host ''
Write-Host "AVANT DE LE DISTRIBUER : verifiez que le site sert bien"
Write-Host "https://sig-ensoa.pages.dev/.well-known/assetlinks.json en"
Write-Host "application/json. Un 200 ne suffit pas — le repli SPA de"
Write-Host "Cloudflare rend index.html pour tout chemin inconnu." -ForegroundColor Yellow
Write-Host ''
Write-Host "POUR LA PROCHAINE FOIS : montez versionCode dans"
Write-Host "android-twa\app\build.gradle. A numero egal, Android tient"
Write-Host "l'APK pour deja installe et ne le remplace pas."
