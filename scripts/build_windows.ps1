# Crea l'eseguibile Windows in build\windows\: Ritmo4K.exe + Ritmo4K.pck.
#
# Perché non un solo .exe? I template di esportazione di Godot non sono firmati e
# "Smart App Control" di Windows 11 blocca gli eseguibili non firmati. L'eseguibile di
# Godot invece è firmato: lo copiamo con il nome Ritmo4K.exe e Godot carica da solo
# il file .pck con lo stesso nome che trova accanto (il gioco vero e proprio).
$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $PSScriptRoot
$tools = Join-Path (Split-Path -Parent $root) "strumenti\godot"
if (-not (Test-Path $tools)) { $tools = "C:\Users\xokol\claudio\strumenti\godot" }
$console = Join-Path $tools "Godot_v4.8-stable_win64_console.exe"
$signed = Join-Path $tools "Godot_v4.8-stable_win64.exe"
$out = Join-Path $root "build\windows"
New-Item -ItemType Directory -Force $out | Out-Null

& $console --headless --path $root --import | Out-Null
& $console --headless --path $root --export-pack "Windows" "build/windows/Ritmo4K.pck" | Out-Null
if (-not (Test-Path (Join-Path $out "Ritmo4K.pck"))) { Write-Host "Esportazione del .pck fallita"; exit 1 }
Copy-Item $signed (Join-Path $out "Ritmo4K.exe") -Force
Write-Host "Pronto: $out\Ritmo4K.exe (tieni Ritmo4K.pck nella stessa cartella)"
