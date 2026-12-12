## Musica di sottofondo dei menu (autoload "MusicService").
## - Due deck (AudioStreamPlayer) con dissolvenza incrociata: cambiare brano non fa stacchi.
## - Brano in loop completo; cronologia delle mappe giocate (precedente / successiva).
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
var _loaded_stream: AudioStream = null
var _loaded_for: BeatmapInfo = null
var _loaded_from_sec: float = 0.0
var _hub_wanted: bool = false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for i in 2:
		var p := AudioStreamPlayer.new()
		p.bus = "Master"
		p.volume_db = -80.0
		p.finished.connect(_on_finished.bind(i))
		add_child(p)
		_decks.append(p)
	if Settings.has_signal("changed"):
		Settings.changed.connect(_on_setting_changed)


func _exit_tree() -> void:
	if _load_task >= 0:
		WorkerThreadPool.wait_for_task_completion(_load_task)
		_load_task = -1


# ------------------------------------------------------------------ API

## L'hub vuole la musica: riprende il brano corrente o carica il più recente della cronologia.
func enter_hub() -> void:
	_hub_wanted = true
	rebuild_history()
	if current == null and not history.is_empty():
		var info: BeatmapInfo = _info_for(history[0])
		if info != null:
			history_index = 0
			play_map(info, -1.0)
			return
	_update_playback()


## Suona la mappa (audio del suo set). from_ms < 0 = dal PreviewTime.
func play_map(info: BeatmapInfo, from_ms: float = -1.0) -> void:
	if info == null:
		return
	var idx: int = history.find(info.osu_path)
	if idx >= 0:
		history_index = idx
	if current != null and current.audio_path == info.audio_path and _decks[_active].stream != null:
		current = info  # stessa canzone (altra difficoltà): niente da ricaricare
		metadata_changed.emit(current)
		if from_ms >= 0.0:
			_seek_active(from_ms / 1000.0)
		return
	current = info
	metadata_changed.emit(current)
	var start_sec: float = maxf(0.0, (from_ms if from_ms >= 0.0 else float(info.safe_preview_time_ms())) / 1000.0)
	_request_load(info, start_sec)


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
	return _decks[_active].playing and _target[_active] > 0.0


## Posizione del brano corrente in ms (anche in pausa: dove ripartirà).
func get_playback_time_ms() -> float:
	var p: AudioStreamPlayer = _decks[_active]
	if p.playing:
		return (p.get_playback_position() + AudioServer.get_time_since_last_mix()) * 1000.0
	return _saved_pos_sec * 1000.0


func get_length_ms() -> float:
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
	if handoff_info != null and handoff_ms >= 0.0 and Settings.music_in_menus:
		if current != null and current.audio_path == handoff_info.audio_path:
			current = handoff_info
			_saved_pos_sec = handoff_ms / 1000.0
			metadata_changed.emit(current)
		else:
			play_map(handoff_info, handoff_ms)
	if _exclusive.is_empty():
		_resume_in = RESUME_DELAY_SEC  # vedi RESUME_DELAY_SEC


## Song Select: se sta suonando la stessa canzone, restituisce la posizione (ms) da cui
## continuare l'anteprima; -1 altrimenti. In ogni caso prende l'esclusiva (crossfade verso
## l'anteprima: questa musica sfuma mentre il SongClock entra).
func take_over(audio_path: String, owner: int = Owner.SONG_SELECT) -> float:
	var pos: float = -1.0
	if current != null and current.audio_path == audio_path and audio_path != "" and _decks[_active].playing:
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


## Cronologia: ultime mappe giocate (Settings.last_played_osu e indice dei punteggi), presenti
## nella libreria, senza doppioni.
func rebuild_history() -> void:
	var seen: Dictionary = {}
	var out: Array[String] = []
	var known: Dictionary = {}
	for i: BeatmapInfo in Library.get_all():
		known[i.osu_path] = true
	var candidates: Array[String] = []
	if Settings.last_played_osu != "":
		candidates.append(Settings.last_played_osu)
	var raw: Array = Game.load_scores_raw()
	raw.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a.get("timestamp", 0)) > int(b.get("timestamp", 0)))
	for d: Dictionary in raw:
		candidates.append(String(d.get("osu_path", "")))
	for p in candidates:
		if p == "" or seen.has(p) or not known.has(p):
			continue
		seen[p] = true
		out.append(p)
		if out.size() >= HISTORY_MAX:
			break
	history = out
	if current != null:
		history_index = maxi(0, history.find(current.osu_path))


# ------------------------------------------------------------------ interni

func _info_for(osu_path: String) -> BeatmapInfo:
	for i: BeatmapInfo in Library.get_all():
		if i.osu_path == osu_path:
			return i
	return null


func _step_history(dir: int) -> void:
	if history.is_empty():
		rebuild_history()
	if history.is_empty():
		return
	history_index = posmod(history_index + dir, history.size())
	var info: BeatmapInfo = _info_for(history[history_index])
	if info != null:
		user_paused = false
		play_map(info, -1.0)


## Carica l'audio su un thread (un .ogg lungo decodificato sul main thread farebbe scattare
## l'interfaccia). Il contatore di generazione scarta i caricamenti superati da uno più recente.
func _request_load(info: BeatmapInfo, start_sec: float) -> void:
	_load_gen += 1
	var gen: int = _load_gen
	var path: String = info.audio_path
	if path == "":
		return
	if _load_task >= 0:
		WorkerThreadPool.wait_for_task_completion(_load_task)
	_loaded_stream = null
	_loaded_for = info
	_loaded_from_sec = start_sec
	_load_task = WorkerThreadPool.add_task(func() -> void:
		var s: AudioStream = AudioLoader.load_audio(path)
		if gen == _load_gen:
			_loaded_stream = s)


func _process(delta: float) -> void:
	if _load_task >= 0 and WorkerThreadPool.is_task_completed(_load_task):
		WorkerThreadPool.wait_for_task_completion(_load_task)
		_load_task = -1
		if _loaded_stream != null and _loaded_for == current:
			_start_on_new_deck(_loaded_stream, _loaded_from_sec)
		_loaded_stream = null
	if _resume_in >= 0.0:
		_resume_in -= delta
		if _resume_in < 0.0:
			_update_playback()
	# dissolvenze: guadagno lineare, convertito in dB
	var vol: float = clampf(Settings.music_volume, 0.0, 1.0)
	for i in 2:
		if _gain[i] != _target[i]:
			_gain[i] = move_toward(_gain[i], _target[i], _fade_speed[i] * delta)
			if _gain[i] <= 0.0 and _decks[i].playing:
				if i == _active:
					_saved_pos_sec = _decks[i].get_playback_position()
				_decks[i].stop()
		_decks[i].volume_db = linear_to_db(clampf(_gain[i] * vol, 0.0001, 1.0))


func _start_on_new_deck(stream: AudioStream, from_sec: float) -> void:
	var old: int = _active
	_active = 1 - _active
	var p: AudioStreamPlayer = _decks[_active]
	p.stream = stream
	_saved_pos_sec = clampf(from_sec, 0.0, maxf(0.0, stream.get_length() - 1.0))
	_gain[_active] = 0.0
	_fade(old, 0.0, CROSSFADE_SEC)
	_update_playback(CROSSFADE_SEC)


func _seek_active(sec: float) -> void:
	_saved_pos_sec = sec
	if _decks[_active].playing:
		_decks[_active].seek(sec)


func _fade(deck: int, to: float, sec: float) -> void:
	_target[deck] = to
	_fade_speed[deck] = 1.0 / maxf(0.01, sec)


## Decide se il deck attivo deve suonare (e con che dissolvenza).
func _should_play() -> bool:
	return _hub_wanted and Settings.music_in_menus and not user_paused and not _system_paused \
			and _exclusive.is_empty() and _resume_in < 0.0 and _decks[_active].stream != null


func _update_playback(fade_out_sec: float = FADE_OUT_SEC) -> void:
	var was: bool = is_playing()
	var p: AudioStreamPlayer = _decks[_active]
	if _should_play():
		if not p.playing:
			p.play(_saved_pos_sec)
		_fade(_active, 1.0, FADE_IN_SEC if _gain[_active] <= 0.0 else CROSSFADE_SEC)
	else:
		if p.playing:
			_saved_pos_sec = p.get_playback_position()
		_fade(_active, 0.0, fade_out_sec)
	if was != is_playing():
		playback_state_changed.emit(is_playing())


## Fine del brano: da capo (loop completo).
func _on_finished(deck: int) -> void:
	if deck != _active or _target[deck] <= 0.0:
		return
	_saved_pos_sec = 0.0
	_decks[deck].play(0.0)
	track_looped.emit()


func _on_setting_changed(key: String) -> void:
	if key == "music_in_menus":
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
