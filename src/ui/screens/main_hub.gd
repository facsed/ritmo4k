## Main Hub: titolo "Ritmo4K", quattro grandi ingressi (Gioca, Importa, Skin & layout touch,
## Calibrazione & impostazioni) e la scorciatoia all'ultima mappa giocata.
## All'apertura verifica la libreria in background (una volta per sessione, Library.verify_once). Grafica procedurale (HubBackdrop).
class_name MainHub
extends UiScreen

var _library_label: Label
var _continue_slot: VBoxContainer
var _quit_armed_until: int = 0


func _add_backdrop() -> void:
	add_child(HubBackdrop.new())


func _build() -> void:
	if Game.skin == null:
		Game.skin = SkinLoader.load_by_name(Settings.skin_name)
	var row := Ui.hbox(36)
	Ui.expand(row, true, true)
	body.add_child(row)

	# Sinistra: identità e stato.
	var left := Ui.vbox(14)
	Ui.expand(left, true, true, 0.9)
	left.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_child(left)
	var title := RichTextLabel.new()
	title.bbcode_enabled = true
	title.fit_content = true
	title.scroll_active = false
	title.autowrap_mode = TextServer.AUTOWRAP_OFF
	title.add_theme_font_size_override("normal_font_size", 84)
	title.text = "Ritmo[color=#%s]4K[/color]" % Palette.ACCENT_MANIA.to_html(false)
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	left.add_child(title)
	var tag := Ui.label("Gioco ritmico a 4 colonne e tamburo, per pollici e tastiera.", "MutedLabel")
	tag.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	left.add_child(tag)
	_library_label = Ui.label("", "SmallLabel")
	left.add_child(_library_label)
	_continue_slot = Ui.vbox(6)
	left.add_child(_continue_slot)

	# Destra: griglia 2×2 di pulsantoni.
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 14)
	Ui.expand(grid, true, false, 1.1)
	grid.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(grid)
	grid.add_child(_tile("Gioca", "Scegli un brano 4K o Tamburo", Palette.ACCENT_MANIA, _on_play, true))
	grid.add_child(_tile("Importa", "Mappe .osz e skin .osk", Palette.ACCENT_KAT,
			func() -> void: Router.goto(Router.IMPORT)))
	grid.add_child(_tile("Skin & layout touch", "Aspetto e zone di tocco", Palette.ACCENT_DON,
			func() -> void: _open_settings(SettingsScreen.TAB_TOUCH)))
	grid.add_child(_tile("Calibrazione & impostazioni", "Offset, audio, tasti", Palette.ACCENT_GOLD,
			func() -> void: _open_settings(SettingsScreen.TAB_OFFSET)))

	Library.scan_started.connect(_update_library_label)
	Library.scan_progress.connect(_on_scan_progress)
	Library.library_changed.connect(_on_library_changed)
	# Cache verificata una volta per sessione (anche quando la lista dalla cache non è vuota).
	Library.verify_once()
	_on_library_changed()


## Pulsantone: titolo grande, sottotitolo e una barra colorata a sinistra.
func _tile(title: String, subtitle: String, color: Color, on_press: Callable, primary: bool = false) -> Button:
	var b := Button.new()
	b.theme_type_variation = "BigTile"
	b.custom_minimum_size = Vector2(250, 150)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.focus_mode = Control.FOCUS_ALL
	b.pressed.connect(on_press)
	if primary:
		b.add_theme_stylebox_override("normal", UiTheme.box(Color(color, 0.14), color, 2, 16))
		b.add_theme_stylebox_override("hover", UiTheme.box(Color(color, 0.22), color, 2, 16))
	var stripe := ColorRect.new()
	stripe.color = color
	stripe.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stripe.anchor_bottom = 1.0
	stripe.offset_left = 14
	stripe.offset_right = 19
	stripe.offset_top = 22
	stripe.offset_bottom = -22
	b.add_child(stripe)
	var col := Ui.vbox(4)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	col.offset_left = 34
	col.offset_right = -14
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	b.add_child(col)
	var t := Ui.label(title)
	t.add_theme_font_size_override("font_size", 26 if primary else 22)
	t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(t)
	var s := Ui.label(subtitle, "SmallLabel")
	s.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	s.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(s)
	return b


func _on_play() -> void:
	Router.goto(Router.SONG_SELECT)


func _open_settings(tab: int) -> void:
	SettingsScreen.initial_tab = tab
	Router.goto(Router.SETTINGS)


func _on_scan_progress(done: int, total: int) -> void:
	_library_label.text = "Scansione della libreria: %d/%d…" % [done, total]


func _update_library_label() -> void:
	if Library.is_scanning():
		_library_label.text = "Scansione della libreria…"
		return
	var n: int = Library.get_all().size()
	_library_label.text = "Libreria: %d mappe" % n if n > 0 else "Libreria vuota: importa un pacchetto .osz per iniziare."


func _on_library_changed() -> void:
	_update_library_label()
	_build_continue()


## Card "Continua" con l'ultima mappa giocata (se è ancora nella libreria).
func _build_continue() -> void:
	for c in _continue_slot.get_children():
		c.queue_free()
	var info: BeatmapInfo = null
	for i in Library.get_all():
		if i.osu_path == Settings.last_played_osu:
			info = i
			break
	if info == null:
		return
	var b := Button.new()
	b.custom_minimum_size = Vector2(0, 76)
	b.focus_mode = Control.FOCUS_ALL
	b.add_theme_stylebox_override("normal", UiTheme.box(Palette.SURFACE_CARD, Palette.BORDER, 1, 14))
	b.pressed.connect(func() -> void:
		SongSelectScreen.preselect_path = info.osu_path
		Router.goto(Router.SONG_SELECT))
	var col := Ui.vbox(2)
	col.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	col.offset_left = 18
	col.offset_right = -18
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(col)
	var k := Ui.label("CONTINUA  ›", "SmallLabel")
	k.add_theme_color_override("font_color", Palette.ACCENT_MANIA)
	k.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(k)
	var t := Ui.label("%s  ·  %s" % [info.display_title(), info.version])
	t.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	t.clip_text = true
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(t)
	_continue_slot.add_child(b)


## Nell'hub Indietro non ha dove tornare: la seconda pressione entro 2 s chiude il gioco.
func handle_back() -> bool:
	var now: int = Time.get_ticks_msec()
	if now < _quit_armed_until:
		get_tree().quit()
	else:
		_quit_armed_until = now + 2000
		UiToast.show_on(self, "Premi di nuovo Indietro per uscire", Palette.TEXT_MUTED)
	return true
