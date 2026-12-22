# Test autonomi degli hook di Claude Code. Usano JSON sintetico, runner finti e un repository git
# temporaneo: non toccano file reali del progetto e non avviano Godot.
# Uso: powershell -NoProfile -ExecutionPolicy Bypass -File .claude\hooks\tests\test_hooks.ps1
$ErrorActionPreference = 'Continue'
$hooks = Split-Path -Parent $PSScriptRoot
$shell = (Get-Process -Id $PID).Path
$utf8 = New-Object System.Text.UTF8Encoding $false
$script:failures = 0
$script:passes = 0

# Ogni hook ha un limite proprio: un hook bloccato deve far fallire il test, non bloccarlo.
function Invoke-Hook([string]$Script, [string]$Stdin, [hashtable]$Env = @{}, [int]$TimeoutS = 60) {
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
    if (-not $p.WaitForExit($TimeoutS * 1000)) {
        & taskkill.exe /T /F /PID $p.Id 2>&1 | Out-Null
        return [pscustomobject]@{ Code = -1; Out = ''; Err = "hook bloccato oltre $TimeoutS s" }
    }
    $p.WaitForExit()
    return [pscustomobject]@{ Code = $p.ExitCode; Out = $outTask.Result; Err = $errTask.Result }
}

function Assert([bool]$Condition, [string]$Name, $Result = $null) {
    if ($Condition) { $script:passes++; Write-Host "  ok    $Name"; return }
    $script:failures++
    Write-Host "  FAIL  $Name"
    if ($Result) { Write-Host "        exit=$($Result.Code) err=$($Result.Err.Trim()) out=$($Result.Out.Trim())" }
}

# Il setup deve riuscire per intero: un ambiente incompleto non può produrre successi.
function Invoke-Setup([scriptblock]$Block, [string]$What) {
    try { & $Block } catch { Write-Host "SETUP FALLITO ($What): $($_.Exception.Message)"; exit 3 }
}
function Invoke-Git([string[]]$GitArgs) {
    & $script:git @GitArgs 2>&1 | Out-Null
    if ($LASTEXITCODE -ne 0) { throw "git $($GitArgs -join ' ') exit $LASTEXITCODE" }
}

$work = Join-Path ([System.IO.Path]::GetTempPath()) ('ritmo-hooktest-' + [guid]::NewGuid().ToString('N'))
$proj = Join-Path $work 'ritmo4k'
Invoke-Setup { New-Item -ItemType Directory -Path $proj -ErrorAction Stop | Out-Null } 'cartella temporanea'

try {
    # ---------------------------------------------------------------- guard_paths
    Write-Host '== guard_paths =='
    function Invoke-Guard([string]$Path, [hashtable]$Env = @{}, [string]$Tool = 'Edit', [string]$Key = 'file_path') {
        $json = @{ tool_name = $Tool; cwd = $proj; tool_input = @{ $Key = $Path } } | ConvertTo-Json -Compress
        $e = @{ CLAUDE_PROJECT_DIR = $proj }
        foreach ($k in $Env.Keys) { $e[$k] = $Env[$k] }
        return Invoke-Hook 'guard_paths.ps1' $json $e
    }
    function Invoke-GuardJson([string]$Json) { return Invoke-Hook 'guard_paths.ps1' $Json @{ CLAUDE_PROJECT_DIR = $proj } }

    foreach ($ok in @('src/core/x.gd', 'docs/a.md', '.envrc', 'songs/a/a.osu', "$proj\src\ui\y.tscn", 'tests/fixtures/k/r.json',
                      'tests/unit/replay.json', 'C:\Users\x\progetti\file con spazi.gd', 'src/città/menù.gd')) {
        $r = Invoke-Guard $ok
        Assert ($r.Code -eq 0) "consentito: $ok" $r
    }
    foreach ($bad in @('.env', '.env.local', 'config/.env.production', 'SONGS\A\B.WAV', '../worktrees/qa/x.ogg',
                       'assets/sfx/clap.mp3', 'tests/fixtures/k/r.replay.json', 'tests/fixtures/r.replay.json', 'src/../.env',
                       "$proj\songs\x\x.FLAC", '/c/Users/someone/.env', 'tests/fixtures/.replay.json', 'tests/fixtures/a/.replay.json',
                       'songs/a.wav.', 'songs/città/brano.opus')) {
        $r = Invoke-Guard $bad
        Assert ($r.Code -eq 2 -and $r.Err -match 'Bloccato') "vietato: $bad" $r
    }
    # Sintassi speciali di Windows (rilievo Codex 1 e 7).
    foreach ($bad in @('\\?\C:\tmp\a.wav::$DATA', '\\?\C:\tmp\.env::$DATA', '\\?\UNC\localhost\share\.env::$DATA',
                       '\\.\C:\tmp\a.txt', 'C:\tmp\a.wav:stream', 'a.txt:nascosto', 'tests/fixtures/s/CHART~1.JSO')) {
        $r = Invoke-Guard $bad
        Assert ($r.Code -eq 2 -and $r.Err -match 'Bloccato') "sintassi speciale bloccata: $bad" $r
    }
    # Payload ambigui o malformati (rilievo Codex 9).
    $r = Invoke-GuardJson '{"tool_name":"NotebookEdit","tool_input":{"file_path":"safe.txt","notebook_path":".env"}}'
    Assert ($r.Code -eq 2) 'percorsi in conflitto: controllati entrambi' $r
    $r = Invoke-GuardJson '{"tool_name":"Edit","tool_input":{"file_path":[".env","a.txt"]}}'
    Assert ($r.Code -eq 2) 'file_path come array: bloccato' $r
    $r = Invoke-GuardJson '{"tool_name":"Write","tool_input":{"file_path":123}}'
    Assert ($r.Code -eq 2) 'file_path numerico: bloccato' $r
    $r = Invoke-GuardJson '{non json'
    Assert ($r.Code -eq 2 -and $r.Err -match 'sicurezza') 'JSON rotto: bloccato' $r
    $r = Invoke-GuardJson '{"tool_name":"Write","tool_input":{}}'
    Assert ($r.Code -eq 2) 'percorso assente: bloccato' $r
    $r = Invoke-Guard 'songs/demo/demo.ipynb' @{} 'NotebookEdit' 'notebook_path'
    Assert ($r.Code -eq 0) 'NotebookEdit: notebook_path consentito' $r

    # Autorizzazione: '*' dentro una cartella, '**' anche sotto, caratteri letterali (rilievo 8).
    $allow = @(
        @('songs/a/a.wav', 'songs/a/*.wav', 0), @('songs/b/b.wav', 'songs/a/*.wav', 2),
        @('songs/a/sub/x.wav', 'songs/a/*.wav', 2), @('songs/a/sub/x.wav', 'songs/a/**', 0),
        @('songs/a/track1.wav', 'songs/a/track[1].wav', 2), @('songs/a/track[1].wav', 'songs/a/track[1].wav', 0),
        @('songs/a/test.wav', 'songs/a/__ritmo_star__.wav', 2), @('songs/a/x.wav', 'songs/../songs/a/*.wav', 2),
        @('songs/a/a.wav', ' ; songs/x.wav ; songs/a/a.wav', 0), @('songs/a/a.wav', 'songs/<a>|"/x.wav', 2))
    foreach ($case in $allow) {
        $r = Invoke-Guard $case[0] @{ RITMO_ALLOW_PROTECTED = $case[1] }
        Assert ($r.Code -eq $case[2]) "autorizzazione '$($case[1])' su $($case[0]) -> $($case[2])" $r
    }

    # Junction: il percorso richiesto sembra innocuo, la destinazione reale è una fixture.
    $real = Join-Path $proj 'tests\fixtures'
    Invoke-Setup { New-Item -ItemType Directory -Path $real -Force -ErrorAction Stop | Out-Null
                   New-Item -ItemType Junction -Path (Join-Path $proj 'dati') -Target $real -ErrorAction Stop | Out-Null } 'junction'
    $r = Invoke-Guard 'dati/r.replay.json'
    Assert ($r.Code -eq 2 -and $r.Err -match 'replay') 'junction verso tests/fixtures: bloccato' $r
    $r = Invoke-Guard 'dati/note.md'
    Assert ($r.Code -eq 0) 'junction verso file non protetto: consentito' $r
    cmd.exe /c rmdir (Join-Path $proj 'dati') | Out-Null
    Remove-Item -LiteralPath (Join-Path $proj 'tests') -Recurse -Force

    # ---------------------------------------------------------------- guard_command
    Write-Host '== guard_command =='
    function Invoke-Cmd([string]$Command, [hashtable]$Env = @{}, [string]$Tool = 'Bash') {
        $json = @{ tool_name = $Tool; tool_input = @{ command = $Command } } | ConvertTo-Json -Compress
        return Invoke-Hook 'guard_command.ps1' $json $Env
    }
    foreach ($ok in @('ls songs/*/*.wav', 'git diff --stat', 'grep -rn wav src > /dev/null', 'cat .envrc > out.txt',
            'godot --headless 2>&1 | grep FAIL', 'Get-Content songs\a\a.osu', 'git log -- tests/unit/render/golden',
            'echo ciao > note.txt', 'rm build/tmp.txt')) {
        $r = Invoke-Cmd $ok
        Assert ($r.Code -eq 0) "comando consentito: $ok" $r
    }
    foreach ($bad in @('rm songs/a/a.wav', 'echo x > .env', 'Remove-Item songs\b\b.OGG', 'mv a.mp3 b.mp3',
            'sed -i s/a/b/ tests/fixtures/k/r.replay.json', 'git checkout -- tests/unit/render/golden/a.png',
            'Set-Content .env.local x', 'cp nuovo.wav songs/a/a.wav', 'ffmpeg -i a.wav -y b.wav')) {
        $r = Invoke-Cmd $bad
        Assert ($r.Code -eq 2 -and $r.Err -match 'protetto') "comando bloccato: $bad" $r
    }
    $r = Invoke-Cmd 'Remove-Item songs\b\b.ogg' @{} 'PowerShell'
    Assert ($r.Code -eq 2) 'PowerShell: bloccato come Bash' $r
    $r = Invoke-Cmd 'rm songs/a/a.wav' @{ RITMO_ALLOW_PROTECTED = 'songs/**' }
    Assert ($r.Code -eq 0) 'RITMO_ALLOW_PROTECTED: consentito' $r
    $r = Invoke-Hook 'guard_command.ps1' '{non json'
    Assert ($r.Code -eq 1) 'errore interno: avviso senza blocco (exit 1)' $r

    # ---------------------------------------------------------------- pre-commit
    Write-Host '== pre-commit =='
    $script:git = (Get-Command git -ErrorAction SilentlyContinue).Source
    if (-not $script:git) { $script:git = 'C:\Users\xokol\claudio\strumenti\git\cmd\git.exe' }
    $pc = Join-Path $work 'precommit'
    $hookFile = Join-Path (Split-Path -Parent $hooks) '..\.githooks\pre-commit'
    Invoke-Setup {
        New-Item -ItemType Directory -Path $pc -ErrorAction Stop | Out-Null
        Push-Location $pc
        Invoke-Git @('init', '-q')
        Invoke-Git @('config', 'user.email', 'test@example.invalid')
        Invoke-Git @('config', 'user.name', 'test')
        Invoke-Git @('config', 'core.hooksPath', (Resolve-Path (Split-Path -Parent $hookFile)).Path)
        Pop-Location
    } 'repository per il pre-commit'
    function Invoke-Commit([string]$File, [hashtable]$Env = @{}) {
        Push-Location $pc
        try {
            $dir = Split-Path -Parent $File
            if ($dir) { New-Item -ItemType Directory -Force -Path $dir | Out-Null }
            [System.IO.File]::WriteAllText((Join-Path $pc $File), [guid]::NewGuid().ToString())
            & $script:git add -- $File 2>&1 | Out-Null
            foreach ($k in $Env.Keys) { Set-Item "env:$k" $Env[$k] }
            & $script:git commit -q -m prova 2>&1 | Out-Null
            $code = $LASTEXITCODE
            foreach ($k in $Env.Keys) { Remove-Item "env:$k" }
            & $script:git reset -q --hard 2>&1 | Out-Null
            return $code
        } finally { Pop-Location }
    }
    Assert ((Invoke-Commit 'src/a.gd') -eq 0) 'pre-commit: file normale consentito'
    Assert ((Invoke-Commit 'songs/x/x.wav') -ne 0) 'pre-commit: audio bloccato'
    Assert ((Invoke-Commit '.env.local') -ne 0) 'pre-commit: .env bloccato'
    Assert ((Invoke-Commit 'tests/unit/render/golden/m.png') -ne 0) 'pre-commit: golden bloccato'
    Assert ((Invoke-Commit 'tests/fixtures/k/r.replay.json') -ne 0) 'pre-commit: replay bloccato'
    Assert ((Invoke-Commit 'songs/x/y.ogg' @{ RITMO_ALLOW_PROTECTED = '1' }) -eq 0) 'pre-commit: sblocco esplicito'

    # ---------------------------------------------------------------- stop_gate
    Write-Host '== stop_gate =='
    $script:git = (Get-Command git -ErrorAction SilentlyContinue).Source
    if (-not $script:git) { $script:git = 'C:\Users\xokol\claudio\strumenti\git\cmd\git.exe' }
    $runners = Join-Path $work 'runners'
    $mark = Join-Path $work 'runs.txt'
    $childPidFile = Join-Path $work 'child.pid'
    Invoke-Setup {
        Invoke-Git @('init', '-q', $proj)
        Invoke-Git @('-C', $proj, 'config', 'user.email', 'test@example.invalid')
        Invoke-Git @('-C', $proj, 'config', 'user.name', 'test')
        Set-Content -LiteralPath (Join-Path $proj 'README.md') -Value 'prova' -ErrorAction Stop
        Invoke-Git @('-C', $proj, 'add', '-A')
        Invoke-Git @('-C', $proj, 'commit', '-q', '-m', 'init')
        New-Item -ItemType Directory -Path $runners -ErrorAction Stop | Out-Null
        Set-Content -LiteralPath (Join-Path $runners 'ok.ps1') -ErrorAction Stop -Value @"
Add-Content -LiteralPath '$mark' -Value ok
Write-Output 'QUALITY GATE: OK'
exit 0
"@
        Set-Content -LiteralPath (Join-Path $runners 'fail.ps1') -ErrorAction Stop -Value @"
Add-Content -LiteralPath '$mark' -Value fail
Write-Output 'SCRIPT ERROR: res://src/x.gd:3 identificatore sconosciuto'
Write-Output 'QUALITY GATE: FALLITO (unit=3 smoke=0 golden=0)'
exit 1
"@
        Set-Content -LiteralPath (Join-Path $runners 'nogodot.ps1') -ErrorAction Stop -Value @"
Add-Content -LiteralPath '$mark' -Value nogodot
Write-Output 'Godot non trovato (imposta RITMO_GODOT)'
exit 2
"@
        Set-Content -LiteralPath (Join-Path $runners 'hang.ps1') -ErrorAction Stop -Value @"
Add-Content -LiteralPath '$mark' -Value hang
`$c = Start-Process -FilePath '$shell' -ArgumentList '-NoProfile','-Command','Start-Sleep 120' -PassThru -NoNewWindow
Set-Content -LiteralPath '$childPidFile' -Value `$c.Id
Start-Sleep 120
"@
    } 'repository e runner finti'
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
    $r = Invoke-Stop 'ok.ps1' @{} '{non json'
    Assert ($r.Code -eq 0 -and (Get-Runs) -eq 0) 'JSON di Stop illeggibile: nessuna esecuzione' $r

    $r = Invoke-Stop 'ok.ps1' @{ RITMO_SKIP_GATE = '1' }
    Assert ($r.Code -eq 0 -and (Get-Runs) -eq 0) 'RITMO_SKIP_GATE=1: runner non avviato' $r
    foreach ($bad in @('abc', '-1', '0', '1200')) {
        $r = Invoke-Stop 'ok.ps1' @{ RITMO_GATE_TIMEOUT_S = $bad }
        Assert ($r.Code -eq 2 -and $r.Err -match 'non valido' -and (Get-Runs) -eq 0) "timeout '$bad' rifiutato prima del runner" $r
    }

    $r = Invoke-Stop 'ok.ps1'
    Assert ($r.Code -eq 0 -and (Get-Runs) -eq 1 -and (Test-Path $state)) 'successo: exit 0 e impronta salvata' $r

    $r = Invoke-Stop 'ok.ps1'
    Assert ($r.Code -eq 0 -and (Get-Runs) -eq 1) 'impronta invariata: runner non rieseguito' $r

    # Stage e commit dello stesso contenuto non cambiano l'impronta (rilievo 5).
    Invoke-Git @('-C', $proj, 'add', 'x.gd')
    $r = Invoke-Stop 'ok.ps1'
    Assert ($r.Code -eq 0 -and (Get-Runs) -eq 1) 'solo stage: runner non rieseguito' $r
    Invoke-Git @('-C', $proj, 'commit', '-q', '-m', 'gd')
    $r = Invoke-Stop 'ok.ps1'
    Assert ($r.Code -eq 0 -and (Get-Runs) -eq 1) 'commit dello stato verificato: runner non rieseguito' $r

    # Un .gd cambiato e già committato (albero pulito) va comunque verificato.
    Add-Content -LiteralPath $gdFile -Value 'var c: int = 0'
    Invoke-Git @('-C', $proj, 'commit', '-q', '-am', 'cambia gd')
    $r = Invoke-Stop 'ok.ps1'
    Assert ($r.Code -eq 0 -and (Get-Runs) -eq 2) 'modifica committata prima dello Stop: verificata' $r

    # Rinomina verso un file non di gioco: l'insieme dei file di gioco cambia.
    Invoke-Git @('-C', $proj, 'mv', 'x.gd', 'x.md')
    $r = Invoke-Stop 'ok.ps1'
    Assert ($r.Code -eq 0 -and (Get-Runs) -eq 3) 'rinomina .gd -> .md: verificata' $r
    Invoke-Git @('-C', $proj, 'mv', 'x.md', 'x.gd')
    $r = Invoke-Stop 'ok.ps1'
    Assert ((Get-Runs) -eq 4) 'ripristino della rinomina: verificato' $r

    Add-Content -LiteralPath $gdFile -Value 'var x: int = 1'
    $r = Invoke-Stop 'fail.ps1'
    Assert ($r.Code -eq 2 -and $r.Err -match 'SCRIPT ERROR' -and $r.Err -match 'FALLITO' -and (Get-Runs) -eq 5) 'fallimento: exit 2 ed errore su stderr' $r

    $r = Invoke-Stop 'fail.ps1'
    Assert ($r.Code -eq 2 -and $r.Err -match 'stesso stato' -and (Get-Runs) -eq 5) 'fallimento dei test memorizzato: riportato senza rieseguire' $r

    Add-Content -LiteralPath $gdFile -Value 'var w: int = 4'
    $r = Invoke-Stop 'nogodot.ps1'
    Assert ($r.Code -eq 2 -and (Get-Runs) -eq 6) 'Godot assente: exit 2' $r
    $r = Invoke-Stop 'ok.ps1'
    Assert ($r.Code -eq 0 -and (Get-Runs) -eq 7) 'errore di ambiente non memorizzato: rieseguito' $r

    Add-Content -LiteralPath $gdFile -Value 'var y: int = 2'
    $before = Get-Date
    $r = Invoke-Stop 'hang.ps1' @{ RITMO_GATE_TIMEOUT_S = '4' }
    $elapsed = ((Get-Date) - $before).TotalSeconds
    Assert ($r.Code -eq 2 -and $r.Err -match 'timeout' -and $r.Err -match 'Processo terminato' -and $elapsed -lt 30) "processo bloccato: timeout ed exit 2 ($([int]$elapsed) s)" $r
    Start-Sleep -Milliseconds 500
    $childAlive = $false
    if (Test-Path $childPidFile) {
        $cid = [int](Get-Content -LiteralPath $childPidFile -Raw).Trim()
        $childAlive = $null -ne (Get-Process -Id $cid -ErrorAction SilentlyContinue)
        if ($childAlive) { Stop-Process -Id $cid -Force -ErrorAction SilentlyContinue }
    }
    Assert ((Test-Path $childPidFile) -and -not $childAlive) 'timeout: terminato anche il processo figlio'
    $runsBefore = Get-Runs
    $r = Invoke-Stop 'ok.ps1'
    Assert ($r.Code -eq 0 -and (Get-Runs) -eq $runsBefore + 1) 'timeout non memorizzato: stesso stato rieseguito' $r

    # Lock: un handle esclusivo aperto da un altro processo fa saltare il gate (rilievo 3).
    Add-Content -LiteralPath $gdFile -Value 'var z: int = 3'
    $held = [System.IO.File]::Open($lock, [System.IO.FileMode]::OpenOrCreate, [System.IO.FileAccess]::ReadWrite, [System.IO.FileShare]::None)
    $runsBefore = Get-Runs
    $r = Invoke-Stop 'ok.ps1'
    $held.Dispose()
    Assert ($r.Code -eq 0 -and $r.Err -match 'in corso' -and (Get-Runs) -eq $runsBefore) 'lock tenuto da un gate attivo: gate saltato' $r
    # Un file di lock rimasto da un processo terminato non blocca: nessun handle aperto.
    Set-Content -LiteralPath $lock -Value 999999 -NoNewline
    $r = Invoke-Stop 'ok.ps1'
    Assert ($r.Code -eq 0 -and (Get-Runs) -eq $runsBefore + 1) 'lock lasciato da un processo terminato: gate eseguito' $r

    # Errore di git: nessun successo silenzioso (rilievo 4).
    Add-Content -LiteralPath $gdFile -Value 'var k: int = 5'
    $index = Join-Path $proj '.git\index'
    Copy-Item -LiteralPath $index -Destination "$index.bak"
    [System.IO.File]::WriteAllBytes($index, [byte[]](1..64))
    $runsBefore = Get-Runs
    $r = Invoke-Stop 'ok.ps1'
    Copy-Item -LiteralPath "$index.bak" -Destination $index -Force
    Assert ($r.Code -eq 2 -and (Get-Runs) -eq $runsBefore) 'indice git corrotto: exit 2 senza eseguire' $r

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
