## Orologio della canzone: tempo in ms nella scala della MAPPA (a rate 1,5 avanza 1,5× più veloce
## del tempo reale). Clock ibrido: tempo di sistema liscio, riallineato alla posizione audio
## (posizione + tempo dall'ultimo mix − latenza) con guardiano monotonico.
## Interfaccia CONGELATA. Proprietario: Agent B. Versione base dell'Orchestrator (porting del Conductor del prototipo).
class_name SongClock
extends Node

signal finished

## Preavviso prima del tempo 0 (ms reali) quando si chiama start().
var lead_in_ms: float = 1500.0
## Offset audio globale+mappa (ms): positivo = giudizi e note più tardi.
var audio_offset_ms: float = 0.0

var _player: AudioStreamPlayer
var _rate: float = 1.0
var _time_ms: float = 0.0           # tempo mappa all'ultimo aggiornamento
var _last_usec: int = 0
var _running: bool = false          # l'orologio avanza
var _paused: bool = false
var _audio_started: bool = false
var _has_stream: bool = false


func _ready() -> void:
	_player = AudioStreamPlayer.new()
	add_child(_player)
	_player.finished.connect(func() -> void:
		_audio_started = false
		finished.emit())


func load_stream(stream: AudioStream) -> void:
	_player.stream = stream
	_has_stream = stream != null


## Carica un file audio (res:// importato o file esterno mp3/ogg/wav). False se fallisce.
func load_path(path: String) -> bool:
	load_stream(AudioLoader.load_audio(path))
	return _has_stream


func set_rate(rate: float, keep_pitch: bool = false) -> void:
	_rate = rate
	_player.pitch_scale = rate
	# TODO Agent B: keep_pitch con AudioEffectPitchShift su bus dedicato (pitch_scale = 1/rate).


func get_rate() -> float:
	return _rate


func set_volume_linear(v: float) -> void:
	_player.volume_db = linear_to_db(maxf(v, 0.0001))


## Avvia dal tempo from_ms (scala mappa) dopo il preavviso.
func start(from_ms: float = 0.0, with_lead_in: bool = true) -> void:
	_time_ms = from_ms - (lead_in_ms * _rate if with_lead_in else 0.0)
	_last_usec = Time.get_ticks_usec()
	_running = true
	_paused = false
	_audio_started = false
	_start_audio_if_due(from_ms)


## Come start ma senza preavviso (anteprima nel Song Select).
func play(from_ms: float) -> void:
	start(from_ms, false)


func pause() -> void:
	if not _running or _paused:
		return
	_advance()
	_paused = true
	_player.stream_paused = true


func resume() -> void:
	if not _paused:
		return
	_paused = false
	_last_usec = Time.get_ticks_usec()
	_player.stream_paused = false


func seek(ms: float) -> void:
	_time_ms = ms
	_last_usec = Time.get_ticks_usec()
	if _has_stream and ms >= 0.0:
		_player.play(ms / 1000.0)
		_player.stream_paused = _paused
		_audio_started = true
	else:
		_player.stop()
		_audio_started = false


func stop() -> void:
	_running = false
	_paused = false
	_audio_started = false
	_player.stop()


func is_playing() -> bool:
	return _running and not _paused


func is_paused() -> bool:
	return _paused


## Tempo della canzone in ms (scala mappa), con offset audio applicato.
func time_ms() -> float:
	var t: float = _time_ms
	if _running and not _paused:
		t += (Time.get_ticks_usec() - _last_usec) / 1000.0 * _rate
	return t - audio_offset_ms


## Durata dell'audio in ms (0 se nessun audio).
func length_ms() -> float:
	return _player.stream.get_length() * 1000.0 if _has_stream else 0.0


func _process(_delta: float) -> void:
	if not _running or _paused:
		return
	_advance()
	if not _audio_started:
		_start_audio_if_due(_time_ms)
		return
	var audio_ms: float = (_player.get_playback_position() + AudioServer.get_time_since_last_mix()
			- AudioServer.get_output_latency()) * 1000.0
	var diff: float = audio_ms - _time_ms
	if absf(diff) > 80.0 * _rate:
		_time_ms = audio_ms
	elif diff > 0.0:
		_time_ms += diff * 0.1   # guardiano monotonico: si corregge solo in avanti...
	else:
		_time_ms += diff * 0.05  # ...o molto piano all'indietro, senza mai tornare indietro nel frame


func _advance() -> void:
	var now: int = Time.get_ticks_usec()
	_time_ms += (now - _last_usec) / 1000.0 * _rate
	_last_usec = now


func _start_audio_if_due(t: float) -> void:
	if not _has_stream:
		return
	var lat: float = AudioServer.get_output_latency() * 1000.0 * _rate
	if t + lat >= 0.0:
		_player.play(maxf(0.0, t + lat) / 1000.0)
		_audio_started = true
