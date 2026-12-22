# Stop: esegue import, test unitari e smoke headless (run_tests.ps1 -NoGolden) quando i file di
# gioco sono cambiati rispetto all'ultimo esito registrato. Exit 2 con l'errore su stderr rimanda
# Claude al lavoro; stop_hook_active evita il ciclo.
# Variabili: RITMO_SKIP_GATE=1 salta il gate; RITMO_GATE_TIMEOUT_S (10..840, predefinito 600,
# sotto i 900 s del hook); RITMO_QA_ROOT cartella dei profili isolati; RITMO_GATE_RUNNER
# sostituisce il runner (solo test degli hook).
$GamePattern = '\.(gd|tscn|tres|gdshader|gdshaderinc)$|(^|/)project\.godot$'

function Exit-Gate([int]$Code, [string]$Message) {
    if ($Message) { [Console]::Error.WriteLine($Message) }
    exit $Code
}

try {
    . "$PSScriptRoot/hook_common.ps1"
    # In PS 5.1 con 'Stop' anche lo stderr di git diventerebbe un'eccezione: si controlla $LASTEXITCODE.
    $ErrorActionPreference = 'Continue'

    try { $data = Read-HookInput } catch {
        # Senza JSON non si sa se Claude sta già proseguendo per questo hook: niente ciclo.
        Exit-Gate 0 "Gate Stop saltato: input non interpretabile ($($_.Exception.Message))."
    }
    if ((Get-HookProp $data 'stop_hook_active') -eq $true) { exit 0 }
    if ($env:RITMO_SKIP_GATE -eq '1') { Exit-Gate 0 'Gate Stop saltato (RITMO_SKIP_GATE=1).' }

    $timeout = 600
    if ($env:RITMO_GATE_TIMEOUT_S) {
        $parsed = 0
        if (-not [int]::TryParse($env:RITMO_GATE_TIMEOUT_S, [ref]$parsed) -or $parsed -lt 1 -or $parsed -gt 840) {
            Exit-Gate 2 "Gate Stop: RITMO_GATE_TIMEOUT_S=$($env:RITMO_GATE_TIMEOUT_S) non valido (intero 1..840 s)."
        }
        $timeout = $parsed
    }

    $git = Get-HookGit
    if (-not $git) { Exit-Gate 0 'Gate Stop saltato: git non trovato.' }
    $base = Get-HookBase $data
    $root = [string](& $git -C $base rev-parse --show-toplevel 2>$null)
    if ($LASTEXITCODE -ne 0 -or -not $root.Trim()) { exit 0 }  # fuori da un repository: niente da verificare
    $root = $root.Trim()
    $gitDir = [string](& $git -C $root rev-parse --absolute-git-dir 2>$null)
    if ($LASTEXITCODE -ne 0 -or -not $gitDir.Trim()) { Exit-Gate 2 'Gate Stop: cartella .git non determinabile.' }
    $gitDir = [System.IO.Path]::GetFullPath($gitDir.Trim())
    if (-not (Test-Path -LiteralPath $gitDir -PathType Container)) { Exit-Gate 2 "Gate Stop: $gitDir non è una cartella." }
    $statePath = Join-Path $gitDir 'ritmo-gate.json'
    $lockPath = Join-Path $gitDir 'ritmo-gate.lock'

    # Elenco NUL-delimitato: percorsi con spazi o accenti restano intatti.
    function Get-GitList([string[]]$GitArgs) {
        $out = & $git -C $root -c core.quotepath=off @GitArgs
        if ($LASTEXITCODE -ne 0) { Exit-Gate 2 "Gate Stop: git $($GitArgs -join ' ') non riuscito (exit $LASTEXITCODE)." }
        # PS 5.1 con la console in UTF-8 può riportare un BOM in testa all'output nativo.
        return @((($out | Out-String) -split "`0") | ForEach-Object { $_.Trim("`r", "`n", [char]0xFEFF) } | Where-Object { $_ })
    }

    # Ci sono modifiche di gioco non registrate? Serve solo alla prima esecuzione, senza stato.
    $dirty = @(Get-GitList @('status', '--porcelain=v1', '-z', '--untracked-files=all', '--no-renames') |
        Where-Object { $_.Length -gt 3 -and $_.Substring(3) -match $GamePattern })

    # Impronta del contenuto: percorso e blob di ogni file di gioco presente, indipendente da
    # stage e commit. Rinomine ed eliminazioni cambiano l'insieme dei percorsi.
    $files = @(Get-GitList @('ls-files', '-z', '--cached', '--others', '--exclude-standard') |
        Where-Object { $_ -match $GamePattern } | Sort-Object -Unique |
        Where-Object { Test-Path -LiteralPath (Join-Path $root $_) -PathType Leaf })
    $blobs = @()
    if ($files.Count -gt 0) {
        # PS 5.1 antepone un BOM a ciò che passa in pipe a un comando nativo: i byte vanno
        # scritti direttamente sullo stdin di git.
        $psi = New-Object System.Diagnostics.ProcessStartInfo
        $psi.FileName = $git
        $psi.Arguments = "-C `"$root`" hash-object --stdin-paths"
        $psi.UseShellExecute = $false
        $psi.RedirectStandardInput = $true
        $psi.RedirectStandardOutput = $true
        $psi.RedirectStandardError = $true
        $psi.StandardOutputEncoding = $script:Utf8
        $hasher = [System.Diagnostics.Process]::Start($psi)
        $outTask = $hasher.StandardOutput.ReadToEndAsync()
        $errTask = $hasher.StandardError.ReadToEndAsync()
        $bytes = $script:Utf8.GetBytes(($files -join "`n") + "`n")
        $hasher.StandardInput.BaseStream.Write($bytes, 0, $bytes.Length)
        $hasher.StandardInput.Close()
        if (-not $hasher.WaitForExit(60000)) { $hasher.Kill(); Exit-Gate 2 'Gate Stop: git hash-object bloccato.' }
        $hasher.WaitForExit()
        $blobs = @($outTask.Result -split "`n" | Where-Object { $_.Trim() } | ForEach-Object { $_.Trim() })
        if ($hasher.ExitCode -ne 0 -or $blobs.Count -ne $files.Count) { Exit-Gate 2 "Gate Stop: git hash-object non riuscito. $($errTask.Result)" }
    }
    $sb = New-Object System.Text.StringBuilder
    for ($i = 0; $i -lt $files.Count; $i++) { [void]$sb.Append($files[$i]).Append("`t").Append($blobs[$i]).Append("`n") }
    $sha = [System.Security.Cryptography.SHA256]::Create()
    $fingerprint = [BitConverter]::ToString($sha.ComputeHash($script:Utf8.GetBytes($sb.ToString()))).Replace('-', '')

    function Read-GateState {
        if (-not (Test-Path -LiteralPath $statePath)) { return $null }
        try { return (Get-Content -LiteralPath $statePath -Raw -Encoding UTF8 | ConvertFrom-Json) } catch { return $null }
    }
    function Write-GateState([bool]$Ok, [string]$Log, [string]$Summary) {
        $json = @{ fingerprint = $fingerprint; ok = $Ok; log = $Log; summary = $Summary } | ConvertTo-Json
        $tmp = "$statePath.$PID.tmp"
        [System.IO.File]::WriteAllText($tmp, $json, $script:Utf8)
        if (Test-Path -LiteralPath $statePath) { [System.IO.File]::Replace($tmp, $statePath, [NullString]::Value) }
        else { [System.IO.File]::Move($tmp, $statePath) }
    }
    # Esito già noto per questa impronta: 0 se riuscito, 2 se fallito in modo deterministico.
    function Test-KnownResult {
        $state = Read-GateState
        if ($null -eq $state) {
            if ($dirty.Count -eq 0) { exit 0 }  # nessuno stato e nessuna modifica di gioco
            return
        }
        if ((Get-HookProp $state 'fingerprint') -ne $fingerprint) { return }
        if ((Get-HookProp $state 'ok') -eq $true) { exit 0 }
        Exit-Gate 2 ("Gate Stop ancora fallito sullo stesso stato (non rieseguito). " +
            "Log: $(Get-HookProp $state 'log')`n$(Get-HookProp $state 'summary')")
    }
    Test-KnownResult

    # Lock: handle esclusivo tenuto aperto per tutto il gate. Il sistema lo rilascia anche se
    # il processo muore, quindi non serve cancellare lock altrui.
    try {
        $lock = [System.IO.File]::Open($lockPath, [System.IO.FileMode]::OpenOrCreate, [System.IO.FileAccess]::ReadWrite, [System.IO.FileShare]::None)
    } catch [System.IO.IOException] {
        Exit-Gate 0 'Gate Stop saltato: un altro gate è in corso su questo checkout.'
    }
    try {
        $pidBytes = $script:Utf8.GetBytes([string]$PID)
        $lock.SetLength(0); $lock.Write($pidBytes, 0, $pidBytes.Length); $lock.Flush()
        Test-KnownResult  # un altro gate può aver appena registrato questo stesso stato

        $runner = if ($env:RITMO_GATE_RUNNER) { $env:RITMO_GATE_RUNNER } else { Join-Path $root 'scripts\run_tests.ps1' }
        if (-not $env:RITMO_QA_ROOT) {
            $env:RITMO_QA_ROOT = Join-Path (Split-Path -Parent $root) ('resonanceQA\hook\' + (Split-Path -Leaf $root))
        }
        $qaRoot = (New-Item -ItemType Directory -Force -Path $env:RITMO_QA_ROOT -ErrorAction Stop).FullName
        $stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
        $log = Join-Path $qaRoot "gate-$stamp-$PID.log"
        $errLog = Join-Path $qaRoot "gate-$stamp-$PID.err.log"
        $shell = (Get-Process -Id $PID).Path

        $started = Get-Date
        $proc = Start-Process -FilePath $shell -ArgumentList @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', "`"$runner`"", '-NoGolden') `
            -WorkingDirectory $root -NoNewWindow -PassThru -RedirectStandardOutput $log -RedirectStandardError $errLog -ErrorAction Stop
        $null = $proc.Handle  # PS 5.1: senza handle ExitCode resta vuoto dopo l'uscita
        $finished = $proc.WaitForExit($timeout * 1000)
        $seconds = [int]((Get-Date) - $started).TotalSeconds

        if (-not $finished) {
            # Termina anche Godot e gli altri figli del runner, poi verifica.
            & taskkill.exe /T /F /PID $proc.Id 2>&1 | Out-Null
            $killed = $proc.WaitForExit(10000)
            $note = if ($killed) { 'Processo terminato.' } else { "ATTENZIONE: il processo $($proc.Id) non risulta terminato, controllare Godot prima di un nuovo import." }
            # Un timeout può dipendere dalla macchina: non viene memorizzato come esito.
            Exit-Gate 2 "Gate Stop: timeout dopo $timeout s. $note Log: $log"
        }
        $proc.WaitForExit()
        $code = $proc.ExitCode
        $out = @()
        if (Test-Path -LiteralPath $log) { $out += @(Get-Content -LiteralPath $log -Encoding UTF8) }
        if (Test-Path -LiteralPath $errLog) { $out += @(Get-Content -LiteralPath $errLog -Encoding UTF8) }
        $ok = ($code -eq 0) -and (@($out | Where-Object { $_ -match 'QUALITY GATE: OK' }).Count -gt 0)

        if ($ok) {
            Write-GateState $true $log "OK in $seconds s"
            Exit-Gate 0 "Gate Stop: OK in $seconds s (golden escluso con -NoGolden). Log: $log"
        }

        $lines = New-Object System.Collections.Generic.List[string]
        $lines.Add("Gate Stop FALLITO (exit $code, $seconds s, golden escluso con -NoGolden). Correggi prima di chiudere il turno.")
        foreach ($l in @($out | Where-Object { $_ -match 'QUALITY GATE|IMPORT FALLITO|FALLITO|SCRIPT ERROR|Parse Error|ERROR:|non trovato' } | Select-Object -First 15)) { $lines.Add("  $l") }
        if ($lines.Count -eq 1) { foreach ($l in @($out | Select-Object -Last 10)) { $lines.Add("  $l") } }
        $lines.Add("Log completo: $log")
        $summary = $lines -join "`n"
        # Solo i fallimenti dei test (1) e dell'import (3) sono deterministici; il resto
        # (Godot assente = 2, crash) si riprova al prossimo Stop.
        if ($code -eq 1 -or $code -eq 3) { Write-GateState $false $log $summary }
        Exit-Gate 2 $summary
    } finally {
        $lock.Dispose()
    }
} catch {
    [Console]::Error.WriteLine("Gate Stop: errore interno ($($_.Exception.Message)).")
    exit 2
}
