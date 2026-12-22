# Esporta prima in una cartella nuova. Un PCK precedente non può convalidare un export fallito.
param([string]$OutputDirectory)
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$console = $env:RITMO_GODOT
if (!$console) { $console = Join-Path (Split-Path -Parent $root) 'strumenti/godot/Godot_v4.8-stable_win64_console.exe' }
$console = (Resolve-Path -LiteralPath $console).Path
$signed = Join-Path (Split-Path -Parent $console) 'Godot_v4.8-stable_win64.exe'
if ((Get-AuthenticodeSignature -FilePath $signed).Status -ne 'Valid') { throw 'Firma del motore non valida' }
if (!$OutputDirectory) { $OutputDirectory = Join-Path $root 'build/windows' }
$out = (New-Item -ItemType Directory -Force $OutputDirectory).FullName
$free = (Get-Item -LiteralPath $out).PSDrive.Free
if ($null -ne $free -and $free -lt 1GB) { throw 'Spazio insufficiente per staging e verifica. Scegliere -OutputDirectory su un altro volume.' }
$stage = (New-Item -ItemType Directory -Path (Join-Path $out ('qa-' + [guid]::NewGuid().ToString('N')))).FullName
$package = (New-Item -ItemType Directory -Path "$stage/package").FullName
$before = $env:APPDATA,$env:TEMP,$env:TMP
try {
    $env:APPDATA = (New-Item -ItemType Directory "$stage/profile").FullName
    $env:TEMP = (New-Item -ItemType Directory "$stage/tmp").FullName
    $env:TMP = $env:TEMP
    function Invoke-RitmoExport([string[]]$Options) {
        $log = & $console --headless --path $root @Options 2>&1
        if ($LASTEXITCODE -ne 0 -or ($log -match 'ERROR:|Parse Error')) {
            $log | Select-Object -Last 20
            throw 'Operazione Godot fallita'
        }
    }
    Invoke-RitmoExport -Options @('--import')
    Invoke-RitmoExport -Options @('--export-pack','Windows',"$package/Ritmo4K.pck")
    if ((Get-Item "$package/Ritmo4K.pck").Length -le 0) { throw 'PCK vuoto' }
    Copy-Item -LiteralPath $signed -Destination "$package/Ritmo4K.exe"
    Invoke-RitmoExport -Options @('--script','res://scripts/engine_license.gd','--',"$package/Godot-LICENSE.txt")
    $zip = "$stage/Ritmo4K-Windows-x64.zip"
    Compress-Archive -Path "$package/*" -DestinationPath $zip -CompressionLevel Fastest
    Expand-Archive -LiteralPath $zip -DestinationPath "$stage/verify"
    foreach ($file in 'Ritmo4K.exe','Ritmo4K.pck','Godot-LICENSE.txt') {
        if ((Get-FileHash "$package/$file").Hash -ne (Get-FileHash "$stage/verify/$file").Hash) { throw "Archivio non valido per $file" }
    }
    if ((Get-AuthenticodeSignature "$stage/verify/Ritmo4K.exe").Status -ne 'Valid') { throw 'Firma non valida dopo estrazione' }
    $launch = Start-Process -FilePath "$stage/verify/Ritmo4K.exe" -WorkingDirectory "$stage/verify" -ArgumentList '--headless --quit-after 90 --log-file user://boot.log' -WindowStyle Hidden -PassThru
    if (!$launch.WaitForExit(60000)) { $launch.Kill(); throw 'Timeout di avvio' }
    $boot = Get-Content "$env:APPDATA/Godot/app_userdata/Ritmo4K/boot.log" -Raw
    if ($launch.ExitCode -ne 0 -or $boot -notmatch 'Godot Engine' -or $boot -match 'ERROR:|Parse Error') { throw 'Avvio della build fallito' }
    Copy-Item "$package/*" -Destination $out -Force
    Copy-Item -LiteralPath $zip -Destination $out -Force
    Write-Output "Build verificata in $out"
    (Get-FileHash "$out/Ritmo4K-Windows-x64.zip").Hash
} finally {
    $env:APPDATA,$env:TEMP,$env:TMP = $before
    # Solo la directory creata da questa invocazione, mai l'output preesistente.
    if ((Split-Path -Parent $stage) -eq $out -and (Split-Path -Leaf $stage) -match '^qa-[0-9a-f]{32}$') {
        Remove-Item -LiteralPath $stage -Recurse -Force
    }
}
