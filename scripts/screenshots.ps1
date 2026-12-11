# Verifica visiva: apre le schermate principali in finestra e salva uno screenshot per ognuna.
# Uso:  powershell -ExecutionPolicy Bypass -File scripts\screenshots.ps1 [-Out cartella] [-Size 1280x720] [-Solo nome]
# Godot: variabile d'ambiente RITMO_GODOT, altrimenti cerca strumenti\godot risalendo le cartelle.
# Argomenti di debug usati (dopo "--"):
#   schermate UI:  --foto=<png> --size=LxA --azione=<...> --scheda=<n> --mappa=<osu> (Song Select)
#   gameplay:      --mappa=<osu> --autoplay --foto=<png> --foto-ms=<ms> --mouse-touch
#   risultati dopo una partita: gameplay con --autoplay e --foto SENZA --foto-ms: la partita
#   arriva alla fine e la schermata Risultati scatta la foto (dura quanto la canzone).
param(
    [string]$Out = "",
    [string]$Size = "1280x720",
    [string]$Solo = ""
)
$ErrorActionPreference = "Continue"
$root = Split-Path -Parent $PSScriptRoot
if (-not $Out) { $Out = Join-Path $env:TEMP "ritmo4k_foto" }
New-Item -ItemType Directory -Force $Out | Out-Null
$godot = $env:RITMO_GODOT
if (-not $godot) {
    $dir = $root
    while ($dir -and -not $godot) {
        $cand = Join-Path $dir "strumenti\godot\Godot_v4.8-stable_win64.exe"
        if (Test-Path $cand) { $godot = $cand }
        $dir = Split-Path -Parent $dir
    }
}
if (-not $godot) { Write-Host "Godot non trovato (imposta RITMO_GODOT)"; exit 2 }
$wh = $Size.Split("x")
$res = @("--resolution", "$($wh[0])x$($wh[1])")

$mania = "res://songs/ritmo_tenute_140/ritmo_tenute_140_note_lunghe.osu"
$taiko = "res://songs/ritmo_tamburo_160/ritmo_tamburo_160_tamburo.osu"
$hub = "res://src/ui/screens/main_hub.tscn"
$ss = "res://src/ui/screens/song_select.tscn"
$gp = "res://src/gameplay/gameplay_screen.tscn"
$set = "res://src/ui/screens/settings_screen.tscn"

# nome -> @(scena, argomenti utente)
$shots = [ordered]@{
    "hub"              = @($hub, @())
    "song_select_4k"   = @($ss, @("--mappa=$mania"))
    "song_select_tamburo" = @($ss, @("--mappa=$taiko"))
    "song_select_mod"  = @($ss, @("--mappa=$taiko", "--azione=mod"))
    "gameplay_4k"      = @($gp, @("--mappa=$mania", "--autoplay", "--foto-ms=14000"))
    "gameplay_tamburo" = @($gp, @("--mappa=$taiko", "--autoplay", "--foto-ms=13400"))
    "gameplay_tamburo_girandola" = @($gp, @("--mappa=$taiko", "--autoplay", "--foto-ms=15200"))
    "gameplay_pausa"   = @($gp, @("--mappa=$mania", "--autoplay", "--pausa-ms=6000"))
    "impostazioni_touch" = @($set, @("--scheda=2", "--mouse-touch"))
    "impostazioni_touch_tamburo" = @($set, @("--scheda=2", "--mouse-touch", "--azione=tamburo"))
    "risultati_4k"     = @($gp, @("--mappa=$mania", "--autoplay"))
    "risultati_tamburo" = @($gp, @("--mappa=$taiko", "--autoplay"))
}
foreach ($name in $shots.Keys) {
    if ($Solo -and $name -notlike "*$Solo*") { continue }
    $scene = $shots[$name][0]
    $png = (Join-Path $Out "$name.png").Replace("\", "/")
    $user = @("--foto=$png", "--size=$Size") + $shots[$name][1]
    Write-Host "== $name"
    $log = & $godot --path $root @res $scene -- @user 2>&1 | ForEach-Object { "$_" }
    $log | Where-Object { $_ -match "SCRIPT ERROR|ERROR:|foto|screenshot" } | ForEach-Object { "   $_" }
}
Write-Host "Foto in $Out"
