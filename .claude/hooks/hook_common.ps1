# Funzioni condivise dagli hook di Claude Code per ritmo4k.
# Compatibili con Windows PowerShell 5.1 e PowerShell 7: su questo PC pwsh non è installato.
# Salvare in UTF-8 con BOM, altrimenti PS 5.1 legge gli accenti come ANSI.
Set-StrictMode -Version 2
$ErrorActionPreference = 'Stop'
$script:Utf8 = New-Object System.Text.UTF8Encoding $false
[Console]::OutputEncoding = $script:Utf8
# Process.Start usa la codifica di input della console per lo stdin dei figli: con UTF-8 "con BOM"
# il BOM finisce in testa ai dati (es. al primo percorso di git hash-object --stdin-paths).
try { [Console]::InputEncoding = $script:Utf8 } catch { }
# Testo inviato ai comandi nativi (es. git --stdin-paths): in PS 5.1 il predefinito è ASCII.
$OutputEncoding = $script:Utf8

# Legge stdin come byte e decodifica in UTF-8: [Console]::In in PS 5.1 usa la codepage OEM.
function Read-HookInput {
    $stdin = [Console]::OpenStandardInput()
    $buffer = New-Object System.IO.MemoryStream
    $stdin.CopyTo($buffer)
    $raw = $script:Utf8.GetString($buffer.ToArray()).TrimStart([char]0xFEFF)
    if ([string]::IsNullOrWhiteSpace($raw)) { throw 'input JSON vuoto' }
    return ($raw | ConvertFrom-Json)
}

function Write-HookError([string]$Message) {
    [Console]::Error.WriteLine($Message)
}

# Accesso sicuro con StrictMode: una proprietà assente restituisce $null invece di un errore.
function Get-HookProp($Object, [string]$Name) {
    if ($null -eq $Object) { return $null }
    $prop = $Object.PSObject.Properties[$Name]
    if ($null -eq $prop) { return $null }
    return $prop.Value
}

# Percorso assoluto, con barre in avanti, minuscolo e senza '..'.
# Accetta anche i percorsi Git Bash (/c/Users/...) che alcuni tool possono passare.
function ConvertTo-HookPath([string]$Path, [string]$Base) {
    $p = $Path.Trim() -replace '\\', '/'
    if ($p -match '^/([a-zA-Z])/(.*)$') { $p = $Matches[1] + ':/' + $Matches[2] }
    if (-not [System.IO.Path]::IsPathRooted($p)) {
        if ([string]::IsNullOrWhiteSpace($Base)) { throw "percorso relativo senza cartella di base: $Path" }
        $p = ($Base -replace '\\', '/').TrimEnd('/') + '/' + $p
    }
    $full = [System.IO.Path]::GetFullPath($p)
    return ($full -replace '\\', '/').ToLowerInvariant()
}

# Cartella di lavoro dell'evento: cwd del JSON, poi CLAUDE_PROJECT_DIR, poi la cartella corrente.
function Get-HookBase($Data) {
    $cwd = Get-HookProp $Data 'cwd'
    if (-not [string]::IsNullOrWhiteSpace($cwd)) { return [string]$cwd }
    if ($env:CLAUDE_PROJECT_DIR) { return $env:CLAUDE_PROJECT_DIR }
    return (Get-Location).Path
}

# Git dal PATH oppure dalla copia locale in ..\strumenti\git, come indicato in CLAUDE.md.
function Get-HookGit {
    $cmd = Get-Command git -ErrorAction SilentlyContinue
    if ($cmd) { return $cmd.Source }
    $dir = $PSScriptRoot
    while ($dir) {
        $cand = Join-Path $dir 'strumenti\git\cmd\git.exe'
        if (Test-Path -LiteralPath $cand -PathType Leaf) { return $cand }
        $dir = Split-Path -Parent $dir
    }
    return $null
}
