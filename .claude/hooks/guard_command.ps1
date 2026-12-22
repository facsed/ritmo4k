# PreToolUse per Bash e PowerShell: secondo livello, EURISTICO, della protezione dei file.
# Blocca (exit 2) un comando che nomina un file protetto (.env e .env.*, audio, replay delle
# fixture, immagini golden) insieme a un'operazione che scrive, sposta o cancella. Non può
# capire ogni comando: il livello che non si aggira è l'hook git pre-commit in .githooks/,
# che vale anche per Codex, Antigravity e le persone. Sblocco: RITMO_ALLOW_PROTECTED non vuota
# (impostata dal Director prima di avviare Claude Code).
# Un errore interno NON blocca (exit 1, solo avviso): un difetto dell'euristica non deve
# fermare ogni comando shell; la protezione vera resta nel pre-commit.
try {
    . "$PSScriptRoot/hook_common.ps1"

    $Protected = '(?i)(^|[\s"''/\\=(])\.env(\.[\w.-]+)?(?=$|[\s"'';|&)>])' +
        '|(?i)\.(wav|ogg|mp3|flac|opus|m4a)(?=$|[\s"'';|&)*>,])' +
        '|(?i)\.replay\.json' +
        '|(?i)tests[/\\]unit[/\\]render[/\\]golden'
    $Mutating = '(?i)(\brm\b|\brmdir\b|\bdel\b|\berase\b|Remove-Item|\bri\b|\bmv\b|Move-Item|\bmove\b|\bcp\b|Copy-Item|\bcopy\b|' +
        'Rename-Item|\bren\b|Set-Content|Add-Content|Clear-Content|Out-File|New-Item|\btee\b|\btruncate\b|\bdd\b|' +
        '\bsed\s+(-\w*\s+)*-i|\bperl\s+-\w*i|\bgit\s+(checkout|restore|rm|mv|reset|clean|stash)\b|' +
        '\bffmpeg\b|\bsox\b|WriteAll(Bytes|Text|Lines)|>)'

    $data = Read-HookInput
    $command = [string](Get-HookProp (Get-HookProp $data 'tool_input') 'command')
    if ([string]::IsNullOrWhiteSpace($command)) { exit 0 }
    if (-not [string]::IsNullOrWhiteSpace($env:RITMO_ALLOW_PROTECTED)) { exit 0 }
    # Redirezioni innocue: verso /dev/null, $null o tra flussi (2>&1) non scrivono file.
    $scan = $command -replace '\d?>>?\s*(/dev/null|\$null|NUL\b)', ' ' -replace '\d?>&\d', ' '
    if ($scan -match $Protected) {
        $hit = $Matches[0].Trim()
        if ($scan -match $Mutating) {
            Write-HookError ("Bloccato: il comando nomina un file protetto ($hit) e lo può modificare ($($Matches[0].Trim())). " +
                'Audio, .env, replay delle fixture e golden non si toccano per far passare i test (AGENTS.md). ' +
                'Se serve davvero chiedi al Director, che può impostare RITMO_ALLOW_PROTECTED prima di avviare Claude Code. ' +
                'Solo lettura (ls, cat, grep, git diff) passa.')
            exit 2
        }
    }
    exit 0
} catch {
    [Console]::Error.WriteLine("guard_command: errore interno, comando lasciato passare ($($_.Exception.Message)). Il pre-commit resta attivo.")
    exit 1
}
