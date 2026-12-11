# Quality gate headless: import, test unitari, smoke test.
# Uso (dalla radice del progetto o di un worktree):  powershell -ExecutionPolicy Bypass -File scripts\run_tests.ps1 [filtro]
# Godot: variabile d'ambiente RITMO_GODOT, altrimenti cerca strumenti\godot risalendo le cartelle.
param([string]$Filter = "")
$ErrorActionPreference = "Continue"
$root = Split-Path -Parent $PSScriptRoot
$godot = $env:RITMO_GODOT
if (-not $godot) {
    $dir = $root
    while ($dir -and -not $godot) {
        $cand = Join-Path $dir "strumenti\godot\Godot_v4.8-stable_win64_console.exe"
        if (Test-Path $cand) { $godot = $cand }
        $dir = Split-Path -Parent $dir
    }
}
if (-not $godot) { Write-Host "Godot non trovato (imposta RITMO_GODOT)"; exit 2 }

Write-Host "== import =="
& $godot --headless --path $root --import 2>&1 | Out-String | Select-String -Pattern "SCRIPT ERROR|Parse Error|ERROR:" -AllMatches | ForEach-Object { $_.Line } | Select-Object -First 30
Write-Host "== test unitari =="
$unitArgs = @("--headless", "--path", $root, "--script", "res://tests/run_tests.gd")
if ($Filter) { $unitArgs += @("--", $Filter) }
$unitOut = & $godot @unitArgs 2>&1 | ForEach-Object { "$_" } | Where-Object { $_ -notmatch "^Godot Engine" }
$unit = $LASTEXITCODE
$unitOut
# Un test che va in errore di script si interrompe senza registrare fallimenti: lo cerchiamo
# nell'output (gli "ERROR:" voluti dei test, es. JSON rotto, non sono errori di script).
$unitErrs = @($unitOut | Where-Object { $_ -match "SCRIPT ERROR|Parse Error" })
if ($unitErrs.Count -gt 0) {
    Write-Host "TEST UNITARI: $($unitErrs.Count) errori di script"
    if ($unit -eq 0) { $unit = 3 }
}
$smoke = 0
if (-not $Filter) {
    Write-Host "== smoke test =="
    $smokeOut = & $godot --headless --path $root res://tests/smoke/smoke_test.tscn 2>&1 | ForEach-Object { "$_" } | Where-Object { $_ -notmatch "^Godot Engine" }
    $smoke = $LASTEXITCODE
    $smokeOut
    # Un errore di script durante il flusso non ferma Godot: lo cerchiamo nell'output.
    $errs = @($smokeOut | Where-Object { $_ -match "SCRIPT ERROR|Parse Error|^ERROR:|^\s*ERROR:" })
    if ($errs.Count -gt 0) {
        Write-Host "SMOKE: $($errs.Count) errori nell'output di Godot"
        if ($smoke -eq 0) { $smoke = 3 }
    }
}
if ($unit -ne 0 -or $smoke -ne 0) { Write-Host "QUALITY GATE: FALLITO (unit=$unit smoke=$smoke)"; exit 1 }
Write-Host "QUALITY GATE: OK"
exit 0
