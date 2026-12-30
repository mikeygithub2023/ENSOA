# Produit l'installateur Windows de SIG ENSOA.
#
#   .\outils\installateur_windows.ps1            compile puis empaquette
#   .\outils\installateur_windows.ps1 -SansBuild empaquette le build existant
#   .\outils\installateur_windows.ps1 -Diagnostic version CAPTURABLE, a ne
#                                                   pas distribuer
#
# LA CAPTURE D'ECRAN EST FERMEE PAR DEFAUT. L'application montre des dossiers
# d'eleves, des consultations medicales et des inventaires d'armement : une
# copie d'ecran les sort sans laisser de trace au journal d'audit.
#
# Elle avait ete ouverte le 01/11/2026 pour une maintenance, par un appel
# commente dans flutter_window.cpp, et personne ne l'a refermee -- sept
# semaines. Un commentaire qu'il faut penser a decommenter n'est pas une
# protection. D'ou -Diagnostic : l'ouverture est explicite, elle dure le
# temps d'une construction, et la version produite S'ANNONCE dans son titre
# (« SIG ENSOA - DIAGNOSTIC »). Oublier le drapeau donne une version
# protegee : l'oubli se fait du bon cote.
#
# Le script trouve ISCC.exe tout seul : Inno Setup s'installe selon les
# machines dans « Program Files » ou dans le profil de l'utilisateur, et la
# version installée change au fil des mises à jour.

param([switch]$SansBuild, [switch]$Diagnostic)

$ErrorActionPreference = 'Stop'
$racine = Split-Path -Parent $PSScriptRoot
Set-Location $racine

# -- Garde : la protection est-elle bien dans la source ? ---------------------
#
# Meme esprit que `apk_eleves.ps1` : on refuse de produire une version
# ORDINAIRE si quelqu'un a de nouveau commente l'appel. C'est exactement ce
# qui s'est passe le 01/11/2026, et rien ne l'avait signale.
if (-not $Diagnostic) {
  $fenetre = Get-Content (Join-Path $racine 'windows\runner\flutter_window.cpp') -Raw
  if ($fenetre -notmatch '(?m)^\s*ExclureDeLaCapture\(\);') {
    Write-Host ''
    Write-Host 'REFUS : ExclureDeLaCapture() n''est plus appele dans' -ForegroundColor Red
    Write-Host 'windows\runner\flutter_window.cpp. La version produite se' -ForegroundColor Red
    Write-Host 'laisserait capturer sans l''annoncer.' -ForegroundColor Red
    Write-Host ''
    Write-Host 'Pour une version capturable, demandez-la : -Diagnostic.'
    exit 1
  }
  Write-Host 'Capture d''ecran fermee : appel present dans la source.' -ForegroundColor Green
}

if ($Diagnostic) {
  Write-Host ''
  Write-Host 'VERSION DE DIAGNOSTIC : la capture d''ecran sera AUTORISEE.' -ForegroundColor Yellow
  Write-Host 'Ne la distribuez pas. Elle porte « DIAGNOSTIC » dans son titre.' -ForegroundColor Yellow
  Write-Host ''
  $env:SIG_ENSOA_CAPTURE_AUTORISEE = '1'
} else {
  Remove-Item Env:\SIG_ENSOA_CAPTURE_AUTORISEE -ErrorAction SilentlyContinue
}

if (-not $SansBuild) {
  # LE CACHE CMAKE DOIT PARTIR, sans quoi le drapeau n'est pas relu : CMake
  # ne reconfigure pas parce qu'une variable d'environnement a change, et on
  # obtiendrait une version protegee en croyant tenir un diagnostic -- ou
  # l'inverse, bien pire.
  $cache = Join-Path $racine 'build\windows\x64\CMakeCache.txt'
  if (Test-Path $cache) { Remove-Item $cache -Force }

  Write-Host 'Compilation de la version Windows...'
  flutter build windows --release
  if ($LASTEXITCODE -ne 0) { throw 'La compilation Flutter a échoué.' }
}


$release = Join-Path $racine 'build\windows\x64\runner\Release\sig_ensoa.exe'
if (-not (Test-Path $release)) {
  throw "Aucune version compilée : lancez le script sans -SansBuild."
}

$candidats = @(
  "$env:ProgramFiles\Inno Setup 7\ISCC.exe",
  "$env:ProgramFiles\Inno Setup 6\ISCC.exe",
  "${env:ProgramFiles(x86)}\Inno Setup 6\ISCC.exe",
  "$env:LOCALAPPDATA\Programs\Inno Setup 7\ISCC.exe",
  "$env:LOCALAPPDATA\Programs\Inno Setup 6\ISCC.exe"
)
$iscc = $candidats | Where-Object { Test-Path $_ } | Select-Object -First 1
if (-not $iscc) {
  throw "Inno Setup est introuvable. Installez-le : winget install JRSoftware.InnoSetup"
}

Write-Host "Empaquetage avec $iscc"
& $iscc (Join-Path $racine 'windows\installateur\sig_ensoa.iss')
if ($LASTEXITCODE -ne 0) { throw "L'empaquetage a échoué." }

$sortie = Get-ChildItem (Join-Path $racine 'build\installateur') -Filter '*.exe' |
          Sort-Object LastWriteTime -Descending | Select-Object -First 1
$mo = [math]::Round($sortie.Length / 1MB, 1)
Write-Host ''
Write-Host "Installateur : $($sortie.FullName)  ($mo Mo)"
