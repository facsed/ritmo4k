# PreToolUse per Edit, Write, MultiEdit e NotebookEdit: blocca i file protetti con exit 2.
# Protetti per decisione del Director: .env e .env.*, ogni file audio del checkout,
# tests/fixtures/**/*.replay.json. Lo sblocco è solo esplicito, tramite RITMO_ALLOW_PROTECTED
# impostata prima di avviare Claude: glob separati da ';', relativi alla radice del progetto o
# assoluti; '*' resta dentro una cartella, '**' attraversa le sottocartelle, '?' è un carattere.
# Ogni errore, anche nel caricamento delle dipendenze, termina con exit 2 (fail-closed):
# Claude Code non considera un blocco l'exit 1.
try {
    . "$PSScriptRoot/hook_common.ps1"

    $AudioPattern = '\.(wav|ogg|mp3|flac|opus|m4a)$'
    $ReplayPattern = '(^|/)tests/fixtures/(.+/)?[^/]*\.replay\.json$'

    function Get-ProtectionReason([string]$NormPath) {
        $name = ($NormPath -split '/')[-1]
        if ($name -eq '.env' -or $name -like '.env.*') { return 'file di ambiente (.env), può contenere chiavi' }
        if ($NormPath -match $AudioPattern) { return 'audio master (tutto l''audio del repository è protetto)' }
        if ($NormPath -match $ReplayPattern) { return 'replay protetto delle fixture (golden di regressione)' }
        return $null
    }

    # Sintassi che Windows interpreta in modo diverso dal testo: prefissi \\?\ e \\.\, flussi
    # alternativi (nome:flusso) e nomi brevi 8.3 (CHART~1.JSO). Non servono ai tool di Claude.
    function Get-SyntaxReason([string]$Raw) {
        $p = $Raw.Trim() -replace '\\', '/'
        if ($p -match '^//[?.]/') { return 'percorso con namespace speciale di Windows (\\?\ o \\.\)' }
        $rest = if ($p -match '^[a-zA-Z]:') { $p.Substring(2) } else { $p }
        if ($rest.Contains(':')) { return 'percorso con flusso alternativo o due punti nel nome' }
        foreach ($seg in ($p -split '/')) { if ($seg -match '~\d') { return 'nome breve 8.3, ambiguo' } }
        return $null
    }

    # Segue symlink e junction degli antenati esistenti: il file reale può essere protetto
    # anche se il percorso richiesto non lo sembra.
    function Resolve-HookLinks([string]$NormPath) {
        $current = $NormPath
        for ($hop = 0; $hop -lt 16; $hop++) {
            $parts = $current -split '/'
            $changed = $false
            $prefix = $parts[0]
            for ($i = 1; $i -lt $parts.Length; $i++) {
                $prefix = $prefix + '/' + $parts[$i]
                if (-not (Test-Path -LiteralPath $prefix)) { break }
                $item = Get-Item -LiteralPath $prefix -Force
                if (-not ($item.Attributes -band [System.IO.FileAttributes]::ReparsePoint)) { continue }
                $target = @($item.Target) | Select-Object -First 1
                if ([string]::IsNullOrWhiteSpace($target)) { continue }
                $base = Split-Path -Parent $prefix
                $resolved = ConvertTo-HookPath ([string]$target) $base
                $tail = if ($i + 1 -lt $parts.Length) { '/' + (($parts[($i + 1)..($parts.Length - 1)]) -join '/') } else { '' }
                $current = $resolved + $tail
                $changed = $true
                break
            }
            if (-not $changed) { return $current }
        }
        throw 'troppi collegamenti simbolici annidati'
    }

    function ConvertTo-GlobRegex([string]$Entry, [string]$ProjectDir) {
        $e = $Entry.Trim() -replace '\\', '/'
        if ($e -match '^/([a-zA-Z])/(.*)$') { $e = $Matches[1] + ':/' + $Matches[2] }
        if ($e -notmatch '^([a-zA-Z]:/|//)') { $e = (ConvertTo-HookPath $ProjectDir $ProjectDir) + '/' + $e.TrimStart('/') }
        $e = $e.ToLowerInvariant()
        # Niente '..', '.' o due punti fuori dall'unità: un glob ambiguo non autorizza nulla.
        if ($e -match '(^|/)\.{1,2}(/|$)' -or $e.Substring(2).Contains(':')) { return $null }
        $sb = New-Object System.Text.StringBuilder '^'
        for ($i = 0; $i -lt $e.Length; $i++) {
            $c = $e[$i]
            if ($c -eq '*') {
                if ($i + 1 -lt $e.Length -and $e[$i + 1] -eq '*') { [void]$sb.Append('.*'); $i++ }
                else { [void]$sb.Append('[^/]*') }
            } elseif ($c -eq '?') { [void]$sb.Append('[^/]') }
            else { [void]$sb.Append([regex]::Escape([string]$c)) }
        }
        [void]$sb.Append('$')
        return $sb.ToString()
    }

    function Test-Authorized([string[]]$Paths, [string]$ProjectDir) {
        if ([string]::IsNullOrWhiteSpace($env:RITMO_ALLOW_PROTECTED)) { return $false }
        $patterns = @()
        foreach ($entry in ($env:RITMO_ALLOW_PROTECTED -split ';')) {
            if ([string]::IsNullOrWhiteSpace($entry)) { continue }
            $rx = ConvertTo-GlobRegex $entry $ProjectDir
            if ($rx) { $patterns += $rx }
        }
        # Tutte le forme del percorso (richiesta e destinazione reale) devono essere autorizzate.
        foreach ($p in $Paths) {
            $ok = $false
            foreach ($rx in $patterns) { if ($p -match $rx) { $ok = $true; break } }
            if (-not $ok) { return $false }
        }
        return $true
    }

    # Ogni campo di percorso presente va controllato: un payload ambiguo non deve scegliere
    # il campo innocuo. I valori devono essere stringhe non vuote.
    function Get-CandidatePaths($ToolInput) {
        $found = @()
        foreach ($key in @('file_path', 'notebook_path', 'path')) {
            $prop = if ($null -ne $ToolInput) { $ToolInput.PSObject.Properties[$key] } else { $null }
            if ($null -eq $prop) { continue }
            if (-not ($prop.Value -is [string]) -or [string]::IsNullOrWhiteSpace($prop.Value)) { throw "campo $key non è un percorso valido" }
            $found += [string]$prop.Value
        }
        if ($found.Count -eq 0) { throw 'tool_input senza file_path o notebook_path' }
        return $found
    }

    $data = Read-HookInput
    $raws = Get-CandidatePaths (Get-HookProp $data 'tool_input')
    $base = Get-HookBase $data
    $projectDir = if ($env:CLAUDE_PROJECT_DIR) { $env:CLAUDE_PROJECT_DIR } else { $base }

    foreach ($raw in $raws) {
        $syntax = Get-SyntaxReason $raw
        if ($syntax) {
            Write-HookError "Bloccato: $raw usa un $syntax. Indica il percorso completo e ordinario del file."
            exit 2
        }
        $norm = ConvertTo-HookPath $raw $base
        $real = Resolve-HookLinks $norm
        $reason = Get-ProtectionReason $norm
        if ($null -eq $reason) { $reason = Get-ProtectionReason $real }
        if ($null -eq $reason) { continue }
        if (Test-Authorized @($norm, $real) $projectDir) { continue }
        Write-HookError ("Bloccato: $raw è un $reason. " +
            'Non modificarlo per far passare i test (AGENTS.md). ' +
            'Se la modifica è necessaria chiedi al Director, che può autorizzarla impostando ' +
            'RITMO_ALLOW_PROTECTED con il percorso prima di avviare Claude Code.')
        exit 2
    }
    exit 0
} catch {
    [Console]::Error.WriteLine("guard_paths: input non interpretabile o errore interno, modifica bloccata per sicurezza ($($_.Exception.Message)).")
    exit 2
}
