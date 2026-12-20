# Produit l'installateur de SIG ENSOA pour le bureau (Windows) : la petite
# application qui ouvre la PWA dans sa propre fenêtre (dossier windows-pwa).
#
#   .\outils\installateur_bureau.ps1
#   .\outils\installateur_bureau.ps1 -Diagnostic   version CAPTURABLE, a ne
#                                                   pas distribuer
#
# Comme installateur_windows.ps1, le script trouve ISCC.exe tout seul.
#
# LA CAPTURE D'ECRAN EST FERMEE PAR DEFAUT depuis le 20/12/2026. Cette
# fenetre montre les memes dossiers d'eleves, consultations medicales et
# inventaires d'armement que l'application Flutter, qui se protegeait deja ;
# celle-ci ne l'avait jamais fait.
#
# -Diagnostic produit la version capturable, pour envoyer une copie d'ecran
# decrivant une anomalie. Elle S'ANNONCE dans son titre. Oublier le drapeau
# donne une version protegee : l'oubli se fait du bon cote.

param([switch]$Diagnostic)

$ErrorActionPreference = 'Stop'
$racine = Split-Path -Parent $PSScriptRoot
$projet = Join-Path $racine 'windows-pwa'

if ($Diagnostic) {
  Write-Host ''
  Write-Host 'VERSION DE DIAGNOSTIC : la capture d''ecran sera AUTORISEE.' -ForegroundColor Yellow
  Write-Host 'Ne la distribuez pas. Elle porte « DIAGNOSTIC » dans son titre.' -ForegroundColor Yellow
  Write-Host ''
}

# -- Garde : la protection est-elle bien dans la source ? ---------------------
# Meme esprit que `apk_eleves.ps1`. Le 01/11/2026, cote Flutter, un appel
# commente « le temps de la maintenance » est reste ouvert sept semaines sans
# que rien ne le signale.
$source = Get-Content (Join-Path $projet 'FenetrePrincipale.cs') -Raw
if ($source -notmatch '(?m)^\s*if \(!SetWindowDisplayAffinity\(Handle, WDA_MONITOR\)\)') {
  Write-Host ''
  Write-Host 'REFUS : FenetrePrincipale.cs ne pose plus WDA_MONITOR.' -ForegroundColor Red
  Write-Host 'La version produite se laisserait capturer sans l''annoncer.' -ForegroundColor Red
  Write-Host ''
  Write-Host 'Pour une version capturable, demandez-la : -Diagnostic.'
  exit 1
}
Write-Host 'Capture d''ecran fermee : appel present dans la source.' -ForegroundColor Green

Write-Host 'Compilation de l''application de bureau...'
# `--no-incremental` : le symbole de compilation change d'une version a
# l'autre, et un build incremental rendrait l'ancien binaire sans rien dire.
$capture = if ($Diagnostic) { 'true' } else { 'false' }
dotnet build (Join-Path $projet 'SigEnsoa.csproj') -c Release `
  --no-incremental -p:CaptureAutorisee=$capture
if ($LASTEXITCODE -ne 0) { throw 'La compilation a échoué.' }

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
& $iscc (Join-Path $projet 'installateur.iss')
if ($LASTEXITCODE -ne 0) { throw "L'empaquetage a échoué." }

$sortie = Get-ChildItem (Join-Path $racine 'build\installateur') -Filter '*-bureau.exe' |
          Sort-Object LastWriteTime -Descending | Select-Object -First 1
$ko = [math]::Round($sortie.Length / 1KB)
Write-Host ''
Write-Host "Installateur : $($sortie.FullName)  ($ko Ko)"
