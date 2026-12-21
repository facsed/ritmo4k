# PreToolUse per Edit, Write, MultiEdit e NotebookEdit: blocca i file protetti con exit 2.
# Protetti per decisione del Director: .env e .env.*, ogni file audio del checkout,
# tests/fixtures/**/*.replay.json. Lo sblocco è solo esplicito, tramite RITMO_ALLOW_PROTECTED
# (glob separati da ';', relativi alla radice del progetto o assoluti) impostata prima di avviare Claude.
. "$PSScriptRoot/hook_common.ps1"

$AudioPattern = '\.(wav|ogg|mp3|flac|opus|m4a)$'
$ReplayPattern = '(^|/)tests/fixtures/(.+/)?[^/]+\.replay\.json$'

function Get-ProtectionReason([string]$NormPath) {
    $name = ($NormPath -split '/')[-1]
    if ($name -eq '.env' -or $name -like '.env.*') { return 'file di ambiente (.env), può contenere chiavi' }
    if ($NormPath -match $AudioPattern) { return 'audio master (tutto l''audio del repository è protetto)' }
    if ($NormPath -match $ReplayPattern) { return 'replay protetto delle fixture (golden di regressione)' }
    return $null
}

function Test-Authorized([string]$NormPath, [string]$ProjectDir) {
    if ([string]::IsNullOrWhiteSpace($env:RITMO_ALLOW_PROTECTED)) { return $false }
    foreach ($entry in ($env:RITMO_ALLOW_PROTECTED -split ';')) {
        if ([string]::IsNullOrWhiteSpace($entry)) { continue }
        # .NET Framework rifiuta * e ? in GetFullPath: segnaposto durante la normalizzazione.
        $masked = $entry.Replace('*', '__ritmo_star__').Replace('?', '__ritmo_qm__')
        $glob = (ConvertTo-HookPath $masked $ProjectDir).Replace('__ritmo_star__', '*').Replace('__ritmo_qm__', '?')
        if ($NormPath -like $glob) { return $true }
    }
    return $false
}

try {
    $data = Read-HookInput
    $toolInput = Get-HookProp $data 'tool_input'
    $path = Get-HookProp $toolInput 'file_path'
    if ([string]::IsNullOrWhiteSpace($path)) { $path = Get-HookProp $toolInput 'notebook_path' }
    if ([string]::IsNullOrWhiteSpace($path)) { throw 'tool_input senza file_path o notebook_path' }
    $base = Get-HookBase $data
    $norm = ConvertTo-HookPath ([string]$path) $base
    $projectDir = if ($env:CLAUDE_PROJECT_DIR) { $env:CLAUDE_PROJECT_DIR } else { $base }
} catch {
    # Fail-closed: senza un percorso affidabile non si può escludere un file protetto.
    Write-HookError "guard_paths: input non interpretabile, modifica bloccata per sicurezza ($($_.Exception.Message))."
    exit 2
}

try {
    $reason = Get-ProtectionReason $norm
    if ($null -eq $reason) { exit 0 }
    $authorized = Test-Authorized $norm $projectDir
} catch {
    # Un errore qui uscirebbe con 1, che Claude Code non considera un blocco: si chiude con 2.
    Write-HookError "guard_paths: errore nel controllo di $path, modifica bloccata per sicurezza ($($_.Exception.Message))."
    exit 2
}
if ($authorized) { exit 0 }

Write-HookError ("Bloccato: $path è un $reason. " +
    'Non modificarlo per far passare i test (AGENTS.md). ' +
    'Se la modifica è necessaria chiedi al Director, che può autorizzarla impostando ' +
    'RITMO_ALLOW_PROTECTED con il percorso prima di avviare Claude Code.')
exit 2
