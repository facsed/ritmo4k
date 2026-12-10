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
& $godot @unitArgs 2>&1 | ForEach-Object { "$_" } | Where-Object { $_ -notmatch "^Godot Engine" }
$unit = $LASTEXITCODE
$smoke = 0
if (-not $Filter) {
    Write-Host "== smoke test =="
    & $godot --headless --path $root res://tests/smoke/smoke_test.tscn 2>&1 | ForEach-Object { "$_" } | Where-Object { $_ -notmatch "^Godot Engine" }
    $smoke = $LASTEXITCODE
}
if ($unit -ne 0 -or $smoke -ne 0) { Write-Host "QUALITY GATE: FALLITO (unit=$unit smoke=$smoke)"; exit 1 }
Write-Host "QUALITY GATE: OK"
exit 0
