## Musica di sottofondo dei menu (autoload "MusicService"), riscritto nella v0.7.
##
## Come funziona (dettagli e motivi in docs/CONTRATTI.md, "Musica dei menu"):
## - Ogni schermata, aprendosi, dichiara il suo INTENTO (MusicIntent): hub = playlist con
##   avanzamento, Song Select = tace (suona il suo SongClock), partita e calibrazione = silenzio,
##   Risultati = la mappa appena giocata, Impostazioni = continua attenuata. Niente più
##   "esclusive" da prendere e rilasciare in coppia.
## - Prima di giocare il Song Select chiama record_started_chart(): così i Risultati sanno quale
##   canzone far sentire (nella v0.6 ripartiva il brano vecchio dell'hub).
## - Caricamento su WorkerThreadPool con "biglietti" (MusicLoadState): l'audio richiesto e quello
##   che suona davvero sono due cose diverse, i caricamenti superati si buttano, e nessuna attesa
##   blocca il thread principale (i task finiti si raccolgono in _process).
## - Due deck (AudioStreamPlayer) con dissolvenza incrociata: cambiare brano non fa stacchi.
## - Playlist dell'hub: tutta la libreria, una voce per audio, le giocate di recente in testa
##   (MusicPlaylist). A fine brano si passa al successivo con la dissolvenza anticipata.
## - App in background (Android/iOS): pausa. PC: pausa quando la finestra perde il focus, se
##   Settings.pause_music_on_unfocus. Con Settings.music_in_menus = false non suona mai.
extends Node

## Nuovo brano (info = null: nessun brano).
signal metadata_changed(info: BeatmapInfo)
signal playback_state_changed(playing: bool)
signal track_looped

const FADE_OUT_SEC := 0.12      ## silenzio chiesto da una schermata
const CROSSFADE_SEC := 0.28     ## cambio di brano
const ADVANCE_FADE_SEC := 1.5   ## passaggio automatico al brano successivo nell'hub
const FADE_IN_SEC := 0.2        ## ripresa
const DUCK_SEC := 0.25          ## cambio di attenuazione
## Attesa prima di riprendere dopo un silenzio: nei cambi di scena c'è un frame tra una
## schermata e l'altra, e la musica non deve "affacciarsi" per un istante.
const RESUME_DELAY_SEC := 0.25

## Brano RICHIESTO (quello mostrato nella card), anche se il suo audio sta ancora caricando.
var current: BeatmapInfo = null
## Pausa chiesta dall'utente (pulsante del player): nessuna ripresa automatica.
var user_paused: bool = false
## Intento della schermata attuale (all'avvio: silenzio finché una schermata non chiede altro).
var intent: MusicIntent = MusicIntent.silent(&"boot")
## Mappa appena avviata dal Song Select (per i Risultati) e dove partire.
var just_played: BeatmapInfo = null
var just_played_from_ms: float = -1.0

var playlist := MusicPlaylist.new()
var load_state := MusicLoadState.new()

## Un caricamento in volo. Il thread scrive solo dentro il suo oggetto (niente variabili del
## servizio toccate da due thread).
class LoadJob extends RefCounted:
	var gen: int = 0
	var path: String = ""
	var info: BeatmapInfo = null
	var start_sec: float = 0.0
	var task_id: int = -1
	var stream: AudioStream = null

	func run() -> void:
		stream = AudioLoader.load_audio(path)

var _decks: Array[AudioStreamPlayer] = []
var _gain := PackedFloat32Array([0.0, 0.0])
var _target := PackedFloat32Array([0.0, 0.0])
var _fade_speed := PackedFloat32Array([1.0, 1.0])   # guadagno al secondo
var _active: int = 0                                 # deck del brano che suona
var _duck: float = 1.0                               # attenuazione attuale (lineare)
var _saved_pos_sec: float = 0.0                      # posizione al momento della pausa
var _system_paused: bool = false                     # app in background o finestra senza focus
var _resume_in: float = -1.0
var _jobs: Array[LoadJob] = []
## Dati del caricamento più recente (aggiornati anche da KEEP_PENDING: stesso audio, altra difficoltà).
var _pending_info: BeatmapInfo = null
var _pending_start_sec: float = 0.0
var _advancing: bool = false                         # dissolvenza anticipata già partita
var _playlist_dirty: bool = true
var _rng_seed: int = 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_rng_seed = int(Time.get_unix_time_from_system())
	for i in 2:
		var p := AudioStreamPlayer.new()
		p.bus = "Master"
		p.volume_db = -80.0
		p.finished.connect(_on_finished.bind(i))
		add_child(p)
		_decks.append(p)
	if Settings.has_signal("changed"):
		Settings.changed.connect(_on_setting_changed)
	var lib: Node = get_node_or_null("/root/Library")
	if lib != null and lib.has_signal("library_changed"):
		lib.library_changed.connect(func() -> void: _playlist_dirty = true)


func _exit_tree() -> void:
	# I task del pool vanno sempre raccolti (altrimenti restano nella sua tabella interna).
	for job in _jobs:
		WorkerThreadPool.wait_for_task_completion(job.task_id)
	_jobs.clear()


# ------------------------------------------------------------------ API delle schermate

## Unico punto d'ingresso: la schermata dichiara cosa vuole ascoltare.
func apply_intent(new_intent: MusicIntent) -> void:
	var was_silent: bool = not intent.wants_sound()
	intent = new_intent
	_fade_duck(intent.duck_linear())
	match intent.source:
		MusicIntent.Source.PLAYLIST:
			if current == null:
				_start_playlist()
		MusicIntent.Source.JUST_PLAYED:
			if just_played != null:
				var from_ms: float = just_played_from_ms if just_played_from_ms >= 0.0 else float(just_played.safe_preview_time_ms())
				play_map(just_played, from_ms)
	if intent.wants_sound() and was_silent:
		_resume_in = RESUME_DELAY_SEC  # vedi RESUME_DELAY_SEC
	_update_playback()


## Song Select, subito prima di avviare la partita: la canzone da far sentire nei Risultati.
## from_ms < 0 = dal PreviewTime.
func record_started_chart(info: BeatmapInfo, from_ms: float = -1.0) -> void:
	just_played = info
	just_played_from_ms = from_ms


## Song Select: dichiara il suo intento (la musica sfuma mentre entra l'anteprima) e, se sul
## deck c'è proprio questa canzone, restituisce la posizione (ms) da cui continuare; -1 altrimenti.
func take_over(audio_path: String) -> float:
	var pos: float = -1.0
	if audio_path != "" and _is_playing_audio(audio_path) and _decks[_active].playing:
		pos = get_playback_time_ms()
	intent = MusicIntent.song_select()
	_resume_in = -1.0
	# stessa canzone allo stesso punto: dissolvenza brevissima (due segnali uguali sommati
	# alzerebbero il volume); canzone diversa: crossfade vero mentre l'anteprima entra.
	_update_playback(0.06 if pos >= 0.0 else CROSSFADE_SEC)
	return pos


## Song Select che esce verso un menu: passa la canzone dell'anteprima e dove era arrivata,
## così l'hub (o le impostazioni) continuano da lì senza ripartire.
func release_from_clock(info: BeatmapInfo, position_ms: float) -> void:
	if info == null or position_ms < 0.0 or not Settings.music_in_menus:
		return
	play_map(info, position_ms)


## Suona la mappa (audio del suo set). from_ms < 0 = dal PreviewTime.
func play_map(info: BeatmapInfo, from_ms: float = -1.0) -> void:
	if info == null:
		return
	current = info
	metadata_changed.emit(current)
	playlist.seek_audio(info.audio_path)
	_advancing = false
	var start_sec: float = maxf(0.0, (from_ms if from_ms >= 0.0 else float(info.safe_preview_time_ms())) / 1000.0)
	match load_state.request(info.audio_path):
		MusicLoadState.Action.NOTHING:
			# audio già sul deck (altra difficoltà della stessa canzone): niente da ricaricare
			if from_ms >= 0.0 and info.audio_path != "":
				_seek_active(start_sec)
			_update_playback()
		MusicLoadState.Action.KEEP_PENDING:
			_pending_info = info
			_pending_start_sec = start_sec
		MusicLoadState.Action.LOAD:
			_pending_info = info
			_pending_start_sec = start_sec
			var job := LoadJob.new()
			job.gen = load_state.generation
			job.path = info.audio_path
			job.task_id = WorkerThreadPool.add_task(job.run, false, "Musica " + info.audio_path.get_file())
			_jobs.append(job)


func toggle_pause() -> void:
	user_paused = not user_paused
	if not user_paused and current == null:
		_start_playlist()
	_update_playback()


func next_track() -> void:
	_step_playlist(1)


func previous_track() -> void:
	_step_playlist(-1)


## Nomi della v0.6 (pulsanti della card dell'hub).
func next_history() -> void:
	next_track()


func prev_history() -> void:
	previous_track()


## Ricostruisce la playlist (libreria cambiata o nuova partita salvata).
func rebuild_playlist() -> void:
	_playlist_dirty = false
	var lib: Node = get_node_or_null("/root/Library")
	var game: Node = get_node_or_null("/root/Game")
	var infos: Array[BeatmapInfo] = []
	if lib != null:
		for i: BeatmapInfo in lib.get_all():
			# solo le modalità giocabili (4K e Tamburo), come la lista brani
			if i.mode == BeatmapData.Mode.MANIA or i.mode == BeatmapData.Mode.TAIKO:
				infos.append(i)
	var played: Dictionary = game.last_played_map() if game != null else {}
	playlist.rebuild(infos, played, _rng_seed)
	if current != null:
		playlist.seek_audio(current.audio_path)


func is_playing() -> bool:
	return _decks[_active].playing and _target[_active] > 0.0


## Posizione del brano sul deck in ms (anche in pausa: dove ripartirà).
func get_playback_time_ms() -> float:
	var p: AudioStreamPlayer = _decks[_active]
	if p.playing:
		return (p.get_playback_position() + AudioServer.get_time_since_last_mix()) * 1000.0
	return _saved_pos_sec * 1000.0


func get_length_ms() -> float:
	var s: AudioStream = _decks[_active].stream
	return s.get_length() * 1000.0 if s != null else 0.0


## Una partita è stata salvata: la playlist va rifatta (le giocate di recente vanno in testa).
func mark_playlist_dirty() -> void:
	_playlist_dirty = true


## Audio effettivamente sul deck (per test e diagnostica).
func playing_audio_path() -> String:
	return load_state.playing_path


func has_pending_load() -> bool:
	return not _jobs.is_empty()


# ------------------------------------------------------------------ interni

func _is_playing_audio(path: String) -> bool:
	return load_state.playing_path != "" and MusicLoadState.key(path) == MusicLoadState.key(load_state.playing_path)


func _start_playlist() -> void:
	if _playlist_dirty or playlist.is_empty():
		rebuild_playlist()
	var info: BeatmapInfo = playlist.current()
	if info != null:
		play_map(info, -1.0)


func _step_playlist(dir: int) -> void:
	if _playlist_dirty or playlist.is_empty():
		rebuild_playlist()
	var info: BeatmapInfo = playlist.step(dir)
	if info != null:
		user_paused = false
		# un brano scelto a mano parte dal suo PreviewTime (il "ritornello"); l'avanzamento
		# automatico invece parte dall'inizio (vedi _advance)
		play_map(info, -1.0)


## Fine brano nell'hub: successivo della playlist, dall'inizio.
func _advance() -> void:
	if _playlist_dirty or playlist.is_empty():
		rebuild_playlist()
	var info: BeatmapInfo = playlist.step(1)
	if info == null:
		return
	if _is_playing_audio(info.audio_path):
		# playlist di un solo brano: si ricomincia
		_seek_active(0.0)
		_advancing = false
		return
	play_map(info, 0.0)
	_advancing = true


func _process(delta: float) -> void:
	_collect_jobs()
	if _resume_in >= 0.0:
		_resume_in -= delta
		if _resume_in < 0.0:
			_update_playback()
	# dissolvenza anticipata verso il brano successivo (solo hub)
	if intent.end_mode == MusicIntent.EndMode.ADVANCE and not _advancing and is_playing() and _jobs.is_empty():
		if MusicEndPolicy.should_crossfade(get_playback_time_ms(), get_length_ms()):
			_advancing = true
			_advance()
	# dissolvenze: guadagno lineare, convertito in dB
	var vol: float = clampf(Settings.music_volume, 0.0, 1.0)
	for i in 2:
		if _gain[i] != _target[i]:
			_gain[i] = move_toward(_gain[i], _target[i], _fade_speed[i] * delta)
			if _gain[i] <= 0.0 and _decks[i].playing:
				if i == _active:
					_saved_pos_sec = _decks[i].get_playback_position()
				_decks[i].stop()
		_decks[i].volume_db = linear_to_db(clampf(_gain[i] * vol * _duck, 0.0001, 1.0))


## Raccoglie SENZA bloccare i caricamenti finiti; solo quello con il biglietto valido va sul deck.
func _collect_jobs() -> void:
	var i: int = 0
	while i < _jobs.size():
		var job: LoadJob = _jobs[i]
		if not WorkerThreadPool.is_task_completed(job.task_id):
			i += 1
			continue
		WorkerThreadPool.wait_for_task_completion(job.task_id)  # già finito: non blocca
		_jobs.remove_at(i)
		if load_state.complete(job.gen, job.stream != null):
			var fade: float = ADVANCE_FADE_SEC if _advancing else CROSSFADE_SEC
			_start_on_new_deck(job.stream, _pending_start_sec, fade)
			_advancing = false
			if _pending_info != null and current != _pending_info:
				current = _pending_info
				metadata_changed.emit(current)


func _start_on_new_deck(stream: AudioStream, from_sec: float, fade_sec: float) -> void:
	var old: int = _active
	_active = 1 - _active
	var p: AudioStreamPlayer = _decks[_active]
	p.stop()
	p.stream = stream
	_saved_pos_sec = clampf(from_sec, 0.0, maxf(0.0, stream.get_length() - 1.0))
	_gain[_active] = 0.0
	_fade(old, 0.0, fade_sec)
	_update_playback(fade_sec, fade_sec)


func _seek_active(sec: float) -> void:
	_saved_pos_sec = sec
	if _decks[_active].playing:
		_decks[_active].seek(sec)


func _fade(deck: int, to: float, sec: float) -> void:
	_target[deck] = to
	_fade_speed[deck] = 1.0 / maxf(0.01, sec)


## Attenuazione graduale (Risultati -3 dB, Impostazioni -6 dB).
func _fade_duck(to: float) -> void:
	var tw := create_tween()
	tw.tween_property(self, "_duck", to, DUCK_SEC)


## Decide se il deck attivo deve suonare.
func _should_play() -> bool:
	return intent.wants_sound() and Settings.music_in_menus and not user_paused and not _system_paused \
			and _resume_in < 0.0 and _decks[_active].stream != null


func _update_playback(fade_out_sec: float = FADE_OUT_SEC, fade_in_sec: float = -1.0) -> void:
	var was: bool = is_playing()
	var p: AudioStreamPlayer = _decks[_active]
	if _should_play():
		if not p.playing:
			p.play(_saved_pos_sec)
		var fin: float = fade_in_sec if fade_in_sec > 0.0 else (FADE_IN_SEC if _gain[_active] <= 0.0 else CROSSFADE_SEC)
		_fade(_active, 1.0, fin)
	else:
		if p.playing:
			_saved_pos_sec = p.get_playback_position()
		_fade(_active, 0.0, fade_out_sec)
	if was != is_playing():
		playback_state_changed.emit(is_playing())


## Fine del brano: nell'hub il successivo (rete di sicurezza se la dissolvenza anticipata non è
## partita, es. brano corto), altrove si ricomincia (dal PreviewTime nei Risultati).
func _on_finished(deck: int) -> void:
	if deck != _active or _target[deck] <= 0.0:
		return
	if intent.end_mode == MusicIntent.EndMode.ADVANCE:
		_saved_pos_sec = 0.0
		_advance()
		return
	var from_sec: float = 0.0
	if intent.source == MusicIntent.Source.JUST_PLAYED and current != null:
		from_sec = current.safe_preview_time_ms() / 1000.0
	_saved_pos_sec = from_sec
	_decks[deck].play(from_sec)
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
