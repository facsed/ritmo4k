## Schermata di gioco (4K e Tamburo). La scena .tscn contiene solo questo nodo: i figli si
## creano da codice. Proprietario: Agent B.
##
## Flusso: mappa scelta (Game) → mod applicate (ModSystem) → Ruleset + ScoreProcessor +
## HealthProcessor (logica pura del core) → SongClock dà il tempo → TouchInputRouter manda
## pressioni/rilasci col tempo dell'evento → il ruleset giudica → punteggio, salute, HUD, effetti.
## Fine partita: Game.save_result() e schermata Risultati. Pausa con Esc o tasto Indietro.
##
## Argomenti di debug (dopo "--" sulla riga di comando):
##   --mappa=<percorso .osu>   --autoplay   --pratica   --mods=HIDDEN,FADE_IN,...
##   --layout=portrait|landscape   --taiko-layout=KDDK|DDKK|KKDD|DRUM   --aspect=4:3|16:9|full
##   --mouse-touch   --safe=sx,su,dx,giu   --rate=1.25   --skin=<cartella skin>
##   --foto=<file.png> --foto-ms=<tempo canzone>   --pausa-ms=<tempo>   (screenshot e uscita)
##   --perf | --perf-log (overlay prestazioni)   --vsync=mailbox|on|off   --max-fps=<n>
extends Control

enum PlayState { EMPTY, PLAYING, PAUSED, COUNTDOWN, FAILED, DONE }

const END_DELAY_MS := 1200.0        # attesa dopo l'ultimo oggetto prima dei Risultati
const COUNTDOWN_USEC := 2000000     # ripresa dalla pausa: 2 secondi per rimettere le dita
const LOOP_TAIL_MS := 600.0         # pratica: margine dopo B prima di ripartire da A
const COMBO_BREAK_MIN := 20         # suono di combo persa solo oltre questa combo

var _state: PlayState = PlayState.EMPTY
var _settings: PlaySettings
var _full_map: BeatmapData          # mappa con le mod applicate
var _map: BeatmapData               # mappa giocata (in pratica solo il tratto A–B)
## OD originale della mappa (prima dell'OD scelto nel Song Select): serve a capire se il
## punteggio è "personalizzato" e a confrontare i punteggi v0.6 nella classifica.
var _map_od: float = 5.0
var _is_taiko: bool = false
var _rate: float = 1.0
var _skin: SkinConfig

var _ruleset: Ruleset
var _score: ScoreProcessor
var _health: HealthProcessor
var _clock: SongClock
var _router: TouchInputRouter

var _mania: ManiaPlayfield
var _taiko: TaikoPlayfield
var _bg: TextureRect
var _dim: ColorRect
var _hud: GameHud
var _error_bar: HitErrorBar
var _overlay: TouchOverlay
var _pause_button: Button
var _pause_menu: PauseMenu
var _countdown: Label
var _practice_panel: PracticePanel
## Pulsante "Salta" (v0.6) e la sua logica pura.
var _skip_button: SkipButton
var _skip := SkipController.new()
## Classifica locale a sinistra (null in pratica o con leaderboard_mode = "hidden").
var _board: LiveLeaderboardWidget
var _board_state: LiveLeaderboardState
var _board_task: int = -1
var _board_loaded: Array[LeaderboardEntry] = []   # scritto dal thread, letto a lavoro finito
var _board_tick: float = 0.0
const BOARD_TICK_SEC := 0.1  # classifica ricalcolata 10 volte al secondo
var _message: Label

var _autoplay: bool = false
## Prova automatica (--salta o Game.auto_skip_for_tests): salta da solo appena può.
var _auto_skip: bool = false
var _frames: Array = []
var _frame_i: int = 0
var _pressed: Array[bool] = [false, false, false, false]
var _prev_combo: int = 0
var _countdown_end: int = 0
var _first_ms: float = 0.0
var _last_ms: float = 0.0
var _loop_a: float = -1.0
var _loop_b: float = -1.0
var _orientation_set: bool = false
var _frame_policy := FrameRatePolicy.new()
var _perf: PerfOverlay
var _beats := BeatTracker.new()
var _kiai_amount: float = 0.0
const BEAT_PULSE := &"beat_pulse"
const KIAI_AMOUNT := &"kiai_amount"

# debug da riga di comando
var _args: Dictionary = {}
var _photo_path: String = ""
var _photo_ms: float = -INF
var _pause_ms: float = -INF
var _photo_taken: bool = false


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	# Il router legge i tocchi in _unhandled_input: la radice non deve fermarli (STOP è il default).
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	MusicService.acquire_exclusive(MusicService.Owner.GAMEPLAY)  # niente musica dei menu in partita
	_parse_args()
	var bg := ColorRect.new()
	bg.color = Palette.BG_CANVAS
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)
	var raw: BeatmapData = _load_beatmap()
	if raw == null:
		_show_message("Nessuna mappa da giocare.\nPremi Esc per tornare indietro.")
		return
	_settings = Game.play_settings.duplicate_settings() if Game.play_settings != null else Settings.make_play_settings(raw.osu_path)
	_apply_debug_settings()
	_map_od = raw.overall_difficulty
	# La copia ha già OD/HP scelti dal giocatore: ruleset, finestre, vita e punteggio la usano tutti.
	_full_map = ModSystem.apply_to_beatmap(raw, _settings)
	_is_taiko = _full_map.mode == BeatmapData.Mode.TAIKO
	_autoplay = _settings.has_mod(ModId.Id.AUTOPLAY)
	_skin = Game.skin if Game.skin != null else SkinLoader.load_by_name(Settings.skin_name)
	if _args.has("skin"):
		_skin = SkinLoader.load_skin_dir(str(_args["skin"]))
	_skin.ln_visual_cut_ms = Settings.ln_visual_cut_ms
	_frame_policy.apply(_args)  # vsync e limite FPS (PC), nessun limite su Android
	_set_orientation()
	_build_nodes(raw)
	get_viewport().size_changed.connect(_layout)
	_layout.call_deferred()
	_perf = PerfOverlay.attach_if_requested(self, "Tamburo" if _is_taiko else "4K")  # --perf / --perf-log
	if _args.has("perf-solo-campo"):
		# misure: solo il campo di gioco (niente HUD, barra degli errori, pulsante, sfondo)
		for n in [_hud, _error_bar, _pause_button, _bg, _dim]:
			if n != null:
				(n as CanvasItem).visible = false
	_start_play()
	_start_leaderboard_load()


func _exit_tree() -> void:
	MusicService.release_exclusive(MusicService.Owner.GAMEPLAY)
	if _board_task >= 0:
		WorkerThreadPool.wait_for_task_completion(_board_task)  # il thread legge la mappa: aspettarlo
		_board_task = -1
	_frame_policy.restore()
	# l'anteprima del Song Select usa gli stessi shader: niente battito "congelato" dalla partita
	RenderingServer.global_shader_parameter_set(BEAT_PULSE, 0.0)
	RenderingServer.global_shader_parameter_set(KIAI_AMOUNT, 0.0)
	if _orientation_set:
		DisplayServer.screen_set_orientation(DisplayServer.SCREEN_SENSOR_LANDSCAPE)
	if _clock != null:
		_clock.stop()


# ------------------------------------------------------------------ caricamento

func _load_beatmap() -> BeatmapData:
	if _args.has("mappa"):
		var info: BeatmapInfo = Library.build_info(str(_args["mappa"]))
		if info != null:
			Game.selected_info = info
			Game.selected_beatmap = null
	if Game.selected_info == null:
		# avvio diretto della scena (smoke test, prove): prima mappa della libreria
		if Library.get_all().is_empty() and not Library.is_scanning():
			Library.scan_async()
		if not Library.get_all().is_empty():
			Game.selected_info = Library.get_all()[0]
	if Game.selected_info == null:
		return null
	return Game.load_selected_beatmap()


func _parse_args() -> void:
	for a in OS.get_cmdline_user_args():
		var s: String = a.trim_prefix("--")
		var eq: int = s.find("=")
		if eq > 0:
			_args[s.substr(0, eq)] = s.substr(eq + 1)
		else:
			_args[s] = true
	_photo_path = str(_args.get("foto", ""))
	if _args.has("foto-ms"):
		_photo_ms = str(_args["foto-ms"]).to_float()
	if _args.has("pausa-ms"):
		_pause_ms = str(_args["pausa-ms"]).to_float()
	# impostazioni di prova: cambiano solo la memoria, non vengono salvate da qui
	if _args.has("layout"):
		Settings.mania_layout = str(_args["layout"])
	if _args.has("taiko-layout"):
		Settings.taiko_layout = str(_args["taiko-layout"])
	if _args.has("aspect"):
		Settings.taiko_aspect_lock = str(_args["aspect"])
	if _args.has("safe"):
		var p: PackedStringArray = str(_args["safe"]).split(",")
		if p.size() == 4:
			TouchInputRouter.debug_insets = Vector4(p[0].to_float(), p[1].to_float(), p[2].to_float(), p[3].to_float())


func _apply_debug_settings() -> void:
	if _args.has("autoplay") and not _settings.has_mod(ModId.Id.AUTOPLAY):
		_settings.mods.append(ModId.Id.AUTOPLAY)
	if _args.has("pratica"):
		_settings.practice = true
	_auto_skip = _args.has("salta") or Game.debug_auto_skip
	if _args.has("rate"):
		_settings.custom_rate = str(_args["rate"]).to_float()
	if _args.has("mods"):
		for name in str(_args["mods"]).split(","):
			var id: int = ModId.Id.keys().find(name.strip_edges().to_upper())
			if id >= 0 and not _settings.has_mod(id):
				_settings.mods.append(id)


## Layout 4K verticale: sui telefoni ruota lo schermo per la durata della partita.
func _set_orientation() -> void:
	if _is_taiko or Settings.mania_layout != "portrait":
		return
	if OS.has_feature("mobile"):
		DisplayServer.screen_set_orientation(DisplayServer.SCREEN_PORTRAIT)
		_orientation_set = true


func _build_nodes(raw: BeatmapData) -> void:
	# sfondo della mappa oscurato
	var tex: Texture2D = _load_background(raw)
	if tex != null:
		_bg = TextureRect.new()
		_bg.texture = tex
		_bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		_bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(_bg)
		_dim = ColorRect.new()
		_dim.color = Color(0, 0, 0, clampf(Settings.background_dim, 0.0, 1.0))
		_dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(_dim)

	_clock = SongClock.new()
	add_child(_clock)
	_clock.load_path(_full_map.audio_path())
	_clock.set_volume_linear(Settings.music_volume)
	_clock.lead_in_ms = maxf(1500.0, float(_full_map.audio_lead_in_ms))
	Settings.apply_offsets_to(_clock, _full_map.osu_path)  # offset a 3 livelli (vedi SongClock)
	_clock.device_changed.connect(_on_audio_device_changed)
	ClockDiagnostics.attach_if_requested(_clock, self)  # --diag-clock o impostazione di debug

	if _is_taiko:
		_taiko = TaikoPlayfield.new()
		_taiko.skin = _skin
		_taiko.scroll_multiplier = _settings.taiko_scroll_multiplier
		_taiko.aspect_lock = Settings.taiko_aspect_lock
		_taiko.snap_hit_effects = Settings.taiko_snap_hit_effects
		_taiko.visual_mods = _visual_mods()
		add_child(_taiko)
		_taiko.warm_up()  # shader e materiale additivo pronti prima del primo colpo
	else:
		_mania = ManiaPlayfield.new()
		_mania.skin = _skin
		_mania.scroll_speed = _settings.scroll_speed
		_mania.visual_mods = _visual_mods()
		add_child(_mania)
		_mania.warm_up()

	_overlay = TouchOverlay.new()
	_overlay.is_taiko = _is_taiko
	_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_overlay)

	_error_bar = HitErrorBar.new()
	_error_bar.visible = Settings.show_hit_error_bar and Settings.hud_visible
	add_child(_error_bar)

	_hud = GameHud.new()
	_hud.is_taiko = _is_taiko
	_hud.show_combo = _is_taiko
	# nel 4K la salute la disegna il playfield accanto allo stage (barra della skin o procedurale)
	_hud.show_health = _is_taiko
	if _mania != null:
		_mania.show_health = Settings.hud_visible
	_hud.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_hud.visible = Settings.hud_visible
	if _settings.practice:
		_hud.badge = "PRATICA"
	elif _autoplay:
		_hud.badge = "AUTOMATICO"
	add_child(_hud)

	if not _settings.practice and Settings.leaderboard_mode != "hidden":
		_board = LiveLeaderboardWidget.new()
		_board.visible = false  # finché i punteggi non sono pronti
		add_child(_board)

	_router = TouchInputRouter.new()
	add_child(_router)
	_router.setup(_clock, _full_map.mode, 4)
	_router.mouse_as_touch = _args.has("mouse-touch") or Settings.debug_mouse_touch
	_router.lane_pressed.connect(_on_lane_pressed)
	_router.lane_released.connect(_on_lane_released)
	_overlay.visible = _router.mouse_as_touch or DisplayServer.is_touchscreen_available()

	_pause_button = Button.new()
	_pause_button.text = "II"
	_pause_button.focus_mode = Control.FOCUS_NONE
	_pause_button.tooltip_text = "Pausa"
	_pause_button.pressed.connect(_pause)
	add_child(_pause_button)
	_router.register_blocked_control(_pause_button)

	_skip_button = SkipButton.new()
	_skip_button.choose_shortcut(Settings.keys_taiko if _is_taiko else Settings.keys_mania)
	_skip_button.skip_requested.connect(_on_skip)
	add_child(_skip_button)  # dopo il router: riceve per primo Spazio/Invio
	_router.register_blocked_control(_skip_button)

	if _settings.practice:
		_practice_panel = PracticePanel.new()
		_practice_panel.collapsed = PracticePanel.initial_collapsed(get_viewport_rect().size, Settings.practice_panel_collapsed)
		_practice_panel.changed.connect(_on_practice_changed)
		_practice_panel.collapsed_changed.connect(func(_c: bool) -> void: _layout.call_deferred())
		add_child(_practice_panel)
		_router.register_blocked_control(_practice_panel)

	_pause_menu = PauseMenu.new()
	add_child(_pause_menu)
	_countdown = _pause_menu.countdown_label()
	add_child(_countdown)
	_pause_menu.resume_requested.connect(_resume)
	_pause_menu.retry_requested.connect(_retry)
	_pause_menu.quit_requested.connect(_quit)
	_pause_menu.offset_step.connect(_on_offset_step)
	_pause_menu.speed_step.connect(_on_speed_step)


func _visual_mods() -> Array[int]:
	var out: Array[int] = []
	for id in [ModId.Id.HIDDEN, ModId.Id.FADE_IN, ModId.Id.FLASHLIGHT, ModId.Id.CONSTANT_SPEED]:
		if _settings.has_mod(id):
			out.append(id)
	return out


func _load_background(b: BeatmapData) -> Texture2D:
	var path: String = b.background_path()
	if path == "":
		return null
	var real: String = AudioLoader._find_case_insensitive(path)
	if real == "":
		return null
	var img := Image.load_from_file(real)
	if img == null or img.is_empty():
		return null
	return ImageTexture.create_from_image(img)


## Posiziona i figli secondo dimensione del viewport, area sicura e layout touch.
func _layout() -> void:
	if _clock == null:
		return
	var vs: Vector2 = get_viewport_rect().size
	var safe: Rect2 = TouchInputRouter.viewport_safe_rect(vs)
	_router.refresh_layout()
	_hud.safe_rect = safe
	_hud.queue_redraw()
	var bar_w: float = minf(380.0, safe.size.x * 0.6)
	if _is_taiko:
		_taiko.position = Vector2(safe.position.x, safe.position.y + safe.size.y * 0.12)
		_taiko.size = Vector2(safe.size.x, safe.size.y * 0.34)
		_overlay.taiko_zones = _router.taiko_zones()
		var bar_y: float = _taiko.position.y + _taiko.size.y + 10.0
		_error_bar.position = Vector2(safe.get_center().x - bar_w * 0.5, bar_y)
	else:
		var zones: Array[Rect2] = _router.mania_zones()
		var bottom: float = TouchLayout.mania_lane_bottom(safe, Settings.mania_bottom_margin)
		_mania.position = Vector2.ZERO
		_mania.size = Vector2(vs.x, bottom)
		# Colonne = zone touch quando si gioca col tocco (le dita devono cadere sulle colonne) e con
		# la skin integrata; con una skin importata e la tastiera valgono le colonne della skin
		# (ColumnWidth/ColumnSpacing), per un aspetto fedele.
		var touch: bool = _router.mouse_as_touch or DisplayServer.is_touchscreen_available()
		var no_zones: Array[Rect2] = []
		_mania.columns_override = zones if (touch or _skin.is_builtin() or _skin.spec == null) else no_zones
		_overlay.mania_zones = zones
		var hit_y: float = bottom * clampf(_skin.hit_position, 240.0, 480.0) / 480.0
		_error_bar.position = Vector2(safe.get_center().x - bar_w * 0.5, (hit_y + bottom) * 0.5 - 12.0)
	_error_bar.size = Vector2(bar_w, 24.0)
	_pause_button.position = Vector2(safe.end.x - 66.0, safe.position.y + 84.0)
	_pause_button.size = Vector2(52.0, 44.0)
	# "Salta" in basso a destra, dentro l'area sicura (notch e barre dei gesti esclusi)
	_skip_button.size = SkipButton.SKIP_BUTTON_MIN_SIZE
	_skip_button.position = safe.end - SkipButton.SKIP_BUTTON_MIN_SIZE - Vector2(20.0, 20.0)
	# Pulsante pausa e pannello pratica sono Control bloccanti del router (controllati al momento
	# del tocco); il rettangolo resta come bordo di respiro attorno al piccolo pulsante pausa.
	var blocked: Array[Rect2] = [Rect2(_pause_button.position, _pause_button.size).grow(6.0)]
	if _practice_panel != null:
		# Fascia destra (budget spaziale): colonna centrata tra il pulsante pausa e il fondo.
		_practice_panel.place(safe, _pause_button.position.y + _pause_button.size.y + 12.0, safe.end.y - 12.0)
		if _is_taiko and not _practice_panel.collapsed:
			# il Tamburo scorre da destra: la corsia si ferma prima del pannello, le note restano visibili
			_taiko.size.x = maxf(200.0, _practice_panel.position.x - 8.0 - safe.position.x)
	_router.blocked_rects = blocked
	_layout_leaderboard(safe)
	_overlay.queue_redraw()


# ------------------------------------------------------------------ partita

## (Ri)avvia la partita o il tratto di pratica: processori nuovi, effetti azzerati, clock da capo.
func _start_play() -> void:
	_rate = ModSystem.effective_rate(_settings)
	if _settings.practice:
		_setup_practice_range()
		_map = _slice(_full_map, _loop_a, _loop_b)
	else:
		_map = _full_map
	_ruleset = Ruleset.create(_map, _settings)
	var judgeable: int = _ruleset.judgeable_count()
	_score = ScoreProcessor.create(_map, _settings, judgeable)
	_health = HealthProcessor.create(_map, _settings, judgeable)
	_ruleset.judged.connect(_on_judged)
	_health.failed_now.connect(_on_failed)
	_first_ms = float(_map.first_object_time_ms())
	_last_ms = float(_map.last_object_end_ms())
	_beats = BeatTracker.from_beatmap(_map)
	_frames = _ruleset.autoplay_frames() if _autoplay else []
	_frame_i = 0
	_configure_skip()
	_prev_combo = 0
	_pressed.fill(false)
	_error_bar.clear()
	_error_bar.windows = _ruleset.windows
	_error_bar.rate = _rate
	if _is_taiko:
		_taiko.set_beatmap(_map)
		_taiko.reset_effects()
	else:
		_mania.rate = _rate
		_mania.set_beatmap(_map)
		_mania.reset_effects()
	_clock.set_rate(_rate, not ModSystem.changes_pitch(_settings))
	_router.release_all()
	_router.enabled = not _autoplay
	_state = PlayState.PLAYING
	_clock.start(_loop_a if _settings.practice else 0.0, true)
	if _practice_panel != null:
		_practice_panel.set_info(_loop_a, _loop_b, _rate)
		_practice_panel.set_playing(true)
	_update_pause_values()


## Pratica: nuovo giro del loop A–B. Il tratto è già ritagliato: invece di ricreare ruleset e
## playfield (che ricalcolerebbe tutte le posizioni) si riporta il ruleset all'inizio con
## on_seek() e si azzerano solo punteggio, salute ed effetti.
func _restart_loop() -> void:
	_ruleset.on_seek(_loop_a)
	var judgeable: int = _ruleset.judgeable_count()
	_score = ScoreProcessor.create(_map, _settings, judgeable)
	_health = HealthProcessor.create(_map, _settings, judgeable)
	_health.failed_now.connect(_on_failed)
	_frame_i = 0
	_prev_combo = 0
	_pressed.fill(false)
	_error_bar.clear()
	if _is_taiko:
		_taiko.reset_effects()
	else:
		_mania.reset_effects()
	_router.release_all()
	_state = PlayState.PLAYING
	_clock.start(_loop_a, true)


func _process(delta: float) -> void:
	if _state == PlayState.EMPTY or _clock == null:
		return
	if _state == PlayState.COUNTDOWN:
		var left: int = _countdown_end - Time.get_ticks_usec()
		if left <= 0:
			_countdown.visible = false
			_state = PlayState.PLAYING
			_router.enabled = not _autoplay
			_clock.resume()
			if _practice_panel != null:
				_practice_panel.set_playing(true)
			_set_board_dimmed(false)
		else:
			_countdown.text = str(int(ceil(left / 1000000.0)))
	var t: float = _clock.time_ms()
	_skip_button.show_state(_skip.evaluate(t) if _state == PlayState.PLAYING else SkipController.SkipState.new(), _rate)
	if _state == PlayState.PLAYING and _auto_skip and _skip.evaluate(t).visible:
		_on_skip()
		t = _clock.time_ms()
	if _state == PlayState.PLAYING:
		_run_autoplay(t)
		_ruleset.update(t)
		var holding: int = 0
		if _ruleset is ManiaRuleset:
			holding = (_ruleset as ManiaRuleset).holding_count()
		_health.update(t, holding)
	_draw_frame(t)
	_update_leaderboard(t, delta)
	_update_shader_globals(_clock.visual_time_at(t), delta)
	if _state == PlayState.PLAYING:
		_check_end(t)
	_debug_capture(t)


## Parametri globali degli shader (project.godot, [shader_globals]): battito e Kiai della mappa.
## Li leggono le forme SDF (bagliori che pulsano a tempo, più intensi nel Kiai). Il Kiai entra ed
## esce con una rampa di ~0,25 s per non "scattare".
func _update_shader_globals(vt: float, delta: float) -> void:
	var paused: bool = _state != PlayState.PLAYING
	var pulse: float = 0.0 if paused else _beats.pulse(vt)
	var target: float = 1.0 if _beats.is_kiai(vt) else 0.0
	_kiai_amount = move_toward(_kiai_amount, target, delta * 4.0)
	RenderingServer.global_shader_parameter_set(BEAT_PULSE, pulse)
	RenderingServer.global_shader_parameter_set(KIAI_AMOUNT, _kiai_amount)


func _draw_frame(t: float) -> void:
	var vt: float = _clock.visual_time_at(t)  # tempo di giudizio − offset visivo × rate
	for l in 4:
		_pressed[l] = _router.is_lane_down(l) if not _autoplay else _pressed[l]
	if _is_taiko:
		_taiko.states = _ruleset.states
		_taiko.combo = _score.combo
		_taiko.pressed = _pressed
		_taiko.set_time(vt)
	else:
		_mania.states = _ruleset.states
		_mania.combo = _score.combo
		_mania.health = _health.hp
		_mania.pressed = _pressed
		_mania.set_time(vt)
	_overlay.pressed = _pressed
	if _overlay.visible:
		_overlay.queue_redraw()
	var progress: float = (t - _first_ms) / maxf(1.0, _last_ms - _first_ms)
	_hud.set_values(_health.hp, _score.score, _score.accuracy(), progress, _score.combo)


func _run_autoplay(t: float) -> void:
	while _frame_i < _frames.size() and float(_frames[_frame_i][0]) <= t:
		var f: Array = _frames[_frame_i]
		_frame_i += 1
		var lane: int = int(f[1])
		if bool(f[2]):
			_pressed[lane] = true
			_ruleset.press(lane, float(f[0]))
			_hit_feedback(lane)
		else:
			_pressed[lane] = false
			_ruleset.release(lane, float(f[0]))


## Finestre di salto per la mappa corrente. approach = quanto prima una nota compare in cima.
func _configure_skip() -> void:
	var approach: float = 0.0
	if not _is_taiko:
		approach = ScrollMapper.mania_time_on_screen(_settings.scroll_speed, _skin.hit_position) * _rate
	_skip.configure(_map.hit_objects, _rate, approach, _settings.practice)


## "Salta": il tempo va al target; SongClock.seek riparte da capo con l'aggancio del filtro.
## Si salta solo su tratti VUOTI (prima della prima nota o in una pausa): niente da giudicare,
## punteggio, combo e salute restano come sono.
func _on_skip() -> void:
	if _state != PlayState.PLAYING:
		return
	var st: SkipController.SkipState = _skip.evaluate(_clock.time_ms())
	if not st.visible:
		return
	_router.release_all()
	# seek lavora in tempo audio grezzo: si aggiunge l'offset di giudizio per atterrare sul target
	_clock.seek(st.target_ms + _clock.judge_offset_ms())
	_skip_button.visible = false
	Game.debug_skip_log.append(st.kind)


func _check_end(t: float) -> void:
	if _settings.practice:
		if t > _loop_b + LOOP_TAIL_MS * _rate:
			_restart_loop()  # loop: si riparte da A
		return
	if _ruleset.is_finished() and t > _last_ms + END_DELAY_MS * _rate:
		_finish()


func _finish() -> void:
	_state = PlayState.DONE
	_router.enabled = false
	_clock.stop()
	var result: PlayResult = _score.build_result(_health)
	# v0.7: OD/HP base effettivamente giocati (quelli della copia, già con gli override).
	DifficultyResolver.fill_result(result, _map_od, _full_map.overall_difficulty, _full_map.hp_drain)
	Game.save_result(result)
	Router.goto(Router.RESULTS)


# ------------------------------------------------------------------ input ed eventi

func _on_lane_pressed(lane: int, time_ms: float) -> void:
	if _state != PlayState.PLAYING:
		return
	_ruleset.press(lane, time_ms)
	_hit_feedback(lane)


func _on_lane_released(lane: int, time_ms: float) -> void:
	if _state != PlayState.PLAYING:
		return
	_ruleset.release(lane, time_ms)


func _hit_feedback(lane: int) -> void:
	if _is_taiko:
		_taiko.flash_lane(lane)
		Sfx.play("kat" if TaikoRuleset.lane_is_kat(lane) else "don")
	else:
		Sfx.play("hit", 0.7)


func _on_judged(e: HitEvent) -> void:
	_score.apply(e)
	_health.apply(e)
	if HitErrorModel.accepts(e):
		_error_bar.add(e.offset_ms, e.judgement)
	if _is_taiko:
		_taiko.on_judged(e)
	else:
		_mania.on_judged(e)
	if _score.combo == 0 and _prev_combo >= COMBO_BREAK_MIN:
		Sfx.play("combo_break")
	_prev_combo = _score.combo


func _on_failed() -> void:
	if _settings.practice or _state != PlayState.PLAYING:
		return
	_state = PlayState.FAILED
	_router.release_all()
	_router.enabled = false
	_clock.pause()
	_pause_menu.open("fallito")


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		handle_back()
		get_viewport().set_input_as_handled()


## Esc / tasto Indietro di Android (chiamato dal Router). true = gestito qui.
func handle_back() -> bool:
	match _state:
		PlayState.PLAYING, PlayState.COUNTDOWN:
			_pause()
		PlayState.PAUSED:
			_resume()
		_:
			_quit()
	return true


func _notification(what: int) -> void:
	# app in secondo piano o finestra che perde il focus: pausa automatica
	if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		if _state == PlayState.PLAYING and _photo_path == "":
			_pause()


func _pause() -> void:
	if _state != PlayState.PLAYING and _state != PlayState.COUNTDOWN:
		return
	_state = PlayState.PAUSED
	_countdown.visible = false
	_clock.pause()
	_router.release_all()
	_router.enabled = false
	_pressed.fill(false)
	_update_pause_values()
	if _practice_panel != null:
		_practice_panel.set_playing(false)
	_set_board_dimmed(true)
	_pause_menu.open("pausa")
	Sfx.play("ui_back")


func _resume() -> void:
	if _state != PlayState.PAUSED:
		return
	_pause_menu.hide()
	_state = PlayState.COUNTDOWN
	_countdown_end = Time.get_ticks_usec() + COUNTDOWN_USEC
	_countdown.text = "2"
	_countdown.visible = true


func _retry() -> void:
	_pause_menu.hide()
	_set_board_dimmed(false)
	_countdown.visible = false
	_clock.stop()
	_start_play()


func _quit() -> void:
	_state = PlayState.DONE
	if _clock != null:
		_clock.stop()
	Router.goto(Router.SONG_SELECT)


func _on_offset_step(delta_ms: float) -> void:
	var path: String = _full_map.osu_path
	var v: float = Settings.map_offset(path) + delta_ms
	Settings.set_map_offset(path, v)
	_clock.map_offset_ms = v  # ms di brano, non scalati col rate
	_update_pause_values()


## Cuffie staccate, Bluetooth collegato...: nuovo profilo (PC), offset aggiornati e pausa.
func _on_audio_device_changed(_device: String, _latency_ms: float) -> void:
	Settings.refresh_audio_profile()
	Settings.apply_offsets_to(_clock, _full_map.osu_path)
	if _state == PlayState.PLAYING or _state == PlayState.COUNTDOWN:
		_pause()


func _on_speed_step(delta: int) -> void:
	if _is_taiko:
		_taiko.scroll_multiplier = clampf(snappedf(_taiko.scroll_multiplier + 0.1 * delta, 0.1), 0.5, 3.0)
		Settings.set_value("taiko_scroll_multiplier", _taiko.scroll_multiplier)
	else:
		_mania.scroll_speed = clampf(_mania.scroll_speed + delta, 1.0, 40.0)
		_settings.scroll_speed = _mania.scroll_speed
		Settings.set_value("scroll_speed", _mania.scroll_speed)
	_update_pause_values()


func _update_pause_values() -> void:
	if _pause_menu == null or _full_map == null:
		return
	var off: float = Settings.map_offset(_full_map.osu_path)
	var speed: String = ("%.1f×" % _taiko.scroll_multiplier).replace(".", ",") if _is_taiko else str(int(_mania.scroll_speed))
	_pause_menu.set_values("%+d ms" % int(off), speed)


# ------------------------------------------------------------------ pratica

## Punti A e B del loop: dalle impostazioni, oppure tutta la mappa se sono -1.
func _setup_practice_range() -> void:
	if _loop_a < 0.0:
		_loop_a = float(_settings.loop_start_ms) if _settings.loop_start_ms >= 0 else float(_full_map.first_object_time_ms())
	if _loop_b < 0.0:
		_loop_b = float(_settings.loop_end_ms) if _settings.loop_end_ms >= 0 else float(_full_map.last_object_end_ms())
	var end_map: float = float(_full_map.last_object_end_ms())
	_loop_a = clampf(_loop_a, 0.0, end_map)
	_loop_b = clampf(_loop_b, _loop_a + 500.0, end_map + 500.0)


## Copia della mappa con i soli oggetti che iniziano tra a e b.
static func _slice(b: BeatmapData, a: float, end: float) -> BeatmapData:
	var out: BeatmapData = b.duplicate_beatmap()
	var kept: Array[HitObjectData] = []
	for o in out.hit_objects:
		if o.time_ms >= a and o.time_ms <= end:
			kept.append(o)
	out.hit_objects = kept
	out.sort_and_reindex()
	return out


func _on_practice_changed(what: String, delta: float) -> void:
	var now: float = _clock.time_ms()
	match what:
		"a":
			_loop_a = now if delta == 0.0 else _loop_a + delta
			_loop_a = clampf(_loop_a, 0.0, _loop_b - 500.0)
		"b":
			_loop_b = now if delta == 0.0 else _loop_b + delta
			_loop_b = maxf(_loop_b, _loop_a + 500.0)
		"rate":
			_settings.custom_rate = clampf(snappedf(_settings.custom_rate + delta, 0.05), ModSystem.RATE_MIN, ModSystem.RATE_MAX)
	_start_play()


# ------------------------------------------------------------------ classifica locale

## Legge i migliori punteggi della mappa (solo l'indice, veloce) e ricostruisce dai replay
## l'andamento dei primi 10 su un thread: niente scatti prima del via. Se un replay manca,
## quel rivale usa il fallback proporzionale.
func _start_leaderboard_load() -> void:
	if _board == null:
		return
	var results: Array[PlayResult] = Game.best_scores(_full_map.osu_path, 50)
	if results.is_empty():
		return  # nessun record: niente classifica
	Game.scores.wait_writes()  # l'ultima partita salvata deve essere su disco
	var paths: Dictionary = {}  # id → file del replay, calcolati qui (il thread non tocca gli autoload)
	for r in results:
		if r.has_meta("score_id"):
			paths[String(r.get_meta("score_id"))] = Game.scores.replay_path(String(r.get_meta("score_id")))
	var loader := func(r: PlayResult) -> Array[HitEvent]:
		var out: Array[HitEvent] = []
		var path: String = String(paths.get(String(r.get_meta("score_id", "")), ""))
		if path == "":
			return out
		var data: Dictionary = ScoreStorage.read_replay(path)
		if not data.is_empty():
			out.assign(data["events"])
		return out
	var provider := LocalLeaderboardProvider.new(results, loader, _full_map, _ruleset.judgeable_count())
	var filter: Dictionary = {"scope": Settings.leaderboard_scope, "mods": _settings.mods.duplicate(),
			"rate": _rate, "with_timelines": Settings.leaderboard_mode == "live",
			"od": snappedf(_full_map.overall_difficulty, DifficultyResolver.FINE_STEP), "map_od": _map_od}
	var key: String = _full_map.osu_path
	_board_task = WorkerThreadPool.add_task(func() -> void: _board_loaded = provider.fetch_entries(key, filter))


## A ogni frame: a lavoro finito prepara lo stato; poi lo aggiorna 10 volte al secondo.
func _update_leaderboard(t: float, delta: float) -> void:
	if _board == null:
		return
	if _board_task >= 0:
		if not WorkerThreadPool.is_task_completed(_board_task):
			return
		WorkerThreadPool.wait_for_task_completion(_board_task)
		_board_task = -1
		if _board_loaded.is_empty():
			return
		var me := LeaderboardEntry.new()
		me.label = "TU"
		me.mods = _settings.mods.duplicate()
		me.rate = _rate
		me.od_used = snappedf(_full_map.overall_difficulty, DifficultyResolver.FINE_STEP)
		me.od_custom = DifficultyResolver.is_custom(_map_od, me.od_used)
		_board_state = LiveLeaderboardState.new()
		_board_state.setup(_board_loaded, me, Settings.leaderboard_mode)
		_board.bind(_board_state)
		_board.visible = true
		_layout()
	if _board_state == null or _state != PlayState.PLAYING:
		return
	_board_tick += delta
	if _board_tick < BOARD_TICK_SEC:
		return
	_board_tick = 0.0
	var progress: float = clampf((t - _first_ms) / maxf(1.0, _last_ms - _first_ms), 0.0, 1.0)
	_board_state.update(t, progress, _score.score, _score.accuracy())
	_board.refresh()


## Fascia sinistra: 4K accanto allo stage, Tamburo sotto la corsia (il recettore è a sinistra).
func _layout_leaderboard(safe: Rect2) -> void:
	if _board == null:
		return
	if _is_taiko:
		var below: float = _taiko.position.y + _taiko.size.y + 48.0
		_board.place(safe, below, safe.end.y - 12.0, safe.size.x)
	else:
		var zones: Array[Rect2] = _router.mania_zones()
		var free: float = (zones[0].position.x - safe.position.x) if zones.size() > 0 else safe.size.x
		_board.place(safe, safe.position.y + 64.0, safe.end.y - 16.0, free)
	if _board_state == null:
		_board.visible = false


func _set_board_dimmed(dim: bool) -> void:
	if _board != null:
		_board.set_dimmed(dim)


# ------------------------------------------------------------------ messaggi e debug

func _show_message(text: String) -> void:
	_message = Label.new()
	_message.text = text
	_message.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_message.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	add_child(_message)


## Screenshot automatico (--foto=, --foto-ms=) ed eventuale pausa (--pausa-ms=), poi esce.
func _debug_capture(t: float) -> void:
	if _pause_ms > -INF and t >= _pause_ms and _state == PlayState.PLAYING:
		_pause_ms = -INF
		_pause()
	if _photo_path == "" or _photo_taken or t < _photo_ms:
		return
	if _photo_ms == -INF and _state != PlayState.PAUSED:
		return
	_photo_taken = true
	await RenderingServer.frame_post_draw
	var img: Image = get_viewport().get_texture().get_image()
	img.save_png(_photo_path)
	print("[gameplay] screenshot salvato: ", _photo_path)
	get_tree().quit()
