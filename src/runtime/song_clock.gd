## Orologio della canzone: tempo in ms nella scala della MAPPA (a rate 1,5 avanza 1,5× più veloce
## del tempo reale). Clock ibrido: tempo di sistema liscio, riallineato alla posizione audio
## (posizione + tempo dall'ultimo mix − latenza d'uscita − latenza FFT) con guardiano monotonico.
## La logica di correzione sta in ClockSmoother (pura e testata); qui solo il collegamento
## con AudioStreamPlayer e AudioServer.
## Interfaccia CONGELATA. Proprietario: Agent B.
class_name SongClock
extends Node

signal finished

## Preavviso prima del tempo di partenza (ms reali) quando si chiama start().
var lead_in_ms: float = 1500.0
## Offset audio globale+mappa (ms): positivo = giudizi e note più tardi.
var audio_offset_ms: float = 0.0

## Nome del bus creato da codice per "Mantieni intonazione" (AudioEffectPitchShift).
const PITCH_BUS := "MusicaPitch"
## FFT 1024: compromesso tra qualità del timbro e ritardo (docs/SPEC.md).
const PITCH_FFT := AudioEffectPitchShift.FFT_SIZE_1024
const PITCH_FFT_SAMPLES := 1024
const PITCH_OVERSAMPLING := 4

var _player: AudioStreamPlayer
var _smoother := ClockSmoother.new()
var _rate: float = 1.0
var _keep_pitch: bool = false
var _running: bool = false          # l'orologio avanza (o è in pausa)
var _paused: bool = false
var _audio_started: bool = false    # il player sta suonando la canzone
var _audio_done: bool = false       # la canzone è finita: il clock prosegue col tempo di sistema
var _has_stream: bool = false


func _init() -> void:
	# Creato subito (non in _ready) così load_stream/set_rate funzionano anche prima di add_child.
	_player = AudioStreamPlayer.new()
	_player.finished.connect(_on_player_finished)
	# Aggiornati prima degli altri nodi: chi legge time_ms() nel proprio _process trova il valore fresco.
	process_priority = -100


func _ready() -> void:
	add_child(_player)
	_apply_bus()


func load_stream(stream: AudioStream) -> void:
	_player.stop()
	_player.stream = stream
	_has_stream = stream != null
	_audio_started = false
	_audio_done = false


## Carica un file audio (res:// importato o file esterno mp3/ogg/wav). False se fallisce.
func load_path(path: String) -> bool:
	load_stream(AudioLoader.load_audio(path))
	return _has_stream


## Cambia la velocità. keep_pitch = true: il player accelera (e alzerebbe il tono), il bus
## dedicato con AudioEffectPitchShift riporta il tono all'originale (pitch_scale = 1/rate).
func set_rate(rate: float, keep_pitch: bool = false) -> void:
	_rate = clampf(rate, 0.05, 4.0)
	_keep_pitch = keep_pitch and not is_equal_approx(_rate, 1.0)
	_smoother.set_rate(_rate, Time.get_ticks_usec())
	_player.pitch_scale = _rate
	_apply_bus()


func get_rate() -> float:
	return _rate


func set_volume_linear(v: float) -> void:
	_player.volume_db = linear_to_db(maxf(v, 0.0001))


## Avvia dal tempo from_ms (scala mappa). Con with_lead_in il tempo parte da
## from_ms − lead_in_ms × rate: l'audio comincia quando il tempo arriva a 0 (o subito se > 0).
func start(from_ms: float = 0.0, with_lead_in: bool = true) -> void:
	var t0: float = from_ms - (lead_in_ms * _rate if with_lead_in else 0.0)
	_player.stop()
	_smoother.unfreeze(Time.get_ticks_usec())
	_smoother.reset(t0, Time.get_ticks_usec())
	_running = true
	_paused = false
	_audio_started = false
	_audio_done = false
	_start_audio_if_due(t0)


## Come start ma senza preavviso (anteprima nel Song Select).
func play(from_ms: float) -> void:
	start(from_ms, false)


func pause() -> void:
	if not _running or _paused:
		return
	_smoother.freeze(Time.get_ticks_usec())
	_paused = true
	_player.stream_paused = true


func resume() -> void:
	if not _paused:
		return
	_paused = false
	_smoother.unfreeze(Time.get_ticks_usec())
	_player.stream_paused = false


## Salta al tempo ms (scala mappa). Mantiene lo stato di pausa.
func seek(ms: float) -> void:
	var now: int = Time.get_ticks_usec()
	_smoother.reset(ms, now)
	_audio_done = false
	_audio_started = false
	_player.stop()
	if _running:
		_start_audio_if_due(ms)
		if _audio_started and _paused:
			_player.stream_paused = true


func stop() -> void:
	_smoother.freeze(Time.get_ticks_usec())
	_running = false
	_paused = false
	_audio_started = false
	_player.stop()


func is_playing() -> bool:
	return _running and not _paused


func is_paused() -> bool:
	return _paused


## Tempo della canzone in ms (scala mappa), con offset audio applicato.
## Calcolato al momento della chiamata: chiamarlo dentro _input dà il tempo dell'evento.
## L'offset è in ms REALI (latenza di cuffie e reazione, dalla calibrazione o dai Risultati,
## dove gli scarti sono già divisi per il rate): nella scala della mappa vale offset × rate.
func time_ms() -> float:
	# Fermo o in pausa il ClockSmoother è "congelato" e restituisce sempre lo stesso valore.
	return _smoother.time_at(Time.get_ticks_usec()) - audio_offset_ms * _rate


## Durata dell'audio in ms (0 se nessun audio).
func length_ms() -> float:
	return _player.stream.get_length() * 1000.0 if _has_stream else 0.0


## Latenza aggiunta dal pitch shift (secondi reali): FFT − passo (campioni) / mix rate.
static func pitch_shift_latency_s(mix_rate: float) -> float:
	var step: int = PITCH_FFT_SAMPLES / PITCH_OVERSAMPLING
	return float(PITCH_FFT_SAMPLES - step) / maxf(1.0, mix_rate)


func _process(_delta: float) -> void:
	if not _running or _paused:
		return
	var now: int = Time.get_ticks_usec()
	if not _audio_started:
		if not _audio_done:
			_start_audio_if_due(_smoother.predicted_at(now))
		return
	if not _player.playing:
		return
	# Posizione udibile: la posizione nello stream avanza a "rate", i tempi del mixer sono reali.
	var real_delay: float = AudioServer.get_time_since_last_mix() - _total_latency_s()
	var audio_ms: float = (_player.get_playback_position() + real_delay * _rate) * 1000.0
	_smoother.feed_audio(audio_ms, now)


func _total_latency_s() -> float:
	var lat: float = AudioServer.get_output_latency()
	if _keep_pitch:
		lat += pitch_shift_latency_s(AudioServer.get_mix_rate())
	return lat


func _start_audio_if_due(t: float) -> void:
	if not _has_stream or _audio_done:
		return
	# Il suono parte dagli altoparlanti dopo la latenza: facciamo partire il player un po' avanti.
	var lead: float = _total_latency_s() * 1000.0 * _rate
	if t + lead >= 0.0:
		var pos: float = maxf(0.0, t + lead) / 1000.0
		if _has_stream and pos >= _player.stream.get_length():
			_audio_done = true
			return
		_player.play(pos)
		_audio_started = true


func _on_player_finished() -> void:
	_audio_started = false
	_audio_done = true
	finished.emit()


## Musica su Master oppure sul bus con il pitch shift (creato da codice se manca).
func _apply_bus() -> void:
	if _player == null:
		return
	if _keep_pitch:
		var idx: int = ensure_pitch_bus()
		var fx: AudioEffectPitchShift = AudioServer.get_bus_effect(idx, 0) as AudioEffectPitchShift
		if fx != null:
			fx.pitch_scale = 1.0 / _rate
		_player.bus = PITCH_BUS
	else:
		_player.bus = "Master"


## Crea (una volta sola) il bus della musica con AudioEffectPitchShift. Restituisce l'indice.
static func ensure_pitch_bus() -> int:
	var idx: int = AudioServer.get_bus_index(PITCH_BUS)
	if idx >= 0:
		return idx
	AudioServer.add_bus()
	idx = AudioServer.bus_count - 1
	AudioServer.set_bus_name(idx, PITCH_BUS)
	AudioServer.set_bus_send(idx, "Master")
	var fx := AudioEffectPitchShift.new()
	fx.fft_size = PITCH_FFT
	fx.oversampling = PITCH_OVERSAMPLING
	AudioServer.add_bus_effect(idx, fx)
	return idx
