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


func _build() -> void:
	var row := Ui.hbox(int(UiTheme.GAP) + 4)
	Ui.expand(row, true, true)
	body.add_child(row)

	var nav := Ui.vbox(8)
	nav.custom_minimum_size.x = 230
	row.add_child(nav)
	var back := Ui.button("‹  Indietro", func() -> void: handle_back(), "GhostButton")
	back.alignment = HORIZONTAL_ALIGNMENT_LEFT
	nav.add_child(back)
	nav.add_child(Ui.label("Impostazioni", "HeaderLabel"))
	var group := ButtonGroup.new()
	for i in TAB_NAMES.size():
		var b: Button = Ui.chip(TAB_NAMES[i], group)
		b.custom_minimum_size.y = UiTheme.BUTTON_HEIGHT
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		var idx: int = i
		b.pressed.connect(func() -> void: _show_tab(idx))
		nav.add_child(b)
		_tab_buttons.append(b)

	var panel := Ui.card("CardPanel")
	Ui.expand(panel, true, true)
	row.add_child(panel)
	_content = Ui.vbox()
	panel.add_child(_content)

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
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	Ui.expand(scroll, true, true)
	parent.add_child(scroll)
	var col := Ui.vbox(10)
	Ui.expand(col)
	col.add_theme_constant_override("separation", 10)
	scroll.add_child(col)
	return col


func _section(col: Control, title: String) -> void:
	var l := Ui.label(title, "SmallLabel")
	l.add_theme_color_override("font_color", Palette.ACCENT_MANIA)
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
	var row := Ui.hbox(12)
	row.custom_minimum_size.y = UiTheme.TOUCH_MIN + 8
	var l := Ui.label(title)
	l.custom_minimum_size.x = 240
	row.add_child(l)
	var chips := UiChoiceChips.new(labels, maxi(0, values.find(Settings.get(key))))
	chips.selected.connect(func(idx: int) -> void: Settings.set_value(key, values[idx]))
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
	_section(col, "VELOCITÀ")
	_slider(col, "Velocità di scorrimento 4K", "scroll_speed", 1, 40, 1, func(v: float) -> String: return str(roundi(v)))
	_slider(col, "Moltiplicatore Tamburo", "taiko_scroll_multiplier", 0.5, 2.0, 0.05, _fmt_mult)
	_section(col, "PUNTEGGIO E AUDIO")
	_choice(col, "Modalità punteggio", "scoring_mode", ["Classica", "Moderna"],
			[PlaySettings.ScoringMode.CLASSIC, PlaySettings.ScoringMode.MODERN])
	_toggle(col, "Mantieni l'intonazione quando cambia il rate", "keep_pitch")
	_toggle(col, "Suoni dei colpi (hitsound)", "hitsounds_enabled")
	_slider(col, "Volume dei colpi", "hitsound_volume", 0, 1, 0.05, _fmt_percent)
	_toggle(col, "Suoni dell'interfaccia", "ui_sounds_enabled")
	_slider(col, "Volume della musica", "music_volume", 0, 1, 0.05, _fmt_percent)
	_section(col, "SCHERMO DI GIOCO")
	_slider(col, "Oscuramento dello sfondo", "background_dim", 0, 0.95, 0.05, _fmt_percent)
	_toggle(col, "Barra degli errori di tempo", "show_hit_error_bar")
	_toggle(col, "Mostra HUD (punteggio, vita, combo)", "hud_visible")
	_toggle(col, "Tamburo: effetti di colpo al centro del recettore", "taiko_snap_hit_effects")
	_toggle(col, "PC: usa il mouse come un dito (prova dei layout touch)", "debug_mouse_touch")


func _build_offset() -> void:
	var col := _scroll_column(_content)
	_section(col, "OFFSET GLOBALI")
	var note := Ui.label("Valori positivi = giudizi e note più tardi. Il modo più semplice per trovarli è la calibrazione guidata.", "MutedLabel")
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(note)
	_slider(col, "Offset audio", "audio_offset_ms", -300, 300, 1, _fmt_ms)
	_slider(col, "Offset visivo", "visual_offset_ms", -300, 300, 1, _fmt_ms)
	var cal := Ui.button("Calibrazione guidata  ›", func() -> void: Router.goto(Router.CALIBRATION), "AccentButton")
	cal.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	cal.custom_minimum_size.x = 300
	col.add_child(cal)
	_section(col, "AUDIO DEL DISPOSITIVO")
	_slider(col, "Buffer audio richiesto (si applica al riavvio)", "output_latency_ms", 5, 100, 1,
			func(v: float) -> String: return "%d ms" % roundi(v))
	_section(col, "OFFSET PER MAPPA")
	var n: int = Settings.map_offsets.size()
	var info := Ui.label("%d mappe hanno un offset personalizzato (si regola in partita o dai Risultati)." % n, "MutedLabel")
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(info)
	var reset := Ui.button("Azzera gli offset di tutte le mappe", func() -> void:
		Settings.set_value("map_offsets", {})
		UiToast.show_on(self, "Offset delle mappe azzerati")
		_show_tab(TAB_OFFSET))
	reset.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	reset.disabled = n == 0
	col.add_child(reset)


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
	var hint := Ui.label("Trascina le maniglie o lo stage per modificare il layout.", "SmallLabel")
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
		var orient := _choice(col, "Orientamento in partita", "mania_layout", ["Orizzontale", "Verticale"], ["landscape", "portrait"])
		orient.selected.connect(func(_i: int) -> void: _show_tab(TAB_TOUCH))
		_touch_sliders["mania_hitbox_height"] = _slider(col, "Altezza hitbox (quota della corsia)", "mania_hitbox_height", 0.3, 1.0, 0.01, _fmt_percent)
		_touch_sliders["mania_column_width"] = _slider(col, "Larghezza colonne", "mania_column_width", 0.5, 1.6, 0.01, _fmt_mult)
		_touch_sliders["mania_bottom_margin"] = _slider(col, "Margine inferiore", "mania_bottom_margin", 0.0, 0.4, 0.01, _fmt_percent)
		_touch_sliders["mania_stage_offset_x"] = _slider(col, "Spostamento orizzontale", "mania_stage_offset_x", -0.5, 0.5, 0.01, _fmt_percent)
	else:
		_editor.lane_labels = Settings.keys_taiko
		_editor.device_size = Vector2(1280, 720)
		var lay := _choice(col, "Layout", "taiko_layout", ["KDDK", "DDKK", "KKDD", "Tamburo"], ["KDDK", "DDKK", "KKDD", "DRUM"])
		lay.selected.connect(func(_i: int) -> void: _editor.queue_redraw())
		_touch_sliders["taiko_zone_height"] = _slider(col, "Altezza delle fasce", "taiko_zone_height", 0.2, 1.0, 0.01, _fmt_percent)
		_touch_sliders["taiko_drum_inner_radius"] = _slider(col, "Raggio interno (centro)", "taiko_drum_inner_radius", 0.1, 1.5, 0.01, _fmt_mult)
		_touch_sliders["taiko_drum_outer_radius"] = _slider(col, "Raggio esterno (bordo)", "taiko_drum_outer_radius", 0.1, 1.5, 0.01, _fmt_mult)
		_toggle(col, "Tutto il resto dello schermo vale come bordo", "taiko_rim_whole_screen")
		_choice(col, "Proporzioni del campo", "taiko_aspect_lock", ["4:3", "16:9", "Intero"], ["4:3", "16:9", "full"])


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
	_section(col, "4K (COLONNE DA SINISTRA A DESTRA)")
	_key_row(col, "keys_mania", ["Colonna 1", "Colonna 2", "Colonna 3", "Colonna 4"])
	_section(col, "TAMBURO")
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
	_section(col, "SKIN INSTALLATE")
	var names: Array[String] = [""]
	for s in SkinLoader.list_skins():
		names.append(s)
	var group := ButtonGroup.new()
	for n in names:
		var b: Button = Ui.chip("Integrata (procedurale)" if n == "" else n, group)
		b.custom_minimum_size.y = UiTheme.BUTTON_HEIGHT
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.button_pressed = n == Settings.skin_name
		var skin_name: String = n
		b.pressed.connect(func() -> void: _select_skin(skin_name))
		col.add_child(b)
	if names.size() == 1:
		col.add_child(Ui.label("Nessuna skin importata: puoi aggiungerne una da un file .osk.", "MutedLabel"))
	var imp := Ui.button("Importa skin (.osk)  ›", func() -> void: Router.goto(Router.IMPORT))
	imp.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	col.add_child(imp)
	_section(col, "NOTE LUNGHE")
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
