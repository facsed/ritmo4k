#Requires -Version 7.0
param([string]$QaRoot = $env:RITMO_QA_ROOT, [string]$Skin, [ValidateRange(1,1800)][int]$TimeoutSeconds = 120)
$ErrorActionPreference = 'Stop'
if (!$IsWindows) { throw 'Questi scenari richiedono Windows.' }
$root = Split-Path -Parent $PSScriptRoot
$exe = $env:RITMO_GODOT
$parent = Split-Path -Parent $root
while (!$exe -and $parent) {
    $candidate = Join-Path $parent 'strumenti/godot/Godot_v4.8-stable_win64_console.exe'
    if (Test-Path -LiteralPath $candidate) { $exe = $candidate }
    $parent = Split-Path -Parent $parent
}
if (!$exe) { throw 'Impostare RITMO_GODOT.' }
if (!(Test-Path "$root/.godot/global_script_class_cache.cfg")) { throw 'Prima eseguire scripts/run_tests.ps1 per importare il progetto.' }
$exe = (Resolve-Path -LiteralPath $exe).Path
if (!$QaRoot) { $QaRoot = $env:TEMP }
$dir = (New-Item -ItemType Directory -Path (Join-Path $QaRoot ("playtest-" + [guid]::NewGuid().ToString('N')))).FullName
Write-Output "Sessione QA $dir"
$results = @()
function Invoke-RitmoScenario($Name,$Profile,$Scene,$Marker,$Options) {
    $env:APPDATA = (New-Item -ItemType Directory -Force "$dir/$Profile").FullName
    $watch = [Diagnostics.Stopwatch]::StartNew()
    $proc = Start-Process -FilePath $exe -WorkingDirectory $root -WindowStyle Hidden -PassThru -ArgumentList "--quit-after 6000 res://tests/smoke/$Scene.tscn $Options" -RedirectStandardOutput "$dir/$Name.log" -RedirectStandardError "$dir/$Name.err"
    $finished = $proc.WaitForExit($TimeoutSeconds * 1000)
    if (!$finished) { $proc.Kill($true) }
    $proc.WaitForExit()
    $lines = @(Get-Content "$dir/$Name.log","$dir/$Name.err")
    $ok = $finished -and $proc.ExitCode -eq 0 -and ($lines -match $Marker).Count -gt 0 -and !($lines -match 'SCRIPT ERROR|Parse Error|ERROR:|instances were leaked|still in use')
    $script:results += [pscustomobject]@{scenario=$Name;passed=$ok;exitCode=$proc.ExitCode;timeout=!$finished;ms=$watch.ElapsedMilliseconds}
    ConvertTo-Json -InputObject $script:results | Set-Content "$dir/report.json" -Encoding utf8
    Write-Output "$Name $ok"
}
$before = $env:APPDATA,$env:TEMP,$env:TMP
try {
    $env:TEMP = (New-Item -ItemType Directory "$dir/tmp").FullName
    $env:TMP = $env:TEMP
    Invoke-RitmoScenario 'home' 'astra-a1' 'skin_return_probe' 'A1 END failures=0' ''
    Invoke-RitmoScenario 'library' 'astra-a3' 'etterna_probe' 'A3 20k .*failures=0' ''
    foreach ($phase in 'write','read') {
        Invoke-RitmoScenario "settings-$phase" 'resonanceG5Probe' 'settings_roundtrip' "G5 $phase failed=false" "-- $phase"
    }
    if ($Skin) {
        $path = (Resolve-Path -LiteralPath $Skin).Path
        foreach ($size in '1280x720','1680x720','1024x768') {
            Invoke-RitmoScenario "ln-$size" 'ln-qa' 'ln_compare' 'F4 LN errori=0' "--resolution $size -- `"$path`" $size no-png"
        }
    } else { Write-Output 'LN saltato. Specificare -Skin con la cartella Bestfast.' }
} finally {
    $env:APPDATA,$env:TEMP,$env:TMP = $before
}
if ($results | Where-Object { !$_.passed }) { exit 1 }
exit 0
