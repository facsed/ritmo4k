## Impostazioni con schede: Gioco, Offset, Layout touch, Tasti PC, Skin.
## Ogni modifica passa da `Settings.set_value(chiave, valore)` (salva e avvisa chi ascolta).
## A sinistra la colonna delle schede (pulsanti grandi), a destra il contenuto.
class_name SettingsScreen
extends UiScreen

const TAB_GAME := 0
const TAB_OFFSET := 1
const TAB_TOUCH := 2
const TAB_KEYS := 3
const TAB_SKIN := 4
const TAB_NAMES: Array[String] = ["Gioco", "Offset", "Layout touch", "Tasti PC", "Skin"]

## Scheda da aprire alla prossima visita (es. il pulsante SKIN del Song Select).
static var initial_tab: int = TAB_GAME

var _tab: int = TAB_GAME
var _tab_buttons: Array[Button] = []
var _content: Control
## Tasti: riassegnazione in corso { "key": "keys_mania"|"keys_taiko", "index": int, "button": Button }.
var _rebinding: Dictionary = {}
## Touch: modalità mostrata nell'editor ("mania" | "taiko") e slider da riallineare dopo un drag.
var _touch_mode: String = "mania"
var _touch_sliders: Dictionary = {}
var _editor: TouchLayoutEditor


const Menu := preload("res://src/ui/theme/resonance_menu.gd")
var _reset_confirm: UiConfirm
var _profile: OptionButton
var _audio_slider: UiLabeledSlider
var _visual_slider: UiLabeledSlider


func _add_backdrop() -> void:
	Menu.install(self)


func _build() -> void:
	var head := Ui.hbox(10)
	body.add_child(head)
	var back := Ui.button("‹", handle_back, "GhostButton", 60)
	back.add_theme_font_size_override("font_size", 36)
	back.tooltip_text = "Indietro"
	head.add_child(back)
	head.add_child(Menu.heading("Impostazioni",44))
	body.add_child(Menu.divider())
	var row := Ui.hbox(32)
	body.add_child(Ui.expand(row,true,true))
	var nav := Ui.vbox(12)
	nav.custom_minimum_size.x = 270
	row.add_child(nav)
	var group := ButtonGroup.new()
	for i in TAB_NAMES.size():
		var b := Ui.chip(TAB_NAMES[i], group)
		b.custom_minimum_size.y = 76
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.icon = Menu.nav_icon(i)
		b.add_theme_constant_override("h_separation",24)
		b.add_theme_font_size_override("font_size",23)
		b.pressed.connect(_show_tab.bind(i))
		nav.add_child(b)
		_tab_buttons.append(b)
	row.add_child(Menu.vertical_line())
	_content = Ui.vbox(0)
	row.add_child(Ui.expand(_content,true,true))
	_reset_confirm = UiConfirm.new()
	add_child(_reset_confirm)
	_reset_confirm.confirmed.connect(func() -> void:
		Settings.set_value("map_offsets", {})
		UiToast.show_on(self, "Offset delle mappe azzerati")
		_show_tab(TAB_OFFSET))

	var args: Dictionary = user_args()
	var start: int = int(args.get("scheda", str(initial_tab)))
	initial_tab = TAB_GAME
	_show_tab(clampi(start, 0, TAB_NAMES.size() - 1))


func _show_tab(i: int) -> void:
	_tab = i
	_rebinding.clear()
	_touch_sliders.clear()
	_editor = null
	for j in _tab_buttons.size():
		_tab_buttons[j].set_pressed_no_signal(j == i)
	for c in _content.get_children():
		c.hide()
		c.queue_free()
	match i:
		TAB_GAME: _build_game()
		TAB_OFFSET: _build_offset()
		TAB_TOUCH: _build_touch()
		TAB_KEYS: _build_keys()
		TAB_SKIN: _build_skin()


## Colonna scorrevole che riempie la scheda.
func _scroll_column(parent: Control) -> VBoxContainer:
	var scroll := ScrollContainer.new()
	scroll.follow_focus = true
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	Ui.expand(scroll, true, true)
	parent.add_child(scroll)
	var col := Ui.vbox(17)
	Ui.expand(col)
	scroll.add_child(col)
	return col


func _section(col: Control, title: String) -> void:
	if col.get_child_count() > 0:
		col.add_child(Menu.divider())
	var l := Menu.heading(title, 29)
	l.add_theme_color_override("font_color", Palette.LAVENDER)
	col.add_child(l)


func _slider(col: Control, title: String, key: String, min_v: float, max_v: float, step_v: float,
		fmt: Callable = Callable()) -> UiLabeledSlider:
	var s := UiLabeledSlider.new(title, min_v, max_v, step_v, float(Settings.get(key)), fmt)
	s.value_changed.connect(func(v: float) -> void: Settings.set_value(key, v))
	col.add_child(s)
	return s


func _toggle(col: Control, title: String, key: String) -> void:
	col.add_child(Ui.toggle(title, bool(Settings.get(key)), func(on: bool) -> void: Settings.set_value(key, on)))


## Riga "titolo + chip a scelta singola" per valori testuali.
func _choice(col: Control, title: String, key: String, labels: Array, values: Array) -> UiChoiceChips:
	var row: BoxContainer = Ui.vbox(6) if _tab == TAB_TOUCH else Ui.hbox(12)
	row.custom_minimum_size.y = 56
	var l := Ui.label(title)
	l.custom_minimum_size.x = 240
	row.add_child(l)
	var chips := UiChoiceChips.new(labels, maxi(0, values.find(Settings.get(key))))
	chips.selected.connect(func(idx: int) -> void: Settings.set_value(key, values[idx]))
	for button in chips.buttons:
		button.custom_minimum_size.y = 56
	row.add_child(chips)
	col.add_child(row)
	return chips


static func _fmt_percent(v: float) -> String:
	return "%d%%" % roundi(v * 100.0)


static func _fmt_ms(v: float) -> String:
	return UiFormat.signed_ms(v, 0)


static func _fmt_mult(v: float) -> String:
	return UiFormat.decimal(v, 2) + "×"


# ------------------------------------------------------------------ schede

func _build_game() -> void:
	var col := _scroll_column(_content)
	_section(col, "Velocità")
	_slider(col, "Velocità di scorrimento 4K", "scroll_speed", 1, 40, 1, func(v: float) -> String: return str(roundi(v)))
	_slider(col, "Moltiplicatore Tamburo", "taiko_scroll_multiplier", 0.5, 2.0, 0.05, _fmt_mult)
	_section(col, "Campo di gioco")
	_choice(col, "Orientamento 4K in partita", "mania_layout", ["Orizzontale", "Verticale"], ["landscape", "portrait"])
	_choice(col, "Proporzioni Tamburo", "taiko_aspect_lock", ["4:3", "16:9", "Intero"], ["4:3", "16:9", "full"])
	_section(col, "Punteggio e audio")
	_choice(col, "Modalità punteggio", "scoring_mode", ["Classica", "Moderna"],
			[PlaySettings.ScoringMode.CLASSIC, PlaySettings.ScoringMode.MODERN])
	_toggle(col, "Mantieni l'intonazione quando cambia il rate", "keep_pitch")
	_toggle(col, "Suoni dei colpi (hitsound)", "hitsounds_enabled")
	_slider(col, "Volume dei colpi", "hitsound_volume", 0, 1, 0.05, _fmt_percent)
	_toggle(col, "Suoni dell'interfaccia", "ui_sounds_enabled")
	_slider(col, "Volume della musica", "music_volume", 0, 1, 0.05, _fmt_percent)
	_toggle(col, "Musica nei menu (player «Continua» dell'hub)", "music_in_menus")
	if not OS.has_feature("mobile"):
		_toggle(col, "Pausa della musica quando la finestra perde il focus", "pause_music_on_unfocus")
	_section(col, "Classifica in partita")
	_choice(col, "Classifica locale", "leaderboard_mode", ["Al tempo t", "Punteggi finali", "Nascosta"],
			["live", "final", "hidden"])
	_choice(col, "Confronta con", "leaderboard_scope", ["Tutti i record", "Stesse mod e velocità"], ["all", "same"])
	_section(col, "Schermo di gioco")
	_slider(col, "Oscuramento dello sfondo", "background_dim", 0, 0.95, 0.05, _fmt_percent)
	_toggle(col, "Barra degli errori di tempo", "show_hit_error_bar")
	_toggle(col, "Mostra HUD (punteggio, vita, combo)", "hud_visible")
	_toggle(col, "Tamburo: effetti di colpo al centro del recettore", "taiko_snap_hit_effects")
	_toggle(col, "Pratica: pannello ridotto a linguetta", "practice_panel_collapsed")
	_toggle(col, "PC: usa il mouse come un dito (prova dei layout touch)", "debug_mouse_touch")
	_section(col, "Grafica")
	_choice(col, "Sincronia verticale (PC)", "vsync_mode", ["Veloce", "Attiva", "Spenta"], ["mailbox", "on", "off"])
	_choice(col, "Limite di fotogrammi", "max_fps", ["Nessuno", "60", "120", "144", "240"], [0, 60, 120, 144, 240])
	_toggle(col, "Mostra le prestazioni (draw call, tempo per frame)", "debug_perf_overlay")


## Scheda Offset: modello a 3 livelli (profilo del dispositivo audio, schermo, mappa).
## Ordine: prima la calibrazione guidata (il modo consigliato), poi i tre livelli dal più
## generale al più specifico, in fondo le opzioni avanzate. Formule in OffsetConfig / SongClock.
func _build_offset() -> void:
	var col := _scroll_column(_content)
	var cfg: OffsetConfig = Settings.offset_config()
	var hz: float = Settings.current_refresh_hz()
	var bucket: int = OffsetConfig.refresh_bucket(hz)
	var header := Ui.hbox(16)
	col.add_child(header)
	header.add_child(Ui.expand(Menu.heading("Calibrazione guidata", 38)))
	var launch := Menu.Launch.new()
	launch.pressed.connect(func() -> void:
		initial_tab = TAB_OFFSET
		Router.goto(Router.CALIBRATION))
	header.add_child(launch)
	col.add_child(Menu.divider())
	var row := Ui.hbox(16)
	var label := Ui.label("Profilo audio")
	label.add_theme_font_size_override("font_size",24)
	row.add_child(Ui.expand(label))
	_profile = OptionButton.new()
	_profile.custom_minimum_size = Vector2(365,58)
	_profile.add_theme_font_size_override("font_size",22)
	for id in OffsetConfig.PROFILE_IDS:
		_profile.add_item(OffsetConfig.profile_label(id))
	_profile.select(maxi(0, OffsetConfig.PROFILE_IDS.find(cfg.active_profile)))
	_profile.item_selected.connect(func(i: int) -> void:
		Settings.set_active_audio_profile(OffsetConfig.PROFILE_IDS[i])
		_show_tab(TAB_OFFSET))
	row.add_child(_profile)
	col.add_child(row)
	col.add_child(Menu.divider())
	_audio_slider = UiLabeledSlider.new("Offset audio", -300, 300, 1, cfg.audio_offset_ms(), _fmt_ms)
	_audio_slider.value_changed.connect(func(v: float) -> void: Settings.set_device_audio_offset(v))
	col.add_child(_audio_slider)
	col.add_child(Menu.divider())
	_visual_slider = UiLabeledSlider.new("Offset visivo · %d Hz" % bucket, -300, 300, 1, cfg.visual_offset_ms(hz), _fmt_ms)
	col.add_child(_visual_slider)
	col.add_child(Menu.divider())
	var note := Ui.label("La guida comprende ascolto, allineamento e verifica. Un offset positivo ritarda i giudizi o la comparsa delle note.", "MutedLabel")
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(note)
	_section(col, "Profili e schermo")
	if not OS.has_feature("mobile"):
		_build_output_device_row(col)
	var others: PackedStringArray = []
	for id in OffsetConfig.PROFILE_IDS:
		if id != cfg.active_profile:
			others.append("%s %s" % [OffsetConfig.profile_label(id), UiFormat.signed_ms(cfg.audio_offset_ms(id), 0)])
	var hint := Ui.label("Altri profili: " + " · ".join(others) + "." +
			(" Su Android il profilo si sceglie qui." if OS.has_feature("mobile") else " Su PC il profilo segue il dispositivo d'uscita."), "SmallLabel")
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(hint)

	var vhint := Ui.label("", "SmallLabel")
	vhint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(vhint)
	_visual_slider.value_changed.connect(func(v: float) -> void:
		Settings.set_visual_offset(v)
		_update_visual_hint(vhint, hz))
	_update_visual_hint(vhint, hz)
	_build_advanced(col)


func _update_visual_hint(vhint: Label, hz: float) -> void:
	var cfg := Settings.offset_config()
	var bucket := OffsetConfig.refresh_bucket(hz)
	var saved_hz: Array = cfg.visual_offsets.keys()
	saved_hz.sort()
	var parts: PackedStringArray = []
	for k in saved_hz:
		parts.append("%d Hz %s" % [int(k), UiFormat.signed_ms(float(cfg.visual_offsets[k]), 0)])
	var vtext: String = "Positivo = note disegnate più tardi. "
	if not cfg.has_visual_offset_for(hz) and not cfg.visual_offsets.is_empty():
		vtext += "Per %d Hz non c'è un valore: si usa quello della frequenza più vicina finché non lo muovi. " % bucket
	vtext += ("Salvati: " + " · ".join(parts) + ".") if not parts.is_empty() else "Nessuna frequenza calibrata."
	vhint.text = vtext


func _build_advanced(col: VBoxContainer) -> void:
	# 4. Mappa: si regola in partita (pausa) o dai Risultati.
	_section(col, "Offset per mappa")
	var n: int = UiFormat.map_offsets_count(Settings.map_offsets)
	var info := Ui.label("%s un offset personalizzato (in ms di brano: si regola in pausa o con «Applica lo scarto medio» nei Risultati)." % UiFormat.map_offsets_phrase(n), "MutedLabel")
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(info)
	var reset := Ui.button("Azzera gli offset di tutte le mappe", func() -> void:
		_reset_confirm.ask("Azzerare gli offset delle mappe?", "Gli offset audio e visivi rimangono invariati.", "Azzera", "Annulla"))
	reset.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	reset.disabled = n == 0
	col.add_child(reset)

	# 5. Avanzate.
	_section(col, "Avanzate")
	_slider(col, "Offset dei file .mp3", "mp3_offset_ms", -100, 100, 1, _fmt_ms)
	var mp3_note := Ui.label("Di solito 0: il gioco decodifica gli mp3 senza ritardo iniziale. Serve solo per mappe tarate su programmi che non lo tolgono.", "SmallLabel")
	mp3_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(mp3_note)
	_slider(col, "Buffer audio richiesto (si applica al riavvio)", "output_latency_ms", 5, 100, 1,
			func(v: float) -> String: return "%d ms" % roundi(v))
	_toggle(col, "Diagnostica dell'orologio in partita (debug)", "debug_clock_overlay")

## PC: scelta del dispositivo d'uscita. Il profilo audio segue il dispositivo (associazione salvata).
func _build_output_device_row(col: Control) -> void:
	var row := Ui.hbox(12)
	row.custom_minimum_size.y = UiTheme.TOUCH_MIN + 8
	var l := Ui.label("Dispositivo d'uscita")
	l.custom_minimum_size.x = 240
	row.add_child(l)
	var devices: PackedStringArray = AudioServer.get_output_device_list()
	var pick := OptionButton.new()
	pick.custom_minimum_size = Vector2(360, UiTheme.TOUCH_MIN)
	pick.fit_to_longest_item = false
	pick.clip_text = true
	for i in devices.size():
		pick.add_item("Predefinito di sistema" if devices[i] == "Default" else devices[i], i)
	pick.select(maxi(0, devices.find(AudioServer.output_device)))
	pick.item_selected.connect(func(i: int) -> void:
		Settings.set_value("audio_output_device", devices[i])
		_show_tab(TAB_OFFSET))
	row.add_child(pick)
	col.add_child(row)


func _build_touch() -> void:
	var row := Ui.hbox(16)
	Ui.expand(row, true, true)
	_content.add_child(row)
	# Sinistra: anteprima ed editor a dito.
	var left := Ui.vbox(8)
	Ui.expand(left, true, true, 1.0)
	row.add_child(left)
	var mode_chips := UiChoiceChips.new(["4K", "Tamburo"], 0 if _touch_mode == "mania" else 1)
	mode_chips.selected.connect(func(i: int) -> void:
		_touch_mode = "mania" if i == 0 else "taiko"
		_show_tab(TAB_TOUCH))
	left.add_child(mode_chips)
	_editor = TouchLayoutEditor.new()
	_editor.mode = _touch_mode
	Ui.expand(_editor, true, true)
	_editor.changed.connect(_on_editor_changed)
	_editor.committed.connect(_on_editor_committed)
	left.add_child(_editor)
	var hint := Ui.label("Trascina le maniglie per regolare solo le zone di tocco. Salvataggio al rilascio.", "SmallLabel")
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	left.add_child(hint)
	# Destra: gli stessi valori con slider precisi.
	var right_box := Ui.vbox(0)
	Ui.expand(right_box, true, true, 1.15)
	row.add_child(right_box)
	var col := _scroll_column(right_box)
	if _touch_mode == "mania":
		_editor.lane_labels = Settings.keys_mania
		_editor.device_size = Vector2(720, 1280) if Settings.mania_layout == "portrait" else Vector2(1280, 720)
		_touch_sliders["mania_hitbox_height"] = _slider(col, "Altezza zone di tocco", "mania_hitbox_height", 0.3, 1.0, 0.01, _fmt_percent)
		_touch_sliders["mania_column_width"] = _slider(col, "Larghezza zone di tocco", "mania_column_width", 0.5, 1.6, 0.01, _fmt_mult)
		_touch_sliders["mania_bottom_margin"] = _slider(col, "Estensione inferiore", "mania_bottom_margin", 0.0, 0.4, 0.01, _fmt_percent)
		_touch_sliders["mania_stage_offset_x"] = _slider(col, "Spostamento orizzontale", "mania_stage_offset_x", -0.5, 0.5, 0.01, _fmt_percent)
	else:
		_editor.lane_labels = Settings.keys_taiko
		_editor.device_size = Vector2(1280, 720)
		var lay := _choice(col, "Layout", "taiko_layout", ["KDDK", "DDKK", "KKDD", "Tamburo"], ["KDDK", "DDKK", "KKDD", "DRUM"])
		lay.selected.connect(func(_i: int) -> void: _editor.queue_redraw())
		_touch_sliders["taiko_zone_height"] = _slider(col, "Altezza delle fasce", "taiko_zone_height", 0.2, 1.0, 0.01, _fmt_percent)
		_touch_sliders["taiko_drum_inner_radius"] = _slider(col, "Raggio interno (centro)", "taiko_drum_inner_radius", 0.1, 1.0, 0.01, _fmt_mult)
		_touch_sliders["taiko_drum_outer_radius"] = _slider(col, "Raggio esterno (bordo)", "taiko_drum_outer_radius", 0.1, 1.5, 0.01, _fmt_mult)
		_toggle(col, "Tutto il resto dello schermo vale come bordo", "taiko_rim_whole_screen")


## Durante il trascinamento: valore applicato subito (anteprima dal vivo) senza salvare.
func _on_editor_changed(key: String, value: float) -> void:
	Settings.set(key, value)
	if _touch_sliders.has(key):
		(_touch_sliders[key] as UiLabeledSlider).set_value_no_signal(value)
	if _editor != null:
		_editor.queue_redraw()


## Al rilascio: salvataggio vero.
func _on_editor_committed(key: String, value: float) -> void:
	Settings.set_value(key, value)


func _build_keys() -> void:
	var col := _scroll_column(_content)
	var note := Ui.label("Tocca un tasto e poi premi quello nuovo sulla tastiera (Esc annulla). Se il tasto è già usato, i due si scambiano.", "MutedLabel")
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(note)
	_section(col, "4K (colonne da sinistra a destra)")
	_key_row(col, "keys_mania", ["Colonna 1", "Colonna 2", "Colonna 3", "Colonna 4"])
	_section(col, "Tamburo")
	_key_row(col, "keys_taiko", ["Bordo sx", "Centro sx", "Centro dx", "Bordo dx"])
	var reset := Ui.button("Ripristina D F J K", func() -> void:
		Settings.set_value("keys_mania", PackedStringArray(["D", "F", "J", "K"]))
		Settings.set_value("keys_taiko", PackedStringArray(["D", "F", "J", "K"]))
		_show_tab(TAB_KEYS))
	reset.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	col.add_child(reset)


func _key_row(col: Control, key: String, names: Array) -> void:
	var row := Ui.hbox(10)
	col.add_child(row)
	var keys: PackedStringArray = Settings.get(key)
	for i in names.size():
		var cell := Ui.vbox(4)
		Ui.expand(cell)
		cell.add_child(Ui.label(String(names[i]), "SmallLabel", HORIZONTAL_ALIGNMENT_CENTER))
		var b := Ui.button(keys[i] if i < keys.size() else "?", Callable(), "", 64)
		b.add_theme_font_size_override("font_size", 26)
		var idx: int = i
		b.pressed.connect(func() -> void: _start_rebind(key, idx, b))
		cell.add_child(b)
		row.add_child(cell)


func _start_rebind(key: String, index: int, b: Button) -> void:
	if not _rebinding.is_empty():
		(_rebinding["button"] as Button).text = (Settings.get(_rebinding["key"]) as PackedStringArray)[_rebinding["index"]]
	_rebinding = {"key": key, "index": index, "button": b}
	b.text = "…"


func _input(event: InputEvent) -> void:
	if _rebinding.is_empty() or not (event is InputEventKey and event.pressed and not event.echo):
		return
	get_viewport().set_input_as_handled()
	var k: InputEventKey = event
	var key: String = _rebinding["key"]
	var index: int = _rebinding["index"]
	var keys: PackedStringArray = (Settings.get(key) as PackedStringArray).duplicate()
	if k.keycode != KEY_ESCAPE:
		var code: Key = k.physical_keycode if k.physical_keycode != KEY_NONE else k.keycode
		var name: String = OS.get_keycode_string(code)
		var other: int = keys.find(name)
		if other >= 0 and other != index:
			keys[other] = keys[index]  # scambio: nessun tasto resta doppio
		keys[index] = name
		Settings.set_value(key, keys)
	_rebinding.clear()
	_show_tab(TAB_KEYS)


func _build_skin() -> void:
	var col := _scroll_column(_content)
	_section(col, "Skin installate")
	var names: Array[String] = [""]
	for s in SkinLoader.list_skins():
		names.append(s)
	var group := ButtonGroup.new()
	for n in names:
		var b: Button = Ui.chip("Integrata (procedurale)" if n == "" else n, group)
		b.custom_minimum_size.y = UiTheme.BUTTON_HEIGHT
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.clip_text = true
		b.tooltip_text = b.text
		b.button_pressed = n == Settings.skin_name
		var skin_name: String = n
		b.pressed.connect(func() -> void: _select_skin(skin_name))
		col.add_child(b)
	if names.size() == 1:
		col.add_child(Ui.label("Nessuna skin importata: puoi aggiungerne una da un file .osk.", "MutedLabel"))
	var imp := Ui.button("Importa skin (.osk)  ›", func() -> void:
		initial_tab = TAB_SKIN
		Router.goto(Router.IMPORT))
	imp.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	col.add_child(imp)
	_section(col, "Note lunghe")
	_slider(col, "Taglio visivo della coda LN", "ln_visual_cut_ms", 0, 300, 5,
			func(v: float) -> String: return "%d ms" % roundi(v))
	var note := Ui.label("Accorcia la coda disegnata delle note lunghe (utile con skin dalle code molto alte). Non cambia i giudizi.", "SmallLabel")
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(note)


func _select_skin(skin_name: String) -> void:
	Settings.set_value("skin_name", skin_name)
	Game.skin = SkinLoader.load_by_name(skin_name)
	UiToast.show_on(self, "Skin attiva: " + ("integrata" if skin_name == "" else skin_name))


func handle_back() -> bool:
	if _reset_confirm.visible:
		_reset_confirm.hide()
		return true
	if not _rebinding.is_empty():
		_rebinding.clear()
		_show_tab(_tab)
		return true
	Router.back()
	return true


func _on_before_photo() -> void:
	if user_args().get("azione", "") == "tamburo":
		_touch_mode = "taiko"
		_show_tab(TAB_TOUCH)
