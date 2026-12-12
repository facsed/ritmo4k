# Quality gate: import, test unitari e smoke test headless, poi il golden render (in finestra,
# saltato se non c'è un display).
# Uso (dalla radice del progetto o di un worktree):  powershell -ExecutionPolicy Bypass -File scripts\run_tests.ps1 [filtro] [-NoGolden]
# Godot: variabile d'ambiente RITMO_GODOT, altrimenti cerca strumenti\godot risalendo le cartelle.
param([string]$Filter = "", [switch]$NoGolden)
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
# Golden render dei playfield (opzionale): serve un renderer vero, quindi una finestra.
# Senza display (sessione di servizio, CI, RITMO_NO_GOLDEN=1 o -NoGolden) si salta senza fallire;
# con il display un golden diverso fa fallire il gate. Aggiornare i golden:
#   godot --path . --script res://tests/unit/render/golden_render.gd -- aggiorna
$golden = 0
if (-not $Filter -and -not $NoGolden -and -not $env:RITMO_NO_GOLDEN) {
    Write-Host "== golden render (finestra) =="
    $hasDisplay = [Environment]::UserInteractive
    try {
        Add-Type -AssemblyName System.Windows.Forms -ErrorAction Stop
        $hasDisplay = $hasDisplay -and ([System.Windows.Forms.Screen]::AllScreens.Count -gt 0)
    } catch { }
    if (-not $hasDisplay) {
        Write-Host "golden: saltato (nessun display)"
    } else {
        $goldenOut = & $godot --path $root --script res://tests/unit/render/golden_render.gd 2>&1 | ForEach-Object { "$_" } | Where-Object { $_ -notmatch "^Godot Engine" }
        $goldenExit = $LASTEXITCODE
        $summary = @($goldenOut | Where-Object { $_ -match "=== golden:" })
        if ($summary.Count -eq 0) {
            # Godot non ha aperto la finestra (driver video assente, desktop remoto...): si salta.
            Write-Host "golden: saltato (finestra non disponibile)"
            $goldenOut | Where-Object { $_ -match "ERROR" } | Select-Object -First 5
        } else {
            $goldenOut | Where-Object { $_ -match "OK|FALLITO|SCRITTO|=== golden" }
            $golden = $goldenExit
            if (@($goldenOut | Where-Object { $_ -match "SCRIPT ERROR|Parse Error" }).Count -gt 0 -and $golden -eq 0) { $golden = 3 }
        }
    }
}
if ($unit -ne 0 -or $smoke -ne 0 -or $golden -ne 0) { Write-Host "QUALITY GATE: FALLITO (unit=$unit smoke=$smoke golden=$golden)"; exit 1 }
Write-Host "QUALITY GATE: OK"
exit 0
