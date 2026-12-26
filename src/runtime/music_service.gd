## Musica di sottofondo dei menu (autoload "MusicService").
## - Due deck (AudioStreamPlayer) con dissolvenza incrociata: cambiare brano non fa stacchi.
## - Rotazione per audio e cronologia di ascolto indipendente dai punteggi.
## - Priorità: gameplay e wizard dell'offset prendono l'esclusiva (acquire_exclusive) e la musica
##   sfuma e si ferma; al rilascio riparte dal punto esatto in cui si era fermata, a meno che
##   l'utente non l'avesse messa in pausa. Il Song Select prende anch'esso l'esclusiva: la sua
##   anteprima (sincronizzata col grafico) suona con il suo SongClock, e MusicService gli passa la
##   posizione (take_over) per continuare la stessa canzone senza ripartire.
## - App in background (Android/iOS): pausa. PC: pausa quando la finestra perde il focus, se
##   Settings.pause_music_on_unfocus. Con Settings.music_in_menus = false non suona mai.
## I controlli multimediali del sistema (notifica Android, Windows) non ci sono in v0.4: i segnali
## metadata_changed e playback_state_changed sono già quelli che servirebbero a un plugin nativo.
extends Node

enum Owner { HUB, SONG_SELECT, CALIBRATION_WIZARD, GAMEPLAY }

## Nuovo brano (info = null: nessun brano).
signal metadata_changed(info: BeatmapInfo)
signal playback_state_changed(playing: bool)
signal track_looped

const FADE_OUT_SEC := 0.12      ## all'arrivo di un'esclusiva
const CROSSFADE_SEC := 0.28     ## cambio di brano
const FADE_IN_SEC := 0.2        ## ripresa
## Attesa prima di riprendere dopo un rilascio: nei cambi di scena (Song Select → Gameplay) c'è un
## frame senza nessuna esclusiva, e la musica non deve "affacciarsi" per un istante.
const RESUME_DELAY_SEC := 0.25
const HISTORY_MAX := 20

var current: BeatmapInfo = null
var history: Array[String] = []   ## percorsi .osu, il più recente per primo
var history_index: int = 0
## Pausa chiesta dall'utente (pulsante del player): nessuna ripresa automatica.
var user_paused: bool = false

var _decks: Array[AudioStreamPlayer] = []
var _gain := PackedFloat32Array([0.0, 0.0])
var _target := PackedFloat32Array([0.0, 0.0])
var _fade_speed := PackedFloat32Array([1.0, 1.0])   # guadagno al secondo
var _active: int = 0                                 # deck del brano corrente
var _exclusive: Array[int] = []                      # Owner che hanno l'esclusiva
var _saved_pos_sec: float = 0.0                      # posizione al momento della pausa
var _system_paused: bool = false                     # app in background o finestra senza focus
var _resume_in: float = -1.0
var _load_gen: int = 0
var _load_task: int = -1
var _resource_path := ""
var _loaded_stream: AudioStream = null
enum QueueMode { MIX, RECENT, LIBRARY, REPEAT }
var queue_mode := QueueMode.MIX
var _running_gen := -1
var _active_path := ""
var _queue: Array[String] = []
var _played: Array[String] = []
var _cursor := -1
var _rng := RandomNumberGenerator.new()
var _failed := {}
var _dirty := true
var _results := false
var _hub_wanted: bool = false
## La libreria è cambiata: il brano corrente va riconciliato al prossimo ingresso nell'hub.
var _dirty_current: bool = false
var _meter_bus := StringName("RitmoMenuSpectrum_%d" % get_instance_id())
var _meter_users := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	Library.library_changed.connect(_library_changed)
	# Solo i due deck del menu, dopo le dissolvenze. Nessun effetto su Master o SongClock.
	AudioServer.add_bus()
	var bus := AudioServer.bus_count - 1
	AudioServer.set_bus_name(bus, _meter_bus)
	AudioServer.set_bus_send(bus, &"Master")
	var analyzer := AudioEffectSpectrumAnalyzer.new()
	analyzer.fft_size = AudioEffectSpectrumAnalyzer.FFT_SIZE_1024
	analyzer.buffer_length = 0.15
	AudioServer.add_bus_effect(bus, analyzer)
	AudioServer.set_bus_effect_enabled(bus, 0, false)
	for i in 2:
		var p := AudioStreamPlayer.new()
		p.bus = _meter_bus
		p.volume_db = -80.0
		p.finished.connect(_on_finished.bind(i))
		add_child(p)
		_decks.append(p)
	if Settings.has_signal("changed"):
		Settings.changed.connect(_on_setting_changed)


func _exit_tree() -> void:
	_collect_load()
	_loaded_stream = null
	for deck in _decks:
		deck.stop()
		deck.stream = null
	var bus := AudioServer.get_bus_index(_meter_bus)
	if bus > 0:
		AudioServer.remove_bus(bus)


# ------------------------------------------------------------------ API

## Le card possono sovrapporsi durante una transizione tra schermate.
func listen_spectrum(enable: bool) -> void:
	_meter_users = maxi(0, _meter_users + (1 if enable else -1))
	var bus := AudioServer.get_bus_index(_meter_bus)
	if bus > 0:
		AudioServer.set_bus_effect_enabled(bus, 0, _meter_users > 0)


func menu_spectrum() -> AudioEffectSpectrumAnalyzerInstance:
	var bus := AudioServer.get_bus_index(_meter_bus)
	if bus <= 0 or _meter_users == 0:
		return null
	return AudioServer.get_bus_effect_instance(bus, 0) as AudioEffectSpectrumAnalyzerInstance

## L'hub vuole la musica: riprende il brano corrente o carica il più recente della cronologia.
func enter_hub() -> void:
	_hub_wanted = true
	_results = false
	if _dirty:
		rebuild_history()
	# Dopo una riscansione il brano corrente può essere stato rimosso o sostituito: un brano
	# rimosso non deve restare nella card (né suonare); uno sostituito aggiorna i metadati.
	if current != null and _dirty_current:
		_dirty_current = false
		var now: BeatmapInfo = Library.find_by_path(current.osu_path)
		if now == null:
			current = null
			_load_gen += 1  # un caricamento in corso del brano rimosso non va più applicato
		elif now.audio_path != current.audio_path:
			play_map(now)  # stessa mappa, audio diverso: va caricato il nuovo
			return
		elif now != current:
			current = now
			metadata_changed.emit(current)
	if current == null or _failed.has(current.audio_path):
		_advance()
	else:
		_update_playback()


func show_result(info: BeatmapInfo) -> void:
	if info == null:
		return
	_results = true
	_hub_wanted = true
	_dirty = true
	play_map(info, info.safe_preview_time_ms())


func set_queue_mode(mode: int) -> void:
	queue_mode = mode
	_played.resize(_cursor + 1)
	_dirty = true
	_failed.clear()
	if current == null:
		enter_hub()


func _library_changed() -> void:
	_dirty = true
	_dirty_current = true
	_failed.clear()


func play_map(info: BeatmapInfo, from_ms: float = -1.0) -> void:
	if info == null:
		return
	_load_gen += 1
	var start := maxf(0.0, from_ms if from_ms >= 0.0 else float(info.safe_preview_time_ms())) / 1000.0
	current = info
	metadata_changed.emit(current)
	if info.audio_path == "":
		_unavailable()
		return
	if _active_path == info.audio_path and _decks[_active].stream != null:
		if from_ms >= 0.0 or not _decks[_active].playing:
			_seek_active(_valid_start(start, _decks[_active].stream))
		_record(info)
		_update_playback()
		return
	_saved_pos_sec = start
	_fade(_active, 0.0, CROSSFADE_SEC)
	_request_load()


func _record(info: BeatmapInfo) -> void:
	if _cursor >= 0:
		var old := Library.find_by_path(_played[_cursor])
		if old != null and old.audio_path == info.audio_path:
			_played[_cursor] = info.osu_path
			return
	_played.resize(_cursor + 1)
	_played.append(info.osu_path)
	if _played.size() > HISTORY_MAX:
		_played.pop_front()
	_cursor = _played.size() - 1


func _valid_start(sec: float, stream: AudioStream) -> float:
	return sec if sec < stream.get_length() else 0.0


func toggle_pause() -> void:
	user_paused = not user_paused
	if not user_paused and current == null:
		enter_hub()
	_update_playback()


func next_history() -> void:
	_step_history(1)


func prev_history() -> void:
	_step_history(-1)


func is_playing() -> bool:
	return current != null and current.audio_path == _active_path and _decks[_active].playing and _target[_active] > 0.0


## Posizione del brano corrente in ms (anche in pausa: dove ripartirà).
func get_playback_time_ms() -> float:
	var p: AudioStreamPlayer = _decks[_active]
	if is_playing():
		return (p.get_playback_position() + AudioServer.get_time_since_last_mix()) * 1000.0
	return _saved_pos_sec * 1000.0


func get_length_ms() -> float:
	if current == null or current.audio_path != _active_path:
		return 0.0
	var s: AudioStream = _decks[_active].stream
	return s.get_length() * 1000.0 if s != null else 0.0


## Gameplay, wizard o Song Select prendono l'audio: la musica sfuma e si ferma.
func acquire_exclusive(owner: int) -> void:
	if not _exclusive.has(owner):
		_exclusive.append(owner)
	_resume_in = -1.0
	_update_playback()


## Rilascio. handoff_info / handoff_ms: il Song Select passa la canzone che stava suonando e dove
## era arrivato, così tornando all'hub la musica prosegue da lì.
func release_exclusive(owner: int, handoff_info: BeatmapInfo = null, handoff_ms: float = -1.0) -> void:
	_exclusive.erase(owner)
	if _exclusive.is_empty():
		_resume_in = RESUME_DELAY_SEC
	if handoff_info != null:
		_results = false
		_hub_wanted = true
		play_map(handoff_info, handoff_ms if handoff_ms >= 0.0 else handoff_info.safe_preview_time_ms())


## Song Select: se sta suonando la stessa canzone, restituisce la posizione (ms) da cui
## continuare l'anteprima; -1 altrimenti. In ogni caso prende l'esclusiva (crossfade verso
## l'anteprima: questa musica sfuma mentre il SongClock entra).
func take_over(audio_path: String, owner: int = Owner.SONG_SELECT) -> float:
	_results = false
	var pos: float = -1.0
	if current != null and current.audio_path == audio_path and audio_path != "" and is_playing():
		pos = get_playback_time_ms()
	if not _exclusive.has(owner):
		_exclusive.append(owner)
	_resume_in = -1.0
	# stessa canzone allo stesso punto: dissolvenza brevissima (due segnali uguali sommati
	# alzerebbero il volume); canzone diversa: crossfade vero mentre l'anteprima entra.
	_update_playback(0.06 if pos >= 0.0 else CROSSFADE_SEC)
	return pos


func has_exclusive_owner() -> bool:
	return not _exclusive.is_empty()


## Recenti e catalogo condividono una sola voce per audio, compresi SM/SSC.
func rebuild_history() -> void:
	_dirty = false
	var seen := {}
	history = []
	var candidates := [Settings.last_played_osu]
	var raw: Array = Game.load_scores_raw()
	raw.reverse()  # indice in ordine di registrazione, indipendente dall'orologio Guest
	for item: Dictionary in raw:
		candidates.append(item.get("osu_path", ""))
	for path: String in candidates:
		var info := Library.find_by_path(path)
		if info != null and info.audio_path != "" and not seen.has(info.audio_path):
			history.append(path)
			seen[info.audio_path] = true
			if history.size() >= HISTORY_MAX:
				break
	_queue = history.duplicate()
	if queue_mode == QueueMode.LIBRARY:
		_queue.clear()
		seen.clear()
	if queue_mode != QueueMode.RECENT or _queue.is_empty():
		var rest: Array[String] = []
		for info: BeatmapInfo in Library.get_all():
			if info.audio_path != "" and not seen.has(info.audio_path):
				rest.append(info.osu_path)
				seen[info.audio_path] = true
		# Generatore locale per non alterare la casualità della partita.
		for i in range(rest.size() - 1, 0, -1):
			var j := _rng.randi_range(0, i)
			var tmp := rest[i]
			rest[i] = rest[j]
			rest[j] = tmp
		_queue.append_array(rest)
	history_index = -1
	if current != null:
		for i in _queue.size():
			var entry := Library.find_by_path(_queue[i])
			if entry != null and entry.audio_path == current.audio_path:
				history_index = i
				break


func _step_history(dir: int) -> void:
	var i := _cursor + dir
	while i >= 0 and i < _played.size():
		var info := Library.find_by_path(_played[i])
		if info != null and not _failed.has(info.audio_path):
			_cursor = i
			play_map(info, info.safe_preview_time_ms())
			return
		i += dir
	if dir > 0:
		_advance()
	elif current != null:
		play_map(current, 0.0)


func _advance() -> void:
	if _dirty:
		rebuild_history()
	var single: BeatmapInfo
	for step in _queue.size():
		history_index = (history_index + 1) % _queue.size()
		var info := Library.find_by_path(_queue[history_index])
		if info == null or _failed.has(info.audio_path):
			continue
		if current != null and info.audio_path == current.audio_path:
			single = info
			continue
		play_map(info)
		return
	if single != null:
		play_map(single, 0.0)
		track_looped.emit()
	else:
		current = null
		_load_gen += 1
		_fade(_active, 0.0, FADE_OUT_SEC)
		metadata_changed.emit(null)
		playback_state_changed.emit(false)


func _unavailable() -> void:
	_failed[current.audio_path] = true
	if _results:
		_fade(_active, 0.0, FADE_OUT_SEC)
		playback_state_changed.emit(false)
	else:
		_advance()


## Un worker per volta. Se cambia la richiesta, si carica solo l'ultima.
func _request_load() -> void:
	if _load_task >= 0 or not _resource_path.is_empty() or current == null or not Settings.music_in_menus or current.audio_path == "":
		return
	var path := current.audio_path
	_running_gen = _load_gen
	# Il ResourceLoader gestisce le risorse importate. Ogni richiesta accettata
	# va raccolta una volta, anche se la selezione cambia o la scena si chiude.
	if ResourceLoader.exists(path) and ResourceLoader.load_threaded_request(path) == OK:
		_resource_path = path
		return
	_load_task = WorkerThreadPool.add_task(func() -> void:
		_loaded_stream = AudioLoader.load_audio(path))


func _collect_load() -> void:
	if not _resource_path.is_empty():
		_loaded_stream = ResourceLoader.load_threaded_get(_resource_path) as AudioStream
		_resource_path = ""
	elif _load_task >= 0:
		WorkerThreadPool.wait_for_task_completion(_load_task)
		_load_task = -1


func _process(delta: float) -> void:
	var ready_resource := not _resource_path.is_empty() and ResourceLoader.load_threaded_get_status(_resource_path) != ResourceLoader.THREAD_LOAD_IN_PROGRESS
	if ready_resource or (_load_task >= 0 and WorkerThreadPool.is_task_completed(_load_task)):
		_collect_load()
		# Prelevare il risultato prima di avviare un eventuale worker successivo.
		var stream := _loaded_stream
		_loaded_stream = null
		if _running_gen != _load_gen:
			if current != null and current.audio_path != _active_path:
				_request_load()
		elif stream == null or stream.get_length() <= 0.0:
			_unavailable()
		else:
			_record(current)
			var began: int = Time.get_ticks_usec()
			_start_on_new_deck(stream, _saved_pos_sec)
			SlowLog.add("avvio musica", began)
	if _resume_in >= 0.0:
		_resume_in -= delta
		if _resume_in < 0.0:
			_update_playback()
	# dissolvenze: guadagno lineare, convertito in dB
	var vol: float = clampf(Settings.music_volume, 0.0, 1.0)
	for i in 2:
		if _gain[i] != _target[i]:
			_gain[i] = move_toward(_gain[i], _target[i], _fade_speed[i] * delta)
		if _target[i] == 0.0 and _gain[i] <= 0.0 and _decks[i].playing:
			_decks[i].stop()
		_decks[i].volume_db = linear_to_db(clampf(_gain[i] * vol, 0.0001, 1.0))


func _start_on_new_deck(stream: AudioStream, from_sec: float) -> void:
	var old: int = _active
	_active = 1 - _active
	var p: AudioStreamPlayer = _decks[_active]
	p.stop()
	p.stream = stream
	_active_path = current.audio_path
	_saved_pos_sec = _valid_start(from_sec, stream)
	_gain[_active] = 0.0
	_fade(old, 0.0, CROSSFADE_SEC)
	_update_playback(CROSSFADE_SEC)


func seek_current(info: BeatmapInfo, ms: float) -> void:
	var duration := get_length_ms()
	if info == null or info != current or info.audio_path != _active_path or duration <= 0:
		return
	_seek_active(clampf(ms, 0, maxf(0, duration - 1)) / 1000.0)


func _seek_active(sec: float) -> void:
	_saved_pos_sec = sec
	if _decks[_active].playing:
		_decks[_active].seek(sec)


func _fade(deck: int, to: float, sec: float) -> void:
	_target[deck] = to
	_fade_speed[deck] = 1.0 / maxf(0.01, sec)


## Decide se il deck attivo deve suonare (e con che dissolvenza).
func _should_play() -> bool:
	return current != null and current.audio_path == _active_path and _hub_wanted and Settings.music_in_menus and not user_paused and not _system_paused \
			and _exclusive.is_empty() and _resume_in < 0.0 and _decks[_active].stream != null


func _update_playback(fade_out_sec: float = FADE_OUT_SEC) -> void:
	var was: bool = is_playing()
	var p: AudioStreamPlayer = _decks[_active]
	if _should_play():
		if not p.playing:
			p.play(_saved_pos_sec)
		_fade(_active, 1.0, FADE_IN_SEC if _gain[_active] <= 0.0 else CROSSFADE_SEC)
	else:
		if was:
			_saved_pos_sec = p.get_playback_position()
		_fade(_active, 0.0, fade_out_sec)
	if was != is_playing():
		playback_state_changed.emit(is_playing())


## Fine del brano: da capo (loop completo).
func _on_finished(deck: int) -> void:
	if deck != _active or _target[deck] <= 0.0 or not _should_play():
		return
	if not _results and queue_mode != QueueMode.REPEAT:
		_step_history(1)
		return
	_saved_pos_sec = 0.0
	_decks[deck].play(0.0)
	track_looped.emit()


func _on_setting_changed(key: String) -> void:
	if key == "music_in_menus":
		if Settings.music_in_menus and current != null and current.audio_path != _active_path:
			_request_load()
		_update_playback()


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_APPLICATION_PAUSED:
			_set_system_paused(true)
		NOTIFICATION_APPLICATION_RESUMED:
			_set_system_paused(false)
		NOTIFICATION_APPLICATION_FOCUS_OUT:
			if not OS.has_feature("mobile") and Settings.pause_music_on_unfocus:
				_set_system_paused(true)
		NOTIFICATION_APPLICATION_FOCUS_IN:
			if not OS.has_feature("mobile"):
				_set_system_paused(false)


func _set_system_paused(on: bool) -> void:
	if _system_paused == on:
		return
	_system_paused = on
	_update_playback()
