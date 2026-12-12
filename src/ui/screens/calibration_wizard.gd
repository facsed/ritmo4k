## Wizard dell'offset a schermo intero (v0.3), sul VERO SongClock e sul VERO playfield.
##
## Le decisioni (fasi, offset da provare, stime) stanno in CalibrationFlow, logica pura e testata.
## Questa schermata fa da adattatore:
##  - SongClock riproduce CalibrationTrack.generate() (metronomo sintetico a 120 BPM);
##  - il playfield (ManiaPlayfield o TaikoPlayfield, la modalità scelta) disegna CalibrationChart;
##  - TouchInputRouter manda tastiera, tocchi e mouse (come un dito) con il tempo dell'evento;
##  - nessun hitsound in tutto il wizard: si sente solo il metronomo.
##
## Fasi: 0 profilo audio → 1 ascolto cieco → 2 allineamento visivo → 3 verifica live → salva.
## Esc / tasto Indietro: chiede conferma e, se si esce, non salva nulla. La traccia audio
## viene liberata all'uscita.
##
## Argomenti di prova (dopo "--"): --modo=4k|tamburo  --fase=0|1|1r|1x|2|2t|3|3r
## (1r = stima affidabile, 1x = stima non affidabile, 2t = tocca a vista, 3r = risultato),
## più quelli di UiScreen: --foto= --size= --attesa=.
class_name CalibrationWizard
extends UiScreen

## Fase 2: la traccia dura 60 s; poco prima della fine si ricomincia da capo.
const ALIGN_LOOP_END_MS := 58000.0
## Volume minimo del metronomo (anche con la musica quasi a zero bisogna sentirlo).
const MIN_VOLUME := 0.5
const PANEL_MAX_W := 470.0
## Tamburo: altezza della corsia (frazione dell'area sicura). Il pannello sta sotto: con 0,28 a
## 720 px i pulsanti di passo della fase 2 finivano tagliati a metà in fondo allo scorrimento.
const TAIKO_LANE_FRACTION := 0.24
## Tamburo: spazio tra corsia e pannello con e senza la barra degli errori (alta 48 px).
const TAIKO_GAP_WITH_BAR := 66.0
const TAIKO_GAP_NO_BAR := 12.0
## Pulsanti «avanti» delle fasi 1 e 2. «Avanti: allineamento ›» e «Avanti: verifica ›» non
## entravano nel pannello del 4K (470 px al massimo) e venivano tagliati: stesso stile di «‹ Fase 1».
const AVANTI_FASE_2 := "Fase 2  ›"
const AVANTI_FASE_3 := "Fase 3  ›"

var _flow: CalibrationFlow
var _clock: SongClock
var _router: TouchInputRouter
var _track: AudioStreamWAV
var _skin: SkinConfig
var _mania: ManiaPlayfield
var _taiko: TaikoPlayfield
var _pressed: Array[bool] = [false, false, false, false]
## true mentre il metronomo gira per la fase corrente.
var _running: bool = false
## Fase 1: true mentre si mostra la spiegazione (prima di "Avvia l'ascolto").
var _listen_intro: bool = false
## Messaggio dell'ultima prova "tocca a vista" (mostrato nel pannello della fase 2).
var _align_note: String = ""
## Modalità foto: la verifica tocca da sola le note restanti (per vedere giudizi e barra).
var _demo_autoplay: bool = false
var _demo_next: int = 0
## v0.6: "generazione" della fase. Cresce a ogni cambio di pannello: una callback rimandata
## (call_deferred, timer) che porta una generazione vecchia non fa più nulla.
var _phase_gen: int = 0

# --- interfaccia
var _top: HBoxContainer
var _title: Label
var _panel: PanelContainer        ## pannello grande (fasi senza tocchi)
var _panel_col: VBoxContainer
var _panel_buttons: HBoxContainer
## Mappa senza note (fasi in cui il playfield è oscurato).
var _empty_map: BeatmapData
var _mini: PanelContainer         ## striscia compatta in alto a destra (fasi con i tocchi)
var _mini_row: HBoxContainer
var _center: VBoxContainer        ## fase 1: contatore dei tocchi al centro
var _center_count: Label
## Sotto la striscia compatta: quali tasti o zone toccare.
var _hint: Label
var _error_bar: CalibrationErrorBar
var _confirm: UiConfirm
# etichette aggiornate dal vivo
var _live_count: Label
var _live_mean: Label
var _visual_value: Label
var _visual_dir: Label
var _visual_slider: HSlider
var _audio_value: Label
var _saved_label: Label


func _build() -> void:
	MusicService.acquire_exclusive(MusicService.Owner.CALIBRATION_WIZARD)  # si sente solo il metronomo
	if not OS.has_feature("mobile"):
		Settings.refresh_audio_profile(false)  # PC: profilo dal dispositivo d'uscita attuale
	var cfg: OffsetConfig = Settings.offset_config()
	_flow = CalibrationFlow.new(_start_mode(), cfg.active_profile, cfg.audio_offset_ms(),
			cfg.visual_offset_ms(Settings.current_refresh_hz()))
	_skin = Game.skin if Game.skin != null else SkinLoader.load_by_name(Settings.skin_name)

	_clock = SongClock.new()
	add_child(_clock)
	_track = CalibrationTrack.generate()
	_clock.load_stream(_track)

	_build_playfield()

	_router = TouchInputRouter.new()
	add_child(_router)
	_router.lane_pressed.connect(_on_lane_pressed)
	_router.lane_released.connect(_on_lane_released)
	_setup_router()

	_error_bar = CalibrationErrorBar.new()
	_error_bar.visible = false
	add_child(_error_bar)

	_center = Ui.vbox(0)
	_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_center.visible = false
	add_child(_center)
	_center_count = Ui.mono("0", 96, Palette.ACCENT_GOLD)
	_center_count.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_center.add_child(_center_count)
	var under := Ui.label("tocchi", "MutedLabel", HORIZONTAL_ALIGNMENT_CENTER)
	_center.add_child(under)

	_hint = Ui.label("", "SmallLabel", HORIZONTAL_ALIGNMENT_RIGHT)
	_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_hint)
	_build_top_bar()
	# Pannello grande: contenuto scorrevole (schermi bassi) + riga di pulsanti sempre visibile.
	_panel = Ui.card("CardPanel")
	add_child(_panel)
	var outer := Ui.vbox(12)
	_panel.add_child(outer)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	Ui.expand(scroll, true, true)
	outer.add_child(scroll)
	_panel_col = Ui.vbox(12)
	Ui.expand(_panel_col)
	scroll.add_child(_panel_col)
	_panel_buttons = Ui.hbox(10)
	outer.add_child(_panel_buttons)
	_mini = Ui.card("CardPanel")
	_mini.visible = false
	add_child(_mini)
	_mini_row = Ui.hbox(10)
	_mini.add_child(_mini_row)

	_confirm = UiConfirm.new()
	add_child(_confirm)
	_confirm.confirmed.connect(_leave)
	_confirm.cancelled.connect(_on_confirm_cancelled)

	# Il router riceve solo i clic che nessun Control ha preso: radice e contenitori a tutto
	# schermo non devono "mangiarli" (STOP è il default dei Control), i pannelli sì.
	for c: Control in [self, safe, body, _center, _error_bar]:
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for c: Control in [_top, _panel, _mini]:
		_router.register_blocked_control(c)

	get_viewport().size_changed.connect(_layout)
	_show_profile()
	if user_args().has("fase") and not is_photo_mode():
		_apply_debug_phase.call_deferred(str(user_args()["fase"]))


func _start_mode() -> int:
	var arg: String = str(user_args().get("modo", "")).to_lower()
	if arg == "tamburo" or arg == "taiko":
		return BeatmapData.Mode.TAIKO
	if arg == "4k":
		return BeatmapData.Mode.MANIA
	if Game.selected_info != null and Game.selected_info.mode == BeatmapData.Mode.TAIKO:
		return BeatmapData.Mode.TAIKO
	return BeatmapData.Mode.MANIA


func _is_taiko() -> bool:
	return _flow.mode == BeatmapData.Mode.TAIKO


## Crea (o ricrea, se cambia la modalità) il playfield vero. Si usa solo la sua API pubblica.
func _build_playfield() -> void:
	if _mania != null:
		_mania.queue_free()
		_mania = null
	if _taiko != null:
		_taiko.queue_free()
		_taiko = null
	_empty_map = CalibrationChart.make_beatmap(_flow.mode, 0.0)  # solo il punto di tempo, nessuna nota
	var b: BeatmapData = _empty_map
	if _is_taiko():
		_taiko = TaikoPlayfield.new()
		_taiko.skin = _skin
		_taiko.scroll_multiplier = Settings.taiko_scroll_multiplier
		add_child(_taiko)
		move_child(_taiko, _clock.get_index() + 1)  # sotto pannelli e sovrimpressioni
		_set_beatmap(b)
	else:
		_mania = ManiaPlayfield.new()
		_mania.skin = _skin
		_mania.scroll_speed = Settings.scroll_speed
		add_child(_mania)
		move_child(_mania, _clock.get_index() + 1)
		_set_beatmap(b)


func _setup_router() -> void:
	_router.setup(_clock, _flow.mode, 4)
	_router.mouse_as_touch = not OS.has_feature("mobile")  # su PC il mouse fa da dito


func _build_top_bar() -> void:
	_top = Ui.hbox(12)
	add_child(_top)
	var back := Ui.button("‹", func() -> void: handle_back(), "GhostButton")
	back.custom_minimum_size = Vector2(UiTheme.BUTTON_HEIGHT, UiTheme.BUTTON_HEIGHT)
	back.add_theme_font_size_override("font_size", 30)
	_top.add_child(back)
	_title = Ui.label("", "HeaderLabel")
	_title.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_top.add_child(_title)


# ------------------------------------------------------------------ disposizione

## Posiziona playfield, pannelli e barra secondo viewport, area sicura e layout touch.
## 4K: playfield a tutto schermo con le colonne VERE del layout touch, pannello nel lato libero.
## Tamburo: corsia in alto, pannello sotto.
func _layout() -> void:
	if _flow == null:
		return
	var vs: Vector2 = get_viewport_rect().size
	var safe: Rect2 = TouchInputRouter.viewport_safe_rect(vs)
	_router.refresh_layout()
	_top.position = safe.position + Vector2(16, 10)
	_top.size = Vector2(safe.size.x * 0.45, UiTheme.BUTTON_HEIGHT)
	var top_bottom: float = _top.position.y + UiTheme.BUTTON_HEIGHT + 10.0
	var panel_rect: Rect2
	if _is_taiko():
		_taiko.position = Vector2(safe.position.x, top_bottom + 6.0)
		_taiko.size = Vector2(safe.size.x, safe.size.y * TAIKO_LANE_FRACTION)
		var below: float = _taiko.position.y + _taiko.size.y
		_error_bar.position = Vector2(safe.get_center().x - 220.0, below + 10.0)
		# Il pannello sta sotto la barra degli errori quando è visibile (risultato della verifica),
		# altrimenti subito sotto la corsia: a 720 px di altezza ogni riga conta.
		var panel_top: float = taiko_panel_top(below, _error_bar.visible)
		panel_rect = Rect2(safe.position.x + 16.0, panel_top, safe.size.x - 32.0, safe.end.y - panel_top - 16.0)
		_center.position = Vector2(safe.get_center().x - 100.0, _taiko.position.y + _taiko.size.y * 0.5 - 70.0)
	else:
		var zones: Array[Rect2] = _mania_zones(safe)
		var bottom: float = TouchLayout.mania_lane_bottom(safe, Settings.mania_bottom_margin)
		_mania.position = Vector2.ZERO
		_mania.size = Vector2(vs.x, bottom)
		_mania.columns_override = zones
		var left: float = zones[0].position.x
		var right: float = zones[3].end.x
		var stage_mid: float = (left + right) * 0.5
		var hit_y: float = bottom * clampf(_skin.hit_position, 240.0, 480.0) / 480.0
		_error_bar.position = Vector2(stage_mid - 220.0, minf((hit_y + bottom) * 0.5 - 12.0, bottom - 54.0))
		var space_r: float = safe.end.x - right
		var space_l: float = left - safe.position.x
		var w: float = clampf(maxf(space_r, space_l) - 40.0, 300.0, PANEL_MAX_W)
		var x: float = safe.position.x + (space_l - w) * 0.5
		if space_r + 40.0 >= space_l:  # a pari spazio il pannello va a destra
			x = right + (space_r - w) * 0.5
		panel_rect = Rect2(x, top_bottom, w, safe.end.y - top_bottom - 16.0)
		_center.position = Vector2(stage_mid - 100.0, bottom * 0.30)
	_error_bar.size = Vector2(440.0, 48.0)
	_center.size = Vector2(200.0, 140.0)
	_panel.position = panel_rect.position
	_panel.size = panel_rect.size
	_panel.custom_minimum_size = Vector2.ZERO
	# Striscia compatta: in alto a destra, nella fascia del titolo (nessuna zona di tocco lì).
	_mini.reset_size()
	var ms: Vector2 = _mini.get_combined_minimum_size()
	_mini.position = Vector2(safe.end.x - ms.x - 16.0, safe.position.y + 6.0)
	_mini.size = ms
	_hint.visible = _mini.visible
	_hint.text = _tap_hint()
	_hint.position = Vector2(safe.end.x - 616.0, _mini.position.y + ms.y + 6.0)
	_hint.size = Vector2(600.0, 24.0)
	# Router: i tocchi sui pannelli non sono colpi. I pannelli sono registrati come Control
	# bloccanti (_build): qui resta solo un bordo di respiro attorno al «‹», piccolo bersaglio.
	_router.blocked_rects = [Rect2(_top.position, Vector2(UiTheme.BUTTON_HEIGHT, UiTheme.BUTTON_HEIGHT)).grow(8.0)]


## Tamburo: quota del pannello sotto la corsia (lane_bottom = fondo della corsia).
static func taiko_panel_top(lane_bottom: float, error_bar_visible: bool) -> float:
	return lane_bottom + (TAIKO_GAP_WITH_BAR if error_bar_visible else TAIKO_GAP_NO_BAR)


## Colonne 4K: quelle vere del layout touch. Il layout verticale ruota lo schermo in partita;
## il wizard resta orizzontale, quindi in quel caso disegna le colonne del layout orizzontale.
func _mania_zones(safe: Rect2) -> Array[Rect2]:
	if Settings.mania_layout == "portrait":
		return TouchLayout.mania_zones(safe, "landscape", Settings.mania_hitbox_height,
				Settings.mania_column_width, Settings.mania_bottom_margin, Settings.mania_stage_offset_x)
	return _router.mania_zones()


# ------------------------------------------------------------------ pannelli: costruzione

func _clear_panel() -> void:
	_phase_gen += 1
	# remove_child subito: con il solo queue_free i figli vecchi resterebbero fino a fine frame
	# e la dimensione minima del pannello li conterebbe ancora.
	for box: Control in [_panel_col, _panel_buttons, _mini_row]:
		for c in box.get_children():
			box.remove_child(c)
			c.queue_free()
	_live_count = null
	_live_mean = null
	_visual_value = null
	_visual_dir = null
	_visual_slider = null
	_audio_value = null
	_saved_label = null


## Mostra il pannello grande (true) o la striscia compatta (false) e riallinea tutto.
## Il router è acceso solo con la striscia compatta, cioè nelle fasi in cui si tocca a tempo:
## con il pannello grande ogni clic è per i pulsanti.
func _use_big_panel(big: bool) -> void:
	_panel.visible = big
	_mini.visible = not big
	_router.set_enabled(not big and not _confirm.visible)
	if not big:
		# Nessun focus nelle fasi a tempo: Spazio o Invio come tasti di corsia non devono premere «Annulla».
		get_viewport().gui_release_focus()
	_layout.call_deferred()


func _header(phase: int, name: String) -> void:
	var l := Ui.label("FASE %d DI 3 · %s" % [phase, name.to_upper()] if phase > 0 else name.to_upper(), "SmallLabel")
	l.add_theme_color_override("font_color", Palette.ACCENT_MANIA)
	_panel_col.add_child(l)
	_title.text = "Calibrazione dell'offset · " + ("Tamburo" if _is_taiko() else "4K")


func _text(t: String, variation: String = "") -> Label:
	var l := Ui.label(t, variation)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_panel_col.add_child(l)
	return l


## Riga di pulsanti in fondo al pannello: [secondario] [principale].
func _buttons(secondary: String, on_secondary: Callable, primary: String, on_primary: Callable) -> void:
	var row: HBoxContainer = _panel_buttons
	if secondary != "":
		var s := Ui.button(secondary, on_secondary, "", 60)
		s.clip_text = true  # il testo non allarga il pannello
		Ui.expand(s)
		row.add_child(s)
	var p := Ui.button(primary, on_primary, "AccentButton", 60)
	p.clip_text = true
	p.focus_mode = Control.FOCUS_ALL
	Ui.expand(p, true, false, 1.3)
	row.add_child(p)
	# Tastiera e controller: Invio preme subito il pulsante principale della fase, Tab/frecce gli altri.
	var gen: int = _phase_gen
	(func() -> void:
		if gen == _phase_gen and is_instance_valid(p) and p.is_visible_in_tree():
			p.grab_focus()).call_deferred()


## Piccolo pulsante di passo (±1, ±10 ms): largo quanto basta, alto per il pollice.
func _step_button(text: String, on_press: Callable) -> Button:
	var b := Ui.button(text, on_press, "", UiTheme.TOUCH_MIN + 4)
	b.custom_minimum_size.x = 64
	b.focus_mode = Control.FOCUS_NONE  # niente focus: Spazio/Invio non devono "premerlo" per errore
	return b


func _mini_label(text: String, color: Color = Palette.TEXT_PRIMARY) -> Label:
	var l := Ui.label(text)
	l.add_theme_color_override("font_color", color)
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_mini_row.add_child(l)
	return l


# ------------------------------------------------------------------ fase 0: profilo

func _show_profile() -> void:
	_stop_clock()
	_listen_intro = false
	_flow.step = CalibrationFlow.Step.PROFILE
	_clear_panel()
	_use_big_panel(true)
	_set_playfield_dim(0.35)
	_error_bar.visible = false
	_center.visible = false
	_header(0, "Prima di iniziare: con cosa ascolti?")
	_text("Ogni modo di ascoltare ha il suo ritardo (il Bluetooth anche 150–250 ms più delle casse). Il risultato si salva sul profilo scelto.", "SmallLabel")
	if not OS.has_feature("mobile"):
		var dev: String = AudioServer.output_device
		_text("Dispositivo d'uscita: %s (profilo preselezionato)" % ("predefinito di sistema" if dev == "Default" else dev), "SmallLabel")
	# Profili in una griglia che va a capo: 2 per riga nel pannello stretto (4K), 4 in quello largo (Tamburo).
	var flow := HFlowContainer.new()
	_panel_col.add_child(flow)
	var group := ButtonGroup.new()
	for id in OffsetConfig.PROFILE_IDS:
		var b: Button = Ui.chip(OffsetConfig.profile_label(id), group)
		b.custom_minimum_size = Vector2(150, UiTheme.TOUCH_MIN)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.button_pressed = id == _flow.profile
		var pid: String = id
		b.pressed.connect(func() -> void:
			_flow.choose_profile(pid, Settings.offset_config().audio_offset_ms(pid))
			_refresh_saved_label())
		flow.add_child(b)
	_saved_label = _text("", "SmallLabel")
	_refresh_saved_label()
	var mode_row := Ui.hbox(12)
	_panel_col.add_child(mode_row)
	var ml := Ui.label("Modalità")
	ml.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	mode_row.add_child(ml)
	var chips := UiChoiceChips.new(["4K", "Tamburo"], 1 if _is_taiko() else 0)
	chips.selected.connect(func(i: int) -> void: _change_mode(BeatmapData.Mode.TAIKO if i == 1 else BeatmapData.Mode.MANIA))
	mode_row.add_child(chips)
	_buttons("Esci", func() -> void: handle_back(), "Inizia  ›", _show_listen_intro)


func _refresh_saved_label() -> void:
	if _saved_label == null:
		return
	var cfg: OffsetConfig = Settings.offset_config()
	var hz: float = Settings.current_refresh_hz()
	_saved_label.text = "Salvati ora: audio %s (%s) · visivo %s (%d Hz)" % [
			UiFormat.signed_ms(cfg.audio_offset_ms(_flow.profile), 0), OffsetConfig.profile_label(_flow.profile),
			UiFormat.signed_ms(cfg.visual_offset_ms(hz), 0), OffsetConfig.refresh_bucket(hz)]


func _change_mode(m: int) -> void:
	if m == _flow.mode:
		return
	_flow.set_mode(m)
	_build_playfield()
	_setup_router()
	_set_playfield_dim(0.35)
	_layout.call_deferred()


# ------------------------------------------------------------------ fase 1: ascolto cieco

func _show_listen_intro() -> void:
	_stop_clock()
	_listen_intro = true
	_clear_panel()
	_use_big_panel(true)
	_set_playfield_dim(0.12)
	_error_bar.visible = false
	_center.visible = false
	_header(1, "Ascolto cieco")
	_text("Senti un click ogni mezzo secondo (uno più acuto ogni 4). Le note non si vedono: conta solo l'orecchio.")
	_text("Tocca a tempo con il click, in una colonna qualsiasi, oppure premi %s. Sono %d battiti: i primi %d servono a entrare nel ritmo e non contano." % [
			" ".join(_keys()), CalibrationFlow.LISTEN_BEATS, CalibrationFlow.DISCARD_BEATS], "MutedLabel")
	_text("Usa le stesse cuffie o casse con cui giochi. Ai tocchi non c'è nessun suono.", "SmallLabel")
	_buttons("‹  Profilo", _show_profile, "Avvia l'ascolto", _start_listen)


## Dove si tocca nelle fasi con i tocchi (tasti da Settings, zone del layout touch).
func _tap_hint() -> String:
	var k: PackedStringArray = _keys()
	if _is_taiko():
		var centre: String = (k[1] + " " + k[2]) if k.size() >= 3 else "F J"
		return "Centro: %s, oppure tocca le zone del centro" % centre
	return "Tasti %s oppure tocca le colonne" % " ".join(k)


func _keys() -> PackedStringArray:
	return Settings.keys_taiko if _is_taiko() else Settings.keys_mania


func _start_listen() -> void:
	_listen_intro = false
	_flow.start_listen()
	_clear_panel()
	_use_big_panel(false)
	_mini_label("Fase 1 · Ascolto cieco", Palette.ACCENT_MANIA)
	_mini_label("Tocca a tempo con il click")
	_mini_row.add_child(Ui.button("Annulla", _show_listen_intro, "", UiTheme.TOUCH_MIN))
	_center.visible = true
	_center_count.text = "0"
	_set_playfield_dim(0.12)
	_start_clock(true)


func _finish_listen() -> void:
	_stop_clock()
	var e: CalibrationStats.Estimate = _flow.finish_listen()
	_center.visible = false
	_clear_panel()
	_use_big_panel(true)
	_header(1, "Stima dell'offset audio")
	var value := Ui.mono(UiFormat.signed_ms(e.offset_ms, 0) if e.sample_count > 0 else "—", 44,
			Palette.ACCENT_GOLD if e.is_reliable else Palette.TEXT_MUTED)
	_panel_col.add_child(value)
	if e.sample_count > 0:
		var ci: String = "±%d ms" % maxi(1, roundi(e.ci95_half_ms)) if is_finite(e.ci95_half_ms) else "± ?"
		_text("Incertezza %s · dispersione %d ms · %d tocchi usati su %d" % [ci, roundi(e.mad_sigma_ms), e.inlier_count, e.sample_count], "SmallLabel")
	var reason := _text(e.reason)
	reason.add_theme_color_override("font_color", Palette.judgement_color(Judgement.Type.GOOD) if e.is_reliable else Palette.ACCENT_GOLD)
	var disp := CalibrationDispersion.new()
	disp.custom_minimum_size.y = 84
	disp.setup(_flow.listen_deltas, e)
	_panel_col.add_child(disp)
	if e.is_reliable:
		_text("Positivo = il suono ti arriva in ritardo: i giudizi si spostano più tardi della stessa quantità.", "SmallLabel")
		_buttons("Ripeti", _start_listen, AVANTI_FASE_2, func() -> void: _show_align())
	else:
		_text("La stima non è affidabile: conviene ripetere. Se salti, resta l'offset audio salvato (%s)." % UiFormat.signed_ms(_flow.audio_offset_ms, 0), "SmallLabel")
		_buttons("Salta", func() -> void: _show_align(), "Ripeti l'ascolto", _start_listen)


# ------------------------------------------------------------------ fase 2: allineamento visivo

## restart = false quando si torna qui dalla prova a vista (il flow è già in ALIGN).
func _show_align(restart: bool = true) -> void:
	if restart:
		_flow.start_align()
	_center.visible = false
	_error_bar.visible = false
	_set_beatmap(_flow.beatmap_for_step())
	_set_playfield_dim(1.0)
	_clear_panel()
	_use_big_panel(true)
	_header(2, "Allineamento visivo")
	_text("Non toccare: guarda le note. Devono sparire sulla linea esattamente sul click.", "")
	_text("Se arrivano dopo il click sposta verso «Note prima», se arrivano prima verso «Note dopo». L'offset audio (%s) è già applicato." % UiFormat.signed_ms(_flow.audio_offset_ms, 0), "MutedLabel")
	var vrow := Ui.hbox(12)
	_panel_col.add_child(vrow)
	_visual_value = Ui.mono("", 34, Palette.ACCENT_MANIA)
	vrow.add_child(_visual_value)
	_visual_dir = Ui.label("", "MutedLabel")
	_visual_dir.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	vrow.add_child(_visual_dir)
	_visual_slider = HSlider.new()
	_visual_slider.min_value = -CalibrationFlow.VISUAL_RANGE_MS
	_visual_slider.max_value = CalibrationFlow.VISUAL_RANGE_MS
	_visual_slider.step = 1.0
	_visual_slider.value = _flow.visual_offset_ms
	_visual_slider.custom_minimum_size.y = UiTheme.TOUCH_MIN
	_visual_slider.focus_mode = Control.FOCUS_NONE
	_visual_slider.value_changed.connect(func(v: float) -> void: _set_visual(v))
	_panel_col.add_child(_visual_slider)
	var ends := Ui.hbox(0)
	_panel_col.add_child(ends)
	var a := Ui.label("‹ Note prima", "SmallLabel")
	Ui.expand(a)
	ends.add_child(a)
	var steps := Ui.hbox(8)
	steps.alignment = BoxContainer.ALIGNMENT_CENTER
	if _is_taiko():
		# Pannello largo e basso (sotto la corsia): i passi stanno sulla riga di «Note prima/dopo».
		a.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		ends.add_child(steps)
		var spacer := Control.new()
		Ui.expand(spacer)
		ends.add_child(spacer)
	else:
		_panel_col.add_child(steps)
	var b_label := Ui.label("Note dopo ›", "SmallLabel", HORIZONTAL_ALIGNMENT_RIGHT)
	b_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	ends.add_child(b_label)
	for d in [-10, -1, 1, 10]:
		var delta: float = float(d)
		steps.add_child(_step_button("%+d" % d, func() -> void: _set_visual(_flow.visual_offset_ms + delta)))
	var alt := Ui.button("Tocca a vista senza audio", _start_align_tap, "GhostButton", UiTheme.TOUCH_MIN)
	_panel_col.add_child(alt)
	if _align_note != "":
		_text(_align_note, "SmallLabel")
	_buttons("‹  Fase 1", _show_listen_intro, AVANTI_FASE_3, _start_verify)
	_refresh_visual_labels()
	_start_clock(true)


func _set_visual(ms: float) -> void:
	_flow.set_visual(ms)
	_clock.visual_offset_ms = _flow.clock_visual_offset()  # effetto immediato sul disegno
	_refresh_visual_labels()


func _refresh_visual_labels() -> void:
	if _visual_value == null:
		return
	_visual_value.text = UiFormat.signed_ms(_flow.visual_offset_ms, 0)
	_visual_dir.text = CalibrationFlow.visual_direction_text(_flow.visual_offset_ms)
	_visual_slider.set_value_no_signal(_flow.visual_offset_ms)


func _start_align_tap() -> void:
	_flow.start_align_tap()
	_clear_panel()
	_use_big_panel(false)
	_mini_label("Fase 2 · A vista, senza audio", Palette.ACCENT_MANIA)
	_mini_label("Tocca quando la nota tocca la linea")
	_live_count = _mini_label("0", Palette.ACCENT_GOLD)
	_mini_row.add_child(Ui.button("Annulla", func() -> void:
		_stop_clock()
		_flow.cancel_align_tap()
		_show_align(false), "", UiTheme.TOUCH_MIN))
	# Senza audio: l'orologio è solo monotono (_start_clock legge audio_audible()).
	_start_clock(false)


func _finish_align_tap() -> void:
	_stop_clock()
	var before: float = _flow.visual_offset_ms
	var e: CalibrationStats.Estimate = _flow.finish_align_tap()
	if e.is_reliable:
		_align_note = "Prova a vista: offset visivo %s (prima %s). Controlla che le note spariscano sul click." % [
				UiFormat.signed_ms(_flow.visual_offset_ms, 0), UiFormat.signed_ms(before, 0)]
	else:
		_align_note = "Prova a vista non affidabile: " + e.reason
	_show_align(false)


# ------------------------------------------------------------------ fase 3: verifica live

func _start_verify() -> void:
	_flow.start_verify()
	if not _flow.verify_ruleset.judged.is_connected(_on_verify_judged):
		_flow.verify_ruleset.judged.connect(_on_verify_judged)
	_set_beatmap(_flow.verify_beatmap)  # set_beatmap azzera anche i cursori del playfield
	_set_playfield_dim(1.0)
	_error_bar.clear()
	_error_bar.set_windows(_flow.verify_ruleset.windows)
	_error_bar.visible = true
	_clear_panel()
	_use_big_panel(false)
	_mini_label("Fase 3 · Verifica", Palette.ACCENT_MANIA)
	_live_count = _mini_label("")
	_live_mean = _mini_label("", Palette.ACCENT_GOLD)
	_mini_row.add_child(_step_button("−1 ms", func() -> void: _nudge_audio(-1.0)))
	_mini_row.add_child(_step_button("+1 ms", func() -> void: _nudge_audio(1.0)))
	_mini_row.add_child(Ui.button("Annulla", func() -> void: _show_align(), "", UiTheme.TOUCH_MIN))
	_refresh_live()
	_demo_next = 0
	_start_clock(true)


func _on_verify_judged(e: HitEvent) -> void:
	if _mania != null:
		_mania.on_judged(e)
	else:
		_taiko.on_judged(e)
	if e.has_offset() and Judgement.is_basic(e.judgement) and not e.is_tail:
		_error_bar.add(e.offset_ms, e.judgement)
	_refresh_live()


## Ritocco fine dell'offset audio: vale subito (anche per le note che stanno arrivando).
func _nudge_audio(delta: float) -> void:
	_flow.nudge_audio(delta)
	_clock.audio_offset_ms = _flow.clock_device_offset()
	_refresh_live()


func _refresh_live() -> void:
	var n: int = _flow.verify_count()
	var mean: float = _flow.verify_mean_ms()
	_error_bar.set_mean(mean)
	if _live_count != null:
		_live_count.text = "%d/%d note" % [n, CalibrationFlow.VERIFY_NOTES]
	if _live_mean != null:
		_live_mean.text = ("Scarto medio %s" % UiFormat.signed_ms(mean)) if n > 0 else "Suona le note"
	if _audio_value != null:
		_audio_value.text = UiFormat.signed_ms(_flow.audio_offset_ms, 0)
	if _mini.visible:
		_layout.call_deferred()  # la striscia cambia larghezza con i numeri


func _show_verify_result() -> void:
	_stop_clock()
	_clear_panel()
	_use_big_panel(true)
	_header(3, "Verifica")
	var n: int = _flow.verify_count()
	var mean: float = _flow.verify_mean_ms()
	_live_mean = Ui.mono(UiFormat.signed_ms(mean), 40, Palette.ACCENT_GOLD)
	_panel_col.add_child(_live_mean)
	var misses: int = 0
	for e in _flow.verify_events():
		if e.judgement == Judgement.Type.MISS:
			misses += 1
	_text("Scarto medio su %d note colpite (%d mancate). Positivo = tocchi in ritardo." % [n, misses], "SmallLabel")
	var verdict: String = "Ottimo: sei in tempo." if absf(mean) <= 3.0 and n >= 8 else (
			"Pochi tocchi validi: meglio ripetere la verifica." if n < 8 else
			"Ritocca l'offset audio di ±1 ms finché lo scarto è vicino a zero, oppure ripeti.")
	_text(verdict)
	var arow := Ui.hbox(8)
	if _is_taiko():
		# pannello basso: etichetta e pulsanti sulla stessa riga (una riga in meno da scorrere)
		var al := Ui.label("Ritocco fine dell'offset audio:", "SmallLabel")
		al.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		arow.add_child(al)
	else:
		_text("Ritocco fine dell'offset audio:", "SmallLabel")
		arow.alignment = BoxContainer.ALIGNMENT_CENTER
	_panel_col.add_child(arow)
	arow.add_child(_step_button("−1", func() -> void: _nudge_audio(-1.0)))
	_audio_value = Ui.mono("", 24, Palette.ACCENT_MANIA)
	_audio_value.custom_minimum_size.x = 110
	_audio_value.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_audio_value.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	arow.add_child(_audio_value)
	arow.add_child(_step_button("+1", func() -> void: _nudge_audio(1.0)))
	var hz: float = Settings.current_refresh_hz()
	_text("Si salva: profilo «%s» audio %s · schermo %d Hz visivo %s" % [OffsetConfig.profile_label(_flow.profile),
			UiFormat.signed_ms(_flow.audio_offset_ms, 0), OffsetConfig.refresh_bucket(hz),
			UiFormat.signed_ms(_flow.visual_offset_ms, 0)], "SmallLabel")
	if _is_taiko():
		# pannello basso del Tamburo: «‹ Allineamento» va nella riga dei pulsanti, sempre visibile
		var tb := Ui.button("‹  Allineamento", func() -> void: _show_align(), "", 60)
		tb.clip_text = true
		Ui.expand(tb)
		_panel_buttons.add_child(tb)
	else:
		var back := Ui.button("‹  Allineamento", func() -> void: _show_align(), "GhostButton", UiTheme.TOUCH_MIN)
		_panel_col.add_child(back)
	_buttons("Ripeti", _start_verify, "Salva sul profilo", _save)
	_refresh_live()
	# Il valore "dal vivo" diventa qui un'etichetta grande: lo aggiorniamo con lo stesso codice.
	_live_mean.text = UiFormat.signed_ms(_flow.verify_mean_ms())


func _save() -> void:
	# Su PC set_active_audio_profile ricorda anche "questo dispositivo usa questo profilo".
	Settings.set_active_audio_profile(_flow.profile)
	Settings.set_device_audio_offset(_flow.audio_offset_ms, _flow.profile)
	Settings.set_visual_offset(_flow.visual_offset_ms)
	UiToast.show_on(self, "Salvato su «%s»: audio %s, visivo %s" % [OffsetConfig.profile_label(_flow.profile),
			UiFormat.signed_ms(_flow.audio_offset_ms, 0), UiFormat.signed_ms(_flow.visual_offset_ms, 0)])
	_release_audio()
	var gen: int = _phase_gen
	var t: SceneTreeTimer = get_tree().create_timer(0.8)
	t.timeout.connect(func() -> void:
		if is_instance_valid(self) and is_inside_tree() and gen == _phase_gen:
			Router.back())


# ------------------------------------------------------------------ orologio e frame

## Avvia il metronomo per la fase corrente (offset del flow copiati nel clock).
func _start_clock(with_lead_in: bool) -> void:
	_clock.configure_offsets(_flow.clock_device_offset(), _flow.clock_visual_offset(), 0.0, 0.0)
	# "Tocca a vista senza audio": nessun suono e tempo solo monotono, mai legato al player.
	_clock.monotonic_only = not _flow.audio_audible()
	_clock.set_volume_linear(maxf(Settings.music_volume, MIN_VOLUME) if _flow.audio_audible() else 0.0)
	_router.release_all()
	_clock.start(0.0, with_lead_in)
	_running = true


func _stop_clock() -> void:
	_running = false
	if _clock != null:
		_clock.stop()
	if _router != null:
		_router.release_all()


func _process(_delta: float) -> void:
	if _flow == null:
		return
	for l in 4:
		_pressed[l] = _router.is_lane_down(l)
	if _taiko != null:
		_taiko.pressed = _pressed
	else:
		_mania.pressed = _pressed
	if not _running or _confirm.visible:
		return
	var t: float = _clock.time_ms()
	var vt: float = _clock.visual_time_at(t)
	if not is_finite(t) or not is_finite(vt):
		return  # mai un tempo non finito verso playfield e statistiche
	match _flow.step:
		CalibrationFlow.Step.LISTEN:
			if _flow.listen_should_end(t + _clock.judge_offset_ms()):
				_finish_listen()
				return
		CalibrationFlow.Step.ALIGN:
			if t > ALIGN_LOOP_END_MS:
				_clock.start(0.0, false)  # da capo: gli stati delle note ripartono da soli
			_set_states(_flow.align_states(vt))
		CalibrationFlow.Step.ALIGN_TAP:
			_set_states(_flow.align_states(vt))
			if _flow.align_tap_should_end(t):
				_finish_align_tap()
				return
		CalibrationFlow.Step.VERIFY:
			_run_demo_autoplay(t)
			_set_states(_flow.verify_states())
			if _flow.verify_update(t):
				_show_verify_result()
	if _taiko != null:
		_taiko.set_time(vt)
	else:
		_mania.set_time(vt)


func _set_states(s: PackedByteArray) -> void:
	if _taiko != null:
		_taiko.states = s
	else:
		_mania.states = s


## Nuova mappa al playfield (set_beatmap riparte anche con i cursori interni) con stati tutti
## "in attesa": il frame successivo li sostituisce con quelli della fase. Non si usano mai stati
## "tutto colpito" per nascondere le note: il playfield farebbe avanzare il suo cursore oltre.
func _set_beatmap(b: BeatmapData) -> void:
	var fresh := PackedByteArray()
	fresh.resize(b.hit_objects.size())
	fresh.fill(Ruleset.ObjectState.PENDING)
	_set_states(fresh)
	if _taiko != null:
		_taiko.set_beatmap(b)
	else:
		_mania.set_beatmap(b)


## "Oscurato": modulazione del playfield. Sotto 0,5 si nascondono anche le note.
func _set_playfield_dim(alpha: float) -> void:
	var pf: Control = _mania
	if _taiko != null:
		pf = _taiko
	if pf == null:
		return
	pf.modulate = Color(1, 1, 1, alpha)
	if alpha < 0.5:
		_set_beatmap(_empty_map)
		if _taiko != null:
			_taiko.set_time(0.0)
		else:
			_mania.set_time(0.0)


# ------------------------------------------------------------------ input

func _on_lane_pressed(lane: int, time_ms: float) -> void:
	if _confirm.visible or not _running:
		return
	match _flow.step:
		CalibrationFlow.Step.LISTEN:
			# Tempo GREZZO: il router dà il tempo di giudizio, che qui ha offset 0, ma la
			# conversione esplicita rende il conto giusto qualunque offset abbia il clock.
			var n: int = _flow.add_listen_tap(time_ms + _clock.judge_offset_ms())
			_center_count.text = str(n)
		CalibrationFlow.Step.ALIGN_TAP:
			if not is_finite(time_ms):
				return
			var k: int = _flow.add_align_tap(time_ms)
			if _live_count != null:
				_live_count.text = str(k)
		CalibrationFlow.Step.VERIFY:
			_flow.verify_press(lane, time_ms)


func _on_lane_released(lane: int, time_ms: float) -> void:
	if _flow.step == CalibrationFlow.Step.VERIFY:
		_flow.verify_release(lane, time_ms)


# ------------------------------------------------------------------ uscita

## Esc / tasto Indietro / "‹": conferma di uscita senza salvare (il metronomo si ferma intanto).
func handle_back() -> bool:
	if _confirm.visible:
		_confirm.dismiss()
		return true
	if _running:
		_clock.pause()
	# Router spento finché la conferma è aperta (un clic per chiuderla non è un colpo).
	_router.set_enabled(false)
	_confirm.ask("Uscire dalla calibrazione?", "Gli offset provati qui non verranno salvati.",
			"Esci senza salvare", "Continua")
	return true


func _on_confirm_cancelled() -> void:
	_router.set_enabled(_mini.visible)  # di nuovo acceso solo nelle fasi a tempo
	if _running and _clock.is_paused():
		_clock.resume()


func _leave() -> void:
	_release_audio()
	Router.back()


## Ferma il clock e libera la traccia sintetica (60 s di audio in memoria).
func _release_audio() -> void:
	_running = false
	if _clock != null:
		_clock.stop()
		_clock.load_stream(null)
	_track = null


func _exit_tree() -> void:
	_phase_gen += 1  # invalida timer e callback rimandate ancora in giro
	_release_audio()
	MusicService.release_exclusive(MusicService.Owner.CALIBRATION_WIZARD)


# ------------------------------------------------------------------ prove e foto

func _on_before_photo() -> void:
	if user_args().has("fase"):
		_apply_debug_phase(str(user_args()["fase"]))


## Porta il wizard in una fase con dati sintetici (seed fisso), per le foto di verifica.
func _apply_debug_phase(fase: String) -> void:
	var beats: PackedFloat64Array = CalibrationFlow.tap_beats()
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	match fase:
		"0", "profilo":
			_show_profile()
		"esci":
			_fake_estimate(rng)
			_show_align()
			handle_back()
		"1", "ascolto":
			_show_listen_intro()
			_start_listen()
			for i in 9:
				_center_count.text = str(_flow.add_listen_tap(beats[i] + rng.randfn(75.0, 6.0)))
			_clock.seek(beats[9] - 200.0)
		"1r", "stima", "1x":
			_show_listen_intro()
			_start_listen()
			var reliable: bool = fase != "1x"
			for i in beats.size():
				if reliable or i % 3 == 0:
					_flow.add_listen_tap(beats[i] + rng.randfn(75.0, 6.0 if reliable else 40.0))
			_finish_listen()
		"2", "allineamento", "2t", "vista":
			_fake_estimate(rng)
			_show_align()
			_set_visual(12.0)
			_clock.seek(5200.0)
			if fase == "2t" or fase == "vista":
				_start_align_tap()
				for i in 10:
					_live_count.text = str(_flow.add_align_tap(beats[i] + _flow.clock_visual_offset() + rng.randfn(20.0, 8.0)))
				_clock.seek(beats[10] - 150.0)
		"3", "verifica", "3r", "risultato":
			_fake_estimate(rng)
			_show_align()
			_start_verify()
			var objs: Array[HitObjectData] = _flow.verify_beatmap.hit_objects
			var upto: int = objs.size() if (fase == "3r" or fase == "risultato") else 9
			for i in upto:
				var t: float = float(objs[i].time_ms) + rng.randfn(2.0, 9.0)
				var lane: int = TaikoRuleset.Lane.DON_LEFT if _is_taiko() else objs[i].column
				_flow.verify_press(lane, t)
				_flow.verify_release(lane, t + 40.0)
				_flow.verify_update(t)
			_demo_next = upto
			_demo_autoplay = true
			if upto >= objs.size():
				_flow.verify_update(float(objs[objs.size() - 1].time_ms) + 2000.0)
				_show_verify_result()
			else:
				_clock.seek(float(objs[upto].time_ms) - 700.0)


## Stima "come se" l'utente avesse fatto la fase 1 con un ritardo di 75 ms.
func _fake_estimate(rng: RandomNumberGenerator) -> void:
	_flow.start_listen()
	for b in CalibrationFlow.tap_beats():
		_flow.add_listen_tap(b + rng.randfn(75.0, 5.0))
	_flow.finish_listen()


## Solo in modalità foto: tocca le note restanti con un piccolo errore casuale.
func _run_demo_autoplay(t: float) -> void:
	if not _demo_autoplay or _flow.verify_beatmap == null:
		return
	var objs: Array[HitObjectData] = _flow.verify_beatmap.hit_objects
	while _demo_next < objs.size() and float(objs[_demo_next].time_ms) + 4.0 <= t:
		var lane: int = TaikoRuleset.Lane.DON_LEFT if _is_taiko() else objs[_demo_next].column
		_flow.verify_press(lane, t)
		_flow.verify_release(lane, t + 40.0)
		_demo_next += 1
