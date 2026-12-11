## Effetti sonori a bassa latenza (autoload "Sfx"): hitsound, click del metronomo, suoni UI.
## Interfaccia CONGELATA, proprietario: Agent B.
## - Suoni generati da SfxSynth all'avvio e tenuti in RAM (nessun file, nessun caricamento in partita).
## - Pool di AudioStreamPlayer usati a turno: fino a POOL_SIZE suoni sovrapposti (polifonia).
## - Warm-up: all'avvio suona del silenzio per "svegliare" il percorso audio (su Android il
##   primo suono altrimenti arriva in ritardo).
## - Volume da Settings.hitsound_volume; Settings.hitsounds_enabled spegne i suoni di gioco
##   (i suoni dell'interfaccia e il metronomo restano).
extends Node

const POOL_SIZE := 16
## Suoni di gioco: rispettano Settings.hitsounds_enabled.
const GAME_SOUNDS: Array[String] = ["don", "kat", "don_big", "kat_big", "hit", "combo_break"]

var _streams: Dictionary = {}          # nome -> AudioStreamWAV
var _players: Array[AudioStreamPlayer] = []
var _next: int = 0
var _enabled: bool = true


func _ready() -> void:
	for n in SfxSynth.NAMES:
		_streams[n] = SfxSynth.make(n)
	for i in POOL_SIZE:
		var p := AudioStreamPlayer.new()
		p.max_polyphony = 1
		add_child(p)
		_players.append(p)
	_warm_up()


## Nomi validi: "don", "kat", "don_big", "kat_big", "hit", "click", "ui_tap", "ui_back", "combo_break".
func play(sound_name: String, volume: float = 1.0) -> void:
	if not _enabled or _players.is_empty():
		return
	var s: AudioStreamWAV = _streams.get(sound_name) as AudioStreamWAV
	if s == null:
		push_warning("[Sfx] suono sconosciuto: " + sound_name)
		return
	if sound_name in GAME_SOUNDS and not Settings.hitsounds_enabled:
		return
	if sound_name.begins_with("ui_") and not Settings.ui_sounds_enabled:
		return
	var v: float = volume * Settings.hitsound_volume
	if v <= 0.001:
		return
	var p: AudioStreamPlayer = _players[_next]
	_next = (_next + 1) % _players.size()
	p.stream = s
	p.volume_db = linear_to_db(v)
	p.play()


## Interruttore generale (es. spento durante la calibrazione o nei test).
func set_enabled(enabled: bool) -> void:
	_enabled = enabled
	if not enabled:
		for p in _players:
			p.stop()


## All'uscita fermiamo i player: un suono ancora in riproduzione lascerebbe oggetti orfani.
func _exit_tree() -> void:
	for p in _players:
		p.stop()
		p.stream = null


func _warm_up() -> void:
	# Senza finestra (test headless) non serve, e il runner dei test uscirebbe a suono in corso.
	if DisplayServer.get_name() == "headless":
		return
	var silence: AudioStreamWAV = SfxSynth.make("silence")
	for p in _players:
		p.stream = silence
		p.volume_db = -60.0
		p.play()
