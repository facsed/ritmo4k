# Test autonomi degli hook di Claude Code. Usano JSON sintetico, runner finti e un repository git
# temporaneo: non toccano file reali del progetto e non avviano Godot.
# Uso: powershell -NoProfile -ExecutionPolicy Bypass -File .claude\hooks\tests\test_hooks.ps1
$ErrorActionPreference = 'Continue'
$hooks = Split-Path -Parent $PSScriptRoot
$shell = (Get-Process -Id $PID).Path
$utf8 = New-Object System.Text.UTF8Encoding $false
$script:failures = 0
$script:passes = 0

function Invoke-Hook([string]$Script, [string]$Stdin, [hashtable]$Env = @{}) {
    $psi = New-Object System.Diagnostics.ProcessStartInfo
    $psi.FileName = $shell
    $psi.Arguments = "-NoProfile -ExecutionPolicy Bypass -File `"$(Join-Path $hooks $Script)`""
    $psi.UseShellExecute = $false
    $psi.RedirectStandardInput = $true
    $psi.RedirectStandardOutput = $true
    $psi.RedirectStandardError = $true
    $psi.StandardOutputEncoding = $utf8
    $psi.StandardErrorEncoding = $utf8
    foreach ($k in @('RITMO_ALLOW_PROTECTED', 'RITMO_SKIP_GATE', 'RITMO_GATE_RUNNER', 'RITMO_GATE_TIMEOUT_S', 'RITMO_QA_ROOT', 'CLAUDE_PROJECT_DIR')) {
        if ($psi.EnvironmentVariables.ContainsKey($k)) { $psi.EnvironmentVariables.Remove($k) }
    }
    foreach ($k in $Env.Keys) { $psi.EnvironmentVariables[$k] = [string]$Env[$k] }
    $p = [System.Diagnostics.Process]::Start($psi)
    $outTask = $p.StandardOutput.ReadToEndAsync()
    $errTask = $p.StandardError.ReadToEndAsync()
    $bytes = $utf8.GetBytes($Stdin)
    $p.StandardInput.BaseStream.Write($bytes, 0, $bytes.Length)
    $p.StandardInput.Close()
    $p.WaitForExit()
    return [pscustomobject]@{ Code = $p.ExitCode; Out = $outTask.Result; Err = $errTask.Result }
}

function Assert([bool]$Condition, [string]$Name, $Result = $null) {
    if ($Condition) { $script:passes++; Write-Host "  ok    $Name"; return }
    $script:failures++
    Write-Host "  FAIL  $Name"
    if ($Result) { Write-Host "        exit=$($Result.Code) err=$($Result.Err.Trim()) out=$($Result.Out.Trim())" }
}

$work = Join-Path ([System.IO.Path]::GetTempPath()) ('ritmo-hooktest-' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $work | Out-Null
$proj = Join-Path $work 'ritmo4k'
New-Item -ItemType Directory -Path $proj | Out-Null

try {
    # ---------------------------------------------------------------- guard_paths
    Write-Host '== guard_paths =='
    function Invoke-Guard([string]$Path, [hashtable]$Env = @{}, [string]$Tool = 'Edit', [string]$Key = 'file_path') {
        $json = @{ tool_name = $Tool; cwd = $proj; tool_input = @{ $Key = $Path } } | ConvertTo-Json -Compress
        $e = @{ CLAUDE_PROJECT_DIR = $proj }
        foreach ($k in $Env.Keys) { $e[$k] = $Env[$k] }
        return Invoke-Hook 'guard_paths.ps1' $json $e
    }
    foreach ($ok in @('src/core/x.gd', 'docs/a.md', '.envrc', 'songs/a/a.osu', "$proj\src\ui\y.tscn", 'tests/fixtures/k/r.json', 'tests/unit/replay.json')) {
        $r = Invoke-Guard $ok
        Assert ($r.Code -eq 0) "consentito: $ok" $r
    }
    foreach ($bad in @('.env', '.env.local', 'config/.env.production', 'SONGS\A\B.WAV', '../worktrees/qa/x.ogg',
                       'assets/sfx/clap.mp3', 'tests/fixtures/k/r.replay.json', 'tests/fixtures/r.replay.json', 'src/../.env',
                       "$proj\songs\x\x.FLAC", '/c/Users/someone/.env')) {
        $r = Invoke-Guard $bad
        Assert ($r.Code -eq 2 -and $r.Err -match 'Bloccato') "vietato: $bad" $r
    }
    $r = Invoke-Guard 'songs/demo/demo.ipynb' @{} 'NotebookEdit' 'notebook_path'
    Assert ($r.Code -eq 0) 'NotebookEdit: notebook_path consentito' $r
    $r = Invoke-Guard 'songs/a/a.wav' @{ RITMO_ALLOW_PROTECTED = 'songs/a/*.wav' }
    Assert ($r.Code -eq 0) 'audio autorizzato da RITMO_ALLOW_PROTECTED' $r
    $r = Invoke-Guard 'songs/b/b.wav' @{ RITMO_ALLOW_PROTECTED = 'songs/a/*.wav' }
    Assert ($r.Code -eq 2) 'autorizzazione limitata al glob indicato' $r
    $r = Invoke-Guard 'songs/a/a.wav' @{ RITMO_ALLOW_PROTECTED = 'songs/<a>|"/x.wav' }
    Assert ($r.Code -eq 2 -and $r.Err -match 'sicurezza') 'glob non valido: errore e blocco con exit 2 (mai exit 1)' $r
    $r = Invoke-Hook 'guard_paths.ps1' '{non json' @{ CLAUDE_PROJECT_DIR = $proj }
    Assert ($r.Code -eq 2 -and $r.Err -match 'sicurezza') 'JSON rotto: bloccato' $r
    $r = Invoke-Hook 'guard_paths.ps1' '{"tool_name":"Write","tool_input":{}}' @{ CLAUDE_PROJECT_DIR = $proj }
    Assert ($r.Code -eq 2) 'percorso assente: bloccato' $r

    # ---------------------------------------------------------------- stop_gate
    Write-Host '== stop_gate =='
    $git = (Get-Command git -ErrorAction SilentlyContinue).Source
    if (-not $git) { $git = 'C:\Users\xokol\claudio\strumenti\git\cmd\git.exe' }
    & $git init -q $proj 2>&1 | Out-Null
    & $git -C $proj config user.email 'test@example.invalid'
    & $git -C $proj config user.name 'test'
    Set-Content -LiteralPath (Join-Path $proj 'README.md') -Value 'prova'
    & $git -C $proj add -A
    & $git -C $proj commit -q -m init 2>&1 | Out-Null

    $runners = Join-Path $work 'runners'
    New-Item -ItemType Directory -Path $runners | Out-Null
    $mark = Join-Path $work 'runs.txt'
    $childPidFile = Join-Path $work 'child.pid'
    Set-Content -LiteralPath (Join-Path $runners 'ok.ps1') -Value @"
Add-Content -LiteralPath '$mark' -Value ok
Write-Output 'QUALITY GATE: OK'
exit 0
"@
    Set-Content -LiteralPath (Join-Path $runners 'fail.ps1') -Value @"
Add-Content -LiteralPath '$mark' -Value fail
Write-Output 'SCRIPT ERROR: res://src/x.gd:3 identificatore sconosciuto'
Write-Output 'QUALITY GATE: FALLITO (unit=3 smoke=0 golden=0)'
exit 1
"@
    Set-Content -LiteralPath (Join-Path $runners 'hang.ps1') -Value @"
Add-Content -LiteralPath '$mark' -Value hang
`$c = Start-Process -FilePath '$shell' -ArgumentList '-NoProfile','-Command','Start-Sleep 120' -PassThru -NoNewWindow
Set-Content -LiteralPath '$childPidFile' -Value `$c.Id
Start-Sleep 120
"@
    function Get-Runs { if (Test-Path -LiteralPath $mark) { return @(Get-Content -LiteralPath $mark).Count } return 0 }
    $qa = Join-Path $work 'qa'
    function Invoke-Stop([string]$Runner, [hashtable]$Env = @{}, [string]$Json = $null) {
        if (-not $Json) { $Json = @{ hook_event_name = 'Stop'; cwd = $proj; stop_hook_active = $false } | ConvertTo-Json -Compress }
        $e = @{ CLAUDE_PROJECT_DIR = $proj; RITMO_QA_ROOT = $qa; RITMO_GATE_RUNNER = (Join-Path $runners $Runner) }
        foreach ($k in $Env.Keys) { $e[$k] = $Env[$k] }
        return Invoke-Hook 'stop_gate.ps1' $Json $e
    }
    $gdFile = Join-Path $proj 'x.gd'
    $state = Join-Path $proj '.git\ritmo-gate.json'
    $lock = Join-Path $proj '.git\ritmo-gate.lock'

    $r = Invoke-Stop 'ok.ps1'
    Assert ($r.Code -eq 0 -and (Get-Runs) -eq 0) 'nessun file di gioco cambiato: runner non avviato' $r

    Set-Content -LiteralPath (Join-Path $proj 'note.md') -Value 'solo documentazione'
    $r = Invoke-Stop 'ok.ps1'
    Assert ($r.Code -eq 0 -and (Get-Runs) -eq 0) 'solo .md cambiato: runner non avviato' $r

    Set-Content -LiteralPath $gdFile -Value 'extends RefCounted'
    $r = Invoke-Stop 'ok.ps1' @{} (@{ cwd = $proj; stop_hook_active = $true } | ConvertTo-Json -Compress)
    Assert ($r.Code -eq 0 -and (Get-Runs) -eq 0) 'stop_hook_active: nessuna ricorsione' $r

    $r = Invoke-Stop 'ok.ps1' @{ RITMO_SKIP_GATE = '1' }
    Assert ($r.Code -eq 0 -and (Get-Runs) -eq 0) 'RITMO_SKIP_GATE=1: runner non avviato' $r

    $r = Invoke-Stop 'ok.ps1'
    Assert ($r.Code -eq 0 -and (Get-Runs) -eq 1 -and (Test-Path $state)) 'successo: exit 0 e impronta salvata' $r
    Assert (-not (Test-Path $lock)) 'lock rimosso dopo il successo'

    $r = Invoke-Stop 'ok.ps1'
    Assert ($r.Code -eq 0 -and (Get-Runs) -eq 1) 'impronta invariata: runner non rieseguito' $r

    Add-Content -LiteralPath $gdFile -Value 'var x: int = 1'
    $r = Invoke-Stop 'fail.ps1'
    Assert ($r.Code -eq 2 -and $r.Err -match 'SCRIPT ERROR' -and $r.Err -match 'FALLITO' -and (Get-Runs) -eq 2) 'fallimento: exit 2 ed errore su stderr' $r

    $r = Invoke-Stop 'fail.ps1'
    Assert ($r.Code -eq 2 -and $r.Err -match 'stesso stato' -and (Get-Runs) -eq 2) 'fallimento memorizzato: riportato senza rieseguire' $r

    Add-Content -LiteralPath $gdFile -Value 'var y: int = 2'
    $before = Get-Date
    $r = Invoke-Stop 'hang.ps1' @{ RITMO_GATE_TIMEOUT_S = '4' }
    $elapsed = ((Get-Date) - $before).TotalSeconds
    Assert ($r.Code -eq 2 -and $r.Err -match 'timeout' -and $elapsed -lt 30) "processo bloccato: timeout ed exit 2 ($([int]$elapsed) s)" $r
    Start-Sleep -Milliseconds 500
    $childAlive = $false
    if (Test-Path $childPidFile) {
        $cid = [int](Get-Content -LiteralPath $childPidFile -Raw).Trim()
        $childAlive = $null -ne (Get-Process -Id $cid -ErrorAction SilentlyContinue)
        if ($childAlive) { Stop-Process -Id $cid -Force -ErrorAction SilentlyContinue }
    }
    Assert ((Test-Path $childPidFile) -and -not $childAlive) 'timeout: terminato anche il processo figlio'
    Assert (-not (Test-Path $lock)) 'lock rimosso dopo il timeout'

    Add-Content -LiteralPath $gdFile -Value 'var z: int = 3'
    Set-Content -LiteralPath $lock -Value $PID -NoNewline
    $runsBefore = Get-Runs
    $r = Invoke-Stop 'ok.ps1'
    Assert ($r.Code -eq 0 -and $r.Err -match 'in corso' -and (Get-Runs) -eq $runsBefore) 'lock di un gate attivo: gate saltato' $r
    Assert (Test-Path $lock) 'lock altrui non rimosso'

    $dead = 0
    foreach ($candidate in 999990..999999) { if (-not (Get-Process -Id $candidate -ErrorAction SilentlyContinue)) { $dead = $candidate; break } }
    Set-Content -LiteralPath $lock -Value $dead -NoNewline
    $r = Invoke-Stop 'ok.ps1'
    Assert ($r.Code -eq 0 -and (Get-Runs) -eq $runsBefore + 1 -and -not (Test-Path $lock)) 'lock di un processo terminato: rimosso e gate eseguito' $r

    # ---------------------------------------------------------------- session_brief
    Write-Host '== session_brief =='
    $r = Invoke-Hook 'session_brief.ps1' (@{ hook_event_name = 'SessionStart'; source = 'compact'; cwd = $proj } | ConvertTo-Json -Compress) @{ CLAUDE_PROJECT_DIR = $proj }
    $n = @($r.Out -split "`n" | Where-Object { $_.Trim() }).Count
    Assert ($r.Code -eq 0 -and $n -ge 5 -and $n -le 8 -and $r.Out -match 'branch' -and $r.Out -match 'SongClock') "promemoria di $n righe" $r
    $r = Invoke-Hook 'session_brief.ps1' '' @{}
    Assert ($r.Code -eq 0 -and $r.Out -match 'Timing') 'promemoria anche senza input' $r
} finally {
    Remove-Item -LiteralPath $work -Recurse -Force -ErrorAction SilentlyContinue
}

Write-Host "=== hook: $script:passes passati, $script:failures falliti ==="
if ($script:failures -gt 0) { exit 1 }
exit 0
