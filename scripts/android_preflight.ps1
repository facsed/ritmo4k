# Diagnostica locale. Nessun export, installazione o modifica del dispositivo.
param([string]$Sdk, [string]$Jdk, [string]$Templates)
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$tools = Join-Path (Split-Path -Parent $root) 'strumenti'
if (!$Sdk) { $Sdk = Join-Path $tools 'android-sdk' }
if (!$Jdk) { $Jdk = Join-Path $tools 'jdk17' }
if (!$Templates) { $Templates = Join-Path $tools 'godot/editor_data/export_templates/4.8.stable' }

$issues = 0
function Show-RitmoCheck([string]$Label, [bool]$Ok) {
    if ($Ok) { Write-Output "OK  $Label" }
    else { Write-Warning "Non disponibile o incompleto: $Label"; $script:issues++ }
}
function Test-RitmoFile([string]$Path) {
    return [bool](Get-ChildItem -Path $Path -File -ErrorAction SilentlyContinue |
        Where-Object Length -gt 0 | Select-Object -First 1)
}

$free = (Get-Item -LiteralPath $root).PSDrive.Free
if ($null -eq $free) { Show-RitmoCheck 'Spazio libero' $false }
else {
    Write-Output ('Spazio libero sul volume del progetto: {0:N0} MiB' -f ($free / 1MB))
    if ($free -lt 1GB) { Write-Warning 'Spazio ridotto. Una build potrebbe esaurirlo.'; $issues++ }
}
$preset = (Get-Content (Join-Path $root 'export_presets.cfg') -Raw) -split '\[preset\.1\]'
if ($preset[0] -match '(?m)^platform="Android"') {
    foreach ($key in 'package/unique_name','version/name','version/code') {
        if ($preset[0] -match ('(?m)^' + $key + '="?([A-Za-z0-9._-]+)"?\s*$')) {
            Write-Output "$key = $($Matches[1])"
        } else { Show-RitmoCheck $key $false }
    }
    Write-Warning 'Il preset Android ordinario non garantisce isolamento. Usare un package QA distinto prima di installare.'
} else { Show-RitmoCheck 'Preset Android in posizione 0' $false }

$release = Get-Content (Join-Path $Jdk 'release') -Raw -ErrorAction SilentlyContinue
$java17 = $release -match '(?m)^JAVA_VERSION="17(?:\.|")'
Show-RitmoCheck 'JDK 17' ($java17 -and (Test-RitmoFile "$Jdk/bin/javac.exe"))
Show-RitmoCheck 'SDK Android, piattaforma' (Test-RitmoFile "$Sdk/platforms/*/android.jar")
Show-RitmoCheck 'SDK Android, build tools' (Test-RitmoFile "$Sdk/build-tools/*/apksigner.bat")
foreach ($kind in 'debug','release') {
    Show-RitmoCheck "Template Godot 4.8 $kind" (Test-RitmoFile "$Templates/android_$kind.apk")
}
$adb = Join-Path $Sdk 'platform-tools/adb.exe'
if (Test-RitmoFile $adb) {
    try {
        # ADB puo' avviare il daemon locale. Non riportare seriali, indirizzi o stderr.
        $devices = @(& $adb devices 2>&1 | ForEach-Object { "$_" })
        if ($LASTEXITCODE -ne 0) { throw 'ADB' }
        $ready = @($devices -match '^\S+\s+device\s*$').Count
        $blocked = @($devices -match '^\S+\s+(offline|unauthorized)\b').Count
        Write-Output "ADB: $ready autorizzati, $blocked offline o non autorizzati."
        if (!$ready) { Show-RitmoCheck 'Dispositivo autorizzato' $false }
        if ($ready + $blocked -gt 1) { Write-Warning 'Selezionare esplicitamente un dispositivo per le prove.' }
    } catch { Show-RitmoCheck 'Elenco dispositivi ADB' $false }
} else { Show-RitmoCheck 'ADB' $false }
if ($issues) { exit 1 }
exit 0
