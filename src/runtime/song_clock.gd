## Orologio della canzone: tempo in ms nella scala della MAPPA (a rate 1,5 avanza 1,5× più veloce
## del tempo reale). Clock ibrido: tempo di sistema liscio, agganciato alla posizione audio
## (posizione + tempo dall'ultimo mix − latenza d'uscita − latenza FFT) da ClockSmoother, un filtro
## simmetrico puro e testato. Qui solo il collegamento con AudioStreamPlayer e AudioServer.
## Interfaccia CONGELATA (si aggiunge, non si toglie). Proprietario: Agent A Audio (v0.3).
##
## FORMULE DEGLI OFFSET (modello a 3 livelli, vedi OffsetConfig):
##   audio filtrato    = uscita di ClockSmoother (ms di brano, monotona)       → raw_time_ms()
##   tempo di giudizio = audio filtrato − audio_offset_ms × rate − map_offset_ms
##                       − (is_mp3 ? mp3_offset_ms : 0)                         → judge_time_ms()
##   tempo visivo      = tempo di giudizio − visual_offset_ms × rate            → visual_time_ms()
## audio_offset_ms (profilo del dispositivo) e visual_offset_ms sono in ms REALI, quindi si
## moltiplicano per il rate; map_offset_ms e mp3_offset_ms sono in ms di BRANO e non si scalano.
## Convenzione: POSITIVO = giudizi/note PIÙ TARDI (chi tocca in ritardo aumenta l'offset).
## time_ms() è il tempo di giudizio (alias storico di judge_time_ms()).
##
## CAMBIO DI DISPOSITIVO: ogni 0,5 s si controllano AudioServer.output_device e la latenza
## d'uscita; se il dispositivo cambia o la latenza si sposta di oltre 10 ms si emette
## device_changed (la partita va in pausa e Settings sceglie il profilo del nuovo dispositivo).
class_name SongClock
extends Node

signal finished
## Dispositivo d'uscita cambiato (nome nuovo e latenza d'uscita in ms).
signal device_changed(device_name: String, output_latency_ms: float)

## Preavviso prima del tempo di partenza (ms reali) quando si chiama start().
var lead_in_ms: float = 1500.0
## Offset del PROFILO DEL DISPOSITIVO AUDIO (ms reali, × rate). Positivo = giudizi più tardi.
var audio_offset_ms: float = 0.0
## Offset VISIVO dello schermo (ms reali, × rate). Positivo = note disegnate più tardi.
var visual_offset_ms: float = 0.0
## Offset della MAPPA (ms di brano, NON scalato col rate). Positivo = giudizi più tardi.
var map_offset_ms: float = 0.0
## Offset aggiuntivo per i file .mp3 (ms di brano, non scalato), usato solo se is_mp3.
var mp3_offset_ms: float = 0.0
## true se lo stream caricato è un MP3 (impostato da load_stream).
var is_mp3: bool = false
## Diagnostica opzionale (ClockDiagnostics): se presente riceve ogni campione audio.
var diagnostics: ClockDiagnostics = null

## Nome del bus creato da codice per "Mantieni intonazione" (AudioEffectPitchShift).
const PITCH_BUS := "MusicaPitch"
## Finestra FFT scelta misurando un accordo più colpi secchi registrati dal motore, sempre con
## sovracampionamento 16 (la vecchia 1024 × 4 dava un suono metallico e bassi confusi):
##  - rate sopra 1: 2048 campioni, artefatti a −64 dB a 1,5× e attacchi ancora netti;
##  - rate sotto 1: 4096. Il tono va alzato e con 2048 restavano a −10 dB a 0,75×; così −43 dB.
##    Gli attacchi si allargano di qualche ms, ma il brano è anche più lento.
const PITCH_FFT_FAST := 2048
const PITCH_FFT_SLOW := 4096
const PITCH_OVERSAMPLING := 16
## Sul telefono metà del calcolo: con 16 un blocco costa 8,8 ms su un PC e su un core lento può non
## finire nei 23 ms disponibili (1024 campioni a 44,1 kHz). Artefatti simulati a 1,05×: da −59 a −40 dB. Con 4 si sentirebbero.
const PITCH_OVERSAMPLING_MOBILE := 8
## Dopo play() i primi campioni sono poco affidabili (il mixer non ha ancora girato): si ignorano.
const SETTLE_USEC := 40_000
## Controllo del dispositivo audio ogni 0,5 s; cambio di latenza significativo oltre 10 ms.
const DEVICE_CHECK_USEC := 500_000
const DEVICE_LATENCY_CHANGE_MS := 10.0

var _player: AudioStreamPlayer
var _smoother := ClockSmoother.new()
var _reader := AudioPositionReader.new()
var _sample := PackedFloat64Array([0.0, 0.0])
var _rate: float = 1.0
var _keep_pitch: bool = false
var _running: bool = false          # l'orologio avanza (o è in pausa)
var _paused: bool = false
var _audio_started: bool = false    # il player sta suonando la canzone
var _audio_done: bool = false       # la canzone è finita: il clock prosegue col tempo di sistema
var _has_stream: bool = false
var _audio_start_usec: int = 0      # istante di play() (per l'assestamento)
var _next_device_check: int = 0
var _device_name: String = ""
var _device_latency_ms: float = -1.0


func _init() -> void:
	# Creato subito (non in _ready) così load_stream/set_rate funzionano anche prima di add_child.
	_player = AudioStreamPlayer.new()
	_player.finished.connect(_on_player_finished)
	# Aggiornati prima degli altri nodi: chi legge time_ms() nel proprio _process trova il valore fresco.
	process_priority = -100


func _ready() -> void:
	add_child(_player)
	_apply_bus()
	_device_name = AudioServer.output_device
	_device_latency_ms = AudioServer.get_output_latency() * 1000.0


func _exit_tree() -> void:
	_reader.close()


func load_stream(stream: AudioStream) -> void:
	_player.stop()
	_reader.follow(null)
	_player.stream = stream
	_has_stream = stream != null
	is_mp3 = stream is AudioStreamMP3
	_audio_started = false
	_audio_done = false


## Carica un file audio (res:// importato o file esterno mp3/ogg/wav). False se fallisce.
func load_path(path: String) -> bool:
	load_stream(AudioLoader.load_audio(path))
	return _has_stream


## Imposta tutti gli offset in un colpo (vedi formule in testa al file).
func configure_offsets(device_ms: float, visual_ms: float, map_ms: float, mp3_ms: float) -> void:
	audio_offset_ms = device_ms
	visual_offset_ms = visual_ms
	map_offset_ms = map_ms
	mp3_offset_ms = mp3_ms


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
	_audio_start_usec = Time.get_ticks_usec()  # anche dopo la pausa il mixer riparte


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
	_reader.follow(null)
	_running = false
	_paused = false
	_audio_started = false
	_player.stop()


func is_playing() -> bool:
	return _running and not _paused


func is_paused() -> bool:
	return _paused


## Audio filtrato SENZA offset (ms di brano). Serve alla calibrazione (fase "ascolto").
## Calcolato al momento della chiamata: chiamarlo dentro _input dà il tempo dell'evento.
func raw_time_ms() -> float:
	# Fermo o in pausa il ClockSmoother è "congelato" e restituisce sempre lo stesso valore.
	return _smoother.time_at(Time.get_ticks_usec())


## Offset totale sottratto all'audio filtrato per avere il tempo di giudizio (ms di brano).
func judge_offset_ms() -> float:
	return OffsetConfig.judge_offset_song_ms(audio_offset_ms, _rate, map_offset_ms, is_mp3, mp3_offset_ms)


## Tempo di GIUDIZIO in ms (scala mappa): quello da dare al ruleset e agli input.
## Calcolato al momento della chiamata: chiamarlo dentro _input dà il tempo dell'evento.
## (Le sottoclassi di prova ridefiniscono time_ms(): per questo judge_time_ms() passa da qui.)
func time_ms() -> float:
	return raw_time_ms() - judge_offset_ms()


## Tempo di giudizio di age_usec microsecondi fa: per gli eventi consegnati dopo che sono avvenuti.
func time_ms_ago(age_usec: int) -> float:
	return time_ms() - (float(age_usec) * 0.001 * _rate if is_playing() else 0.0)


## Tempo di giudizio (nome esplicito; identico a time_ms()).
func judge_time_ms() -> float:
	return time_ms()


## Tempo VISIVO: quello da dare ai playfield per disegnare le note.
func visual_time_ms() -> float:
	return visual_time_at(time_ms())


## Tempo visivo corrispondente a un tempo di giudizio già letto (stesso istante, niente seconda lettura).
func visual_time_at(judge_ms: float) -> float:
	return OffsetConfig.visual_time_ms(judge_ms, visual_offset_ms, _rate)


## Durata dell'audio in ms (0 se nessun audio).
func length_ms() -> float:
	return _player.stream.get_length() * 1000.0 if _has_stream else 0.0


## Diagnostica del filtro: correzione di frequenza (ppm), ultimo scarto (ms), resync fatti.
func filter_frequency_ppm() -> float:
	return _smoother.frequency_correction_ppm()


func filter_last_error_ms() -> float:
	return _smoother.last_error_ms()


func filter_resync_count() -> int:
	return _smoother.resync_count


## Campioni della finestra FFT per il rate dato.
static func pitch_fft_samples(rate: float) -> int:
	return PITCH_FFT_SLOW if rate < 1.0 else PITCH_FFT_FAST


## Latenza aggiunta dal pitch shift (secondi reali): un'intera finestra FFT. Misurata sul baricentro
## dei colpi a 48 kHz: 42,7 ms con 2048 campioni e 85,3 con 4096, a ogni rate.
static func pitch_shift_latency_s(mix_rate: float, rate: float) -> float:
	return float(pitch_fft_samples(rate)) / maxf(1.0, mix_rate)


func _process(_delta: float) -> void:
	var now: int = Time.get_ticks_usec()
	if now >= _next_device_check:
		_next_device_check = now + DEVICE_CHECK_USEC
		_check_device()
	if not _running or _paused:
		return
	if not _audio_started:
		if not _audio_done:
			_start_audio_if_due(_smoother.predicted_at(now))
		return
	if not _player.playing:
		return
	# La misura arriva da un altro thread, con il suo istante: qui non si aspetta mai il mixer.
	var stamp: int = _reader.take(_sample)
	if stamp - _audio_start_usec < SETTLE_USEC:
		return
	now = stamp
	var pos_s: float = _sample[0]
	var since2: float = _sample[1]
	var latency_s: float = _total_latency_s()
	# Posizione udibile: la posizione nello stream avanza a "rate", i tempi del mixer sono reali.
	var audio_ms: float = (pos_s + (since2 - latency_s) * _rate) * 1000.0
	_smoother.feed_audio(audio_ms, now)
	if diagnostics != null:
		diagnostics.record(now, pos_s * 1000.0, since2 * 1000.0, latency_s * 1000.0, audio_ms,
				_smoother.time_at(now), _smoother.last_error_ms(), _smoother.frequency_correction_ppm(), _rate)


func _check_device() -> void:
	var name: String = AudioServer.output_device
	var lat: float = AudioServer.get_output_latency() * 1000.0
	if _device_latency_ms < 0.0:
		_device_name = name
		_device_latency_ms = lat
		return
	if device_change_detected(_device_name, _device_latency_ms, name, lat):
		_device_name = name
		_device_latency_ms = lat
		device_changed.emit(name, lat)


## Regola del cambio di dispositivo: nome diverso o latenza spostata di oltre 10 ms.
static func device_change_detected(old_name: String, old_latency_ms: float, new_name: String, new_latency_ms: float) -> bool:
	return new_name != old_name or absf(new_latency_ms - old_latency_ms) > DEVICE_LATENCY_CHANGE_MS


func _total_latency_s() -> float:
	var lat: float = AudioServer.get_output_latency()
	if _keep_pitch:
		lat += pitch_shift_latency_s(AudioServer.get_mix_rate(), _rate)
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
		_reader.follow(_player.get_stream_playback())
		_audio_started = true
		_audio_start_usec = Time.get_ticks_usec()


func _on_player_finished() -> void:
	_reader.follow(null)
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
			var size: int = AudioEffectPitchShift.FFT_SIZE_4096 if _rate < 1.0 else AudioEffectPitchShift.FFT_SIZE_2048
			if fx.fft_size != size:  # assegnarla azzera i buffer: solo quando cambia davvero
				fx.fft_size = size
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
	fx.fft_size = AudioEffectPitchShift.FFT_SIZE_2048
	fx.oversampling = PITCH_OVERSAMPLING_MOBILE if OS.has_feature("mobile") else PITCH_OVERSAMPLING
	AudioServer.add_bus_effect(idx, fx)
	return idx
