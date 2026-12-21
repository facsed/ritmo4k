# Stop: esegue import, test unitari e smoke headless (run_tests.ps1 -NoGolden) quando
# il turno ha cambiato file di gioco. Exit 2 con l'errore su stderr rimanda Claude al lavoro.
# Variabili: RITMO_SKIP_GATE=1 salta il gate; RITMO_GATE_TIMEOUT_S (predefinito 600);
# RITMO_QA_ROOT cartella dei profili isolati; RITMO_GATE_RUNNER sostituisce il runner (solo test).
. "$PSScriptRoot/hook_common.ps1"
# In PS 5.1 con 'Stop' anche lo stderr di git diventerebbe un'eccezione.
$ErrorActionPreference = 'Continue'

$GamePattern = '\.(gd|tscn|tres|gdshader|gdshaderinc)$|(^|/)project\.godot$'

try { $data = Read-HookInput } catch { $data = $null }

# Evita il ciclo: se Claude sta già proseguendo per un blocco di questo hook, lo lascia finire.
if ((Get-HookProp $data 'stop_hook_active') -eq $true) { exit 0 }
if ($env:RITMO_SKIP_GATE -eq '1') { Write-HookError 'Gate Stop saltato (RITMO_SKIP_GATE=1).'; exit 0 }

$git = Get-HookGit
if (-not $git) { Write-HookError 'Gate Stop saltato: git non trovato.'; exit 0 }
$base = Get-HookBase $data
$root = (& $git -C $base rev-parse --show-toplevel 2>$null)
if ($LASTEXITCODE -ne 0 -or -not $root) { exit 0 }
$root = ([string]$root).Trim()

function Get-GitPath([string]$Name) {
    $p = ([string](& $git -C $root rev-parse --git-path $Name)).Trim()
    if (-not [System.IO.Path]::IsPathRooted($p)) { $p = Join-Path $root $p }
    return [System.IO.Path]::GetFullPath($p)
}

# Impronta dello stato di gioco: HEAD, righe di status e hash del contenuto dei file di gioco.
$status = @(& $git -C $root -c core.quotepath=off status --porcelain=v1 --untracked-files=all)
$game = New-Object System.Collections.Generic.List[string]
foreach ($line in $status) {
    if ($line.Length -lt 4) { continue }
    $path = $line.Substring(3)
    if ($path -like '* -> *') { $path = ($path -split ' -> ')[-1] }
    $path = $path.Trim('"')
    if ($path -match $GamePattern) { $game.Add($line.Substring(0, 3) + $path) }
}
if ($game.Count -eq 0) { exit 0 }

$head = ([string](& $git -C $root rev-parse HEAD 2>$null)).Trim()
$sb = New-Object System.Text.StringBuilder
[void]$sb.AppendLine("HEAD $head")
foreach ($entry in ($game | Sort-Object)) {
    $file = Join-Path $root $entry.Substring(3)
    $hash = if (Test-Path -LiteralPath $file -PathType Leaf) { (Get-FileHash -LiteralPath $file -Algorithm SHA256).Hash } else { 'assente' }
    [void]$sb.AppendLine("$entry $hash")
}
$sha = [System.Security.Cryptography.SHA256]::Create()
$fingerprint = [BitConverter]::ToString($sha.ComputeHash($script:Utf8.GetBytes($sb.ToString()))).Replace('-', '')

# Stato in .git (per worktree, fuori dal working tree). Stessa impronta: non si ripete la suite.
$statePath = Get-GitPath 'ritmo-gate.json'
if (Test-Path -LiteralPath $statePath) {
    try {
        $state = Get-Content -LiteralPath $statePath -Raw -Encoding UTF8 | ConvertFrom-Json
        if ((Get-HookProp $state 'fingerprint') -eq $fingerprint) {
            if ((Get-HookProp $state 'ok') -eq $true) { exit 0 }
            Write-HookError ("Gate Stop ancora fallito sullo stesso stato (non rieseguito). " +
                "Log: $(Get-HookProp $state 'log')`n$(Get-HookProp $state 'summary')")
            exit 2
        }
    } catch { }
}

# Lock atomico: un solo import Godot per checkout. Un lock di un processo morto viene rimosso.
$lockPath = Get-GitPath 'ritmo-gate.lock'
function New-GateLock {
    try {
        $fs = [System.IO.File]::Open($lockPath, [System.IO.FileMode]::CreateNew, [System.IO.FileAccess]::Write, [System.IO.FileShare]::None)
        $bytes = $script:Utf8.GetBytes([string]$PID)
        $fs.Write($bytes, 0, $bytes.Length)
        $fs.Close()
        return $true
    } catch [System.IO.IOException] { return $false }
}
if (-not (New-GateLock)) {
    $owner = 0
    try { $owner = [int](Get-Content -LiteralPath $lockPath -Raw).Trim() } catch { }
    $alive = $owner -gt 0 -and $null -ne (Get-Process -Id $owner -ErrorAction SilentlyContinue | Where-Object { $_.ProcessName -match '^(powershell|pwsh)$' })
    if ($alive) {
        Write-HookError "Gate Stop saltato: un altro gate è in corso su questo checkout (PID $owner)."
        exit 0
    }
    Remove-Item -LiteralPath $lockPath -Force -ErrorAction SilentlyContinue
    if (-not (New-GateLock)) { Write-HookError 'Gate Stop saltato: lock non acquisibile.'; exit 0 }
}

try {
    $runner = if ($env:RITMO_GATE_RUNNER) { $env:RITMO_GATE_RUNNER } else { Join-Path $root 'scripts\run_tests.ps1' }
    $timeout = 600
    if ($env:RITMO_GATE_TIMEOUT_S) { $timeout = [int]$env:RITMO_GATE_TIMEOUT_S }
    if (-not $env:RITMO_QA_ROOT) {
        $env:RITMO_QA_ROOT = Join-Path (Split-Path -Parent $root) ('resonanceQA\hook\' + (Split-Path -Leaf $root))
    }
    $qaRoot = (New-Item -ItemType Directory -Force -Path $env:RITMO_QA_ROOT).FullName
    $stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
    $log = Join-Path $qaRoot "gate-$stamp.log"
    $errLog = Join-Path $qaRoot "gate-$stamp.err.log"
    $shell = (Get-Process -Id $PID).Path

    $started = Get-Date
    $proc = Start-Process -FilePath $shell -ArgumentList @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', "`"$runner`"", '-NoGolden') `
        -WorkingDirectory $root -NoNewWindow -PassThru -RedirectStandardOutput $log -RedirectStandardError $errLog
    $null = $proc.Handle  # PS 5.1: senza handle ExitCode resta vuoto dopo l'uscita
    $finished = $proc.WaitForExit($timeout * 1000)
    $seconds = [int]((Get-Date) - $started).TotalSeconds

    if (-not $finished) {
        # Termina anche Godot e gli altri figli del runner.
        & taskkill.exe /T /F /PID $proc.Id 2>&1 | Out-Null
        $summary = "Gate Stop: timeout dopo $timeout s. Processo terminato. Log: $log"
        @{ fingerprint = $fingerprint; ok = $false; log = $log; summary = $summary } | ConvertTo-Json | Set-Content -LiteralPath $statePath -Encoding UTF8
        Write-HookError $summary
        exit 2
    }
    $proc.WaitForExit()
    $code = $proc.ExitCode
    $out = @()
    if (Test-Path -LiteralPath $log) { $out += @(Get-Content -LiteralPath $log -Encoding UTF8) }
    if (Test-Path -LiteralPath $errLog) { $out += @(Get-Content -LiteralPath $errLog -Encoding UTF8) }
    $ok = ($code -eq 0) -and (@($out | Where-Object { $_ -match 'QUALITY GATE: OK' }).Count -gt 0)

    if ($ok) {
        @{ fingerprint = $fingerprint; ok = $true; log = $log; summary = "OK in $seconds s" } | ConvertTo-Json | Set-Content -LiteralPath $statePath -Encoding UTF8
        Write-HookError "Gate Stop: OK in $seconds s (golden escluso con -NoGolden). Log: $log"
        exit 0
    }

    $lines = New-Object System.Collections.Generic.List[string]
    $lines.Add("Gate Stop FALLITO (exit $code, $seconds s, golden escluso con -NoGolden). Correggi prima di chiudere il turno.")
    foreach ($l in @($out | Where-Object { $_ -match 'QUALITY GATE|IMPORT FALLITO|FALLITO|SCRIPT ERROR|Parse Error|ERROR:|non trovato' } | Select-Object -First 15)) { $lines.Add("  $l") }
    if ($lines.Count -eq 1) { foreach ($l in @($out | Select-Object -Last 10)) { $lines.Add("  $l") } }
    $lines.Add("Log completo: $log")
    $summary = $lines -join "`n"
    @{ fingerprint = $fingerprint; ok = $false; log = $log; summary = $summary } | ConvertTo-Json | Set-Content -LiteralPath $statePath -Encoding UTF8
    Write-HookError $summary
    exit 2
} finally {
    Remove-Item -LiteralPath $lockPath -Force -ErrorAction SilentlyContinue
}
