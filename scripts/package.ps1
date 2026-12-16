# Builds the release zip from dist/ + packaging/. Run after building sptrackir.dll.
param([string]$Version = "dev")
$ErrorActionPreference = "Stop"
$root = Split-Path $PSScriptRoot -Parent
$stage = Join-Path $root "out/stage"
$mod = Join-Path $stage "StandPTrackIR"
if (Test-Path $stage) { Remove-Item -Recurse -Force $stage }
New-Item -ItemType Directory -Force $mod | Out-Null

$dist = Join-Path $root "dist/StandPTrackIR"
foreach ($f in "sptrackir.dll","sptrackir.gdextension","trackir_loader.gd","SPTrackIR.ini") {
    $src = Join-Path $dist $f
    if (-not (Test-Path $src)) { throw "Missing $src - build first" }
    Copy-Item $src $mod
}
Copy-Item (Join-Path $root "packaging/INSTALL.txt") $mod
Copy-Item (Join-Path $root "LICENSE") (Join-Path $mod "LICENSE.txt")
Copy-Item (Join-Path $root "THIRD-PARTY.txt") $mod
Set-Content (Join-Path $mod "VERSION.txt") $Version
Copy-Item (Join-Path $root "packaging/override.cfg") $stage

$zip = Join-Path $root "out/StandPTrackIR-$Version.zip"
if (Test-Path $zip) { Remove-Item $zip }
Compress-Archive -Path (Join-Path $stage "*") -DestinationPath $zip
Write-Host "Created $zip"
Get-ChildItem -Recurse $stage | ForEach-Object { $_.FullName.Substring($stage.Length+1) }
