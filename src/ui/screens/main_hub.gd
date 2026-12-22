## Home a temi (HubTheme): illustrazione, menu e lettore. Il trasporto resta di proprietà di MusicService.
class_name MainHub
extends UiScreen

const MOTION_ITEM := 100

var _sky: HubBackdrop
var _stage: Control
var _composition := HomeComposition.new()
var _title: HubControls.Title
var _play: HubControls.Action
var _import: HubControls.Action
var _skin: HubControls.Action
var _library_label: HubControls.Pill
var _theme_pill: HubControls.Pill
var _settings: Button
var _player_card: MusicPlayerCard
var _quit_armed_until: int = 0
## Movimento dei comandi: [controllo, da dove entra (unità), ritardo (s), quanto segue lo sguardo].
var _movers: Array[Array] = []
var _age: float = 0.0
const ENTER_SEC := 0.55


const CoverJob := preload("res://src/ui/logic/cover_job.gd")
const AVATAR := "user://guest.png"
var _access: Button
var _profile: UiDrawer
var _nickname := LineEdit.new()
var _manual := CheckButton.new()
var _date := LineEdit.new()
var _avatar := TextureRect.new()
var _message := Label.new()
var _photo_job: CoverJob
var _logout: Button


func _add_backdrop() -> void:
	_sky = HubBackdrop.new()
	add_child(_sky)


## I comandi stanno su un livello a tutto schermo e non in contenitori: posizione, grandezza e
## caratteri vengono da HomeComposition, la stessa che inquadra l'illustrazione.
func _build() -> void:
	Game.library_request = ""
	if Game.skin == null:
		Game.skin = SkinLoader.load_by_name(Settings.skin_name)
	_stage = Control.new()
	_stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_stage)
	_stage.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_title = HubControls.Title.new()
	_title.accessibility_name = "Ritmo4K"
	_stage.add_child(_title)
	_play = _action("Gioca", HubControls.Action.Glyph.PLAY, _on_play, true)
	_import = _action("Importa", HubControls.Action.Glyph.IMPORT, func() -> void: Router.goto(Router.IMPORT))
	_skin = _action("Skin e layout", HubControls.Action.Glyph.SKIN, func() -> void: _open_settings(SettingsScreen.TAB_TOUCH))
	_library_label = HubControls.Pill.new(HubControls.Pill.Glyph.FOLDER)
	_stage.add_child(_library_label)
	_build_theme_menu()
	_access = Button.new()
	_access.pressed.connect(_open_profile)
	_access.icon_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_access.clip_text = true
	_access.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_stage.add_child(_access)
	_settings = Button.new()
	_settings.pressed.connect(func() -> void: _open_settings(SettingsScreen.TAB_OFFSET))
	_settings.tooltip_text = "Calibrazione e impostazioni"
	_settings.accessibility_name = _settings.tooltip_text
	_settings.draw.connect(_draw_gear)
	_stage.add_child(_settings)
	_player_card = MusicPlayerCard.new()
	_player_card.open_requested.connect(_on_player_open)
	_stage.add_child(_player_card)
	_build_profile()
	_stage.resized.connect(_layout)
	_layout()
	_prepare_motion()

	Imports.changed.connect(_update_library_label)
	Library.scan_started.connect(_update_library_label)
	Library.scan_progress.connect(_on_scan_progress)
	Library.library_changed.connect(_on_library_changed)
	# Cache verificata una volta per sessione (anche quando la lista dalla cache non è vuota).
	Library.verify_once()
	_on_library_changed()


func _prepare_motion() -> void:
	_movers = [[_title, Vector2(-70, 0), 0.0, 5.0], [_play, Vector2(-90, 0), 0.06, 7.0], [_import, Vector2(-90, 0), 0.12, 7.0],
			[_skin, Vector2(-90, 0), 0.18, 7.0], [_library_label, Vector2(-70, 0), 0.24, 6.0], [_theme_pill, Vector2(-70, 0), 0.30, 6.0],
			[_access, Vector2(0, -60), 0.16, 4.0], [_settings, Vector2(0, -60), 0.22, 4.0], [_player_card, Vector2(0, 90), 0.20, 3.0]]
	for entry in _movers:
		var item: Control = entry[0]
		# Solo visivo: tocco e disposizione restano dove li mette HomeComposition.
		item.offset_transform_enabled = true
		item.offset_transform_visual_only = true
		item.offset_transform_pivot_ratio = Vector2(0.5, 0.5)
	_set_motion(Settings.hub_motion)


func _set_motion(on: bool) -> void:
	_sky.set_motion(on)
	set_process(on)
	if on:
		_process(0.0)
		return
	for entry in _movers:
		var item: Control = entry[0]
		item.offset_transform_position = Vector2.ZERO
		item.modulate.a = 1.0
	_title.rest()
	for button: HubControls.Action in [_play, _import, _skin]:
		button.rest()


## Entrata scaglionata all'apertura, poi i comandi seguono appena lo sguardo e la musica.
func _process(delta: float) -> void:
	_age += delta
	var u: float = _composition.unit
	for entry in _movers:
		var item: Control = entry[0]
		var t: float = clampf((_age - float(entry[2])) / ENTER_SEC, 0.0, 1.0)
		var left: float = pow(1.0 - t, 3.0)
		item.offset_transform_position = ((entry[1] as Vector2) * left + _sky.look * float(entry[3])) * u
		item.modulate.a = 1.0 - left
	_title.animate(_sky.clock)
	for button: HubControls.Action in [_play, _import, _skin]:
		button.animate(_sky.clock, _sky.beat, delta)


func _action(caption: String, glyph: int, callback: Callable, primary: bool = false) -> HubControls.Action:
	var button := HubControls.Action.new(caption, glyph, primary)
	button.pressed.connect(callback)
	_stage.add_child(button)
	return button


func _current_theme() -> HubTheme:
	return HubTheme.by_id(Settings.hub_theme)


func _build_theme_menu() -> void:
	_theme_pill = HubControls.Pill.new(HubControls.Pill.Glyph.PALETTE)
	_theme_pill.tooltip_text = "Scegli il tema della home"
	_stage.add_child(_theme_pill)
	var options: PopupMenu = _theme_pill.get_popup()
	for i in HubTheme.all().size():
		options.add_radio_check_item(HubTheme.all()[i].title, i)
	options.add_separator()
	options.add_check_item("Animazioni", MOTION_ITEM)
	options.id_pressed.connect(_on_theme_menu)
	_theme_pill.about_to_popup.connect(_sync_theme_menu)


func _sync_theme_menu() -> void:
	var options: PopupMenu = _theme_pill.get_popup()
	for i in HubTheme.all().size():
		options.set_item_checked(options.get_item_index(i), HubTheme.all()[i] == _current_theme())
	options.set_item_checked(options.get_item_index(MOTION_ITEM), Settings.hub_motion)
	HubControls.style_popup(options, _current_theme(), maxf(1.0, _composition.unit))


func _on_theme_menu(id: int) -> void:
	if id == MOTION_ITEM:
		Settings.set_value("hub_motion", not Settings.hub_motion)
		_set_motion(Settings.hub_motion)
		return
	var chosen: HubTheme = HubTheme.all()[id]
	if chosen == _current_theme():
		return
	Settings.set_value("hub_theme", chosen.id)
	HubTheme.activate(chosen.id)
	theme = UiTheme.get_theme()
	_sky.apply_theme(chosen)
	_layout()
	# Dissolvenza breve: la tavola nuova emerge dal buio invece di scattare.
	_sky.modulate.a = 0.15
	create_tween().tween_property(_sky, "modulate:a", 1.0, 0.35)


func _layout() -> void:
	if _stage.size.x <= 0.0 or _stage.size.y <= 0.0:
		return
	_composition = HomeComposition.compute(_stage.size, UiSafeArea.safe_insets(_stage.size))
	var t: HubTheme = _current_theme()
	var u: float = _composition.unit
	var at: Vector2 = _composition.menu.position
	_sky.compose(_composition)
	_title.apply(t, u)
	_title.position = at
	_theme_pill.text = "TEMA: " + t.title.to_upper()
	# In verticale il menu è centrato: pulsanti tutti larghi uguale.
	var narrow: float = HomeComposition.MENU.x if _composition.portrait else 346.0
	for entry: Array in [[_play, 146, HomeComposition.MENU.x, 69], [_import, 232, narrow, 56], [_skin, 305, narrow, 56]]:
		var button: HubControls.Action = entry[0]
		button.apply(t, u)
		button.position = at + Vector2(0, entry[1]) * u
		button.size = Vector2(entry[2], entry[3]) * u
	for entry: Array in [[_library_label, 379], [_theme_pill, 433]]:
		var pill: HubControls.Pill = entry[0]
		pill.apply(t, u)
		pill.position = at + Vector2(0, entry[1]) * u
	_player_card.apply_theme(t, _composition.player_unit, _composition.stacked)
	_player_card.position = _composition.player.position
	_player_card.size = _composition.player.size
	_layout_corner()
	HubControls.style_drawer(_profile, t, _composition.player_unit, _stage.size.x)


## Accesso e impostazioni in alto a destra.
func _layout_corner() -> void:
	var t: HubTheme = _current_theme()
	var insets: Vector4 = UiSafeArea.safe_insets(_stage.size)
	var u: float = _composition.player_unit
	for button: Button in [_access, _settings]:
		for state in ["normal", "hover", "pressed", "hover_pressed", "focus"]:
			var box: StyleBoxFlat = HubControls.panel(t, state, 8.0, u)
			box.draw_center = state != "focus"
			box.content_margin_left = 14.0 * u
			box.content_margin_right = 14.0 * u
			button.add_theme_stylebox_override(state, box)
		button.add_theme_font_size_override("font_size", roundi(19.0 * u))
		button.add_theme_color_override("font_color", t.ink)
	_access.add_theme_constant_override("h_separation", roundi(12.0 * u))
	_access.add_theme_constant_override("icon_max_width", roundi(34.0 * u))
	var tall: float = 48.0 * u
	var right: float = _stage.size.x - insets.z - (16.0 if _composition.portrait else 34.0) * u
	var top: float = insets.y + (16.0 if _composition.portrait else 27.0) * u
	_settings.size = Vector2(tall, tall)
	_settings.position = Vector2(right - tall, top)
	var wide: float = (282.0 if Game.guest.active else 142.0) * u
	_access.size = Vector2(wide, tall)
	_access.position = Vector2(_settings.position.x - 13.0 * u - wide, top)
	_settings.queue_redraw()


func _draw_gear() -> void:
	var ink: Color = _current_theme().ink_soft
	var u: float = _settings.size.y / 48.0
	var c: Vector2 = _settings.size * 0.5
	_settings.draw_arc(c, 7.0 * u, 0, TAU, 40, ink, 5.0 * u, true)
	for i in 8:
		var v := Vector2.RIGHT.rotated(i * TAU / 8)
		_settings.draw_line(c + v * 8.0 * u, c + v * 13.0 * u, ink, 5.0 * u, true)


func _on_play() -> void:
	Router.goto(Router.SONG_SELECT)


func _open_settings(tab: int) -> void:
	SettingsScreen.initial_tab = tab
	Router.goto(Router.SETTINGS)


func _on_scan_progress(done: int, total: int) -> void:
	if not Imports.busy:
		_set_library_text("Scansione della libreria: %d/%d…" % [done, total])


func _update_library_label() -> void:
	if Imports.busy:
		_set_library_text("Importa · " + Imports.summary)
	elif Library.is_scanning():
		_set_library_text("Scansione della libreria…")
	else:
		var n: int = Library.get_all().size()
		_set_library_text("LIBRERIA: %d %s" % [n, "MAPPA" if n == 1 else "MAPPE"])


func _set_library_text(caption: String) -> void:
	_library_label.text = caption
	_library_label.fit()


## Al cambio della libreria si aggiorna solo la musica (MusicService ricostruisce la cronologia).
func _on_library_changed() -> void:
	_update_library_label()
	if not Library.is_scanning():
		MusicService.enter_hub()


## Tap sulla card: Song Select su quella mappa (la musica prosegue senza ripartire).
func _on_player_open(osu_path: String) -> void:
	if osu_path != "":
		Game.library_request = osu_path
	Router.goto(Router.SONG_SELECT)

## Nell'hub Indietro non ha dove tornare: la seconda pressione entro 2 s chiude il gioco.
func handle_back() -> bool:
	if _profile.is_open:
		_profile.close_drawer()
		return true
	var now: int = Time.get_ticks_msec()
	if now < _quit_armed_until:
		get_tree().quit()
	else:
		_quit_armed_until = now + 2000
		UiToast.show_on(self, "Premi di nuovo Indietro per uscire", Palette.MUTED)
	return true


func _build_profile() -> void:
	_profile = UiDrawer.new("Accesso · Guest locale", 480)
	add_child(_profile)
	var box := _profile.content
	_avatar.custom_minimum_size.y = 90
	_avatar.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_avatar.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	box.add_child(_avatar)
	# Senza immagine scelta il riquadro resterebbe un vuoto di 90 px in cima al pannello.
	_avatar.visible = _avatar.texture != null
	var picker := FileDialog.new()
	picker.access = FileDialog.ACCESS_FILESYSTEM
	picker.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	picker.filters = PackedStringArray(["*.png,*.jpg,*.jpeg,*.webp ; Immagini"])
	picker.file_selected.connect(_load_photo)
	add_child(picker)
	box.add_child(Ui.button("Scegli immagine locale", func() -> void: picker.popup_centered_ratio(0.85)))
	_nickname.placeholder_text = "Nickname (1–24 caratteri)"
	box.add_child(_nickname)
	_manual.text = "Usa data e ora manuali"
	box.add_child(_manual)
	_manual.toggled.connect(func(on: bool) -> void: _date.editable = on)
	box.add_child(Ui.label("AAAA-MM-GG HH:MM:SS · disattiva per ora automatica", "SmallLabel"))
	box.add_child(_date)
	_message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_message)
	box.add_child(Ui.button("Entra o aggiorna Guest", _save_profile.bind(true), "AccentButton"))
	_logout = Ui.button("Esci da Guest", _save_profile.bind(false))
	box.add_child(_logout)
	if FileAccess.file_exists(AVATAR):
		var image := Image.load_from_file(AVATAR)
		if image != null and not image.is_empty():
			_avatar.texture = ImageTexture.create_from_image(image)
			_avatar.visible = true
	_refresh_access()


func _refresh_access() -> void:
	_access.text = "Accesso: " + Game.guest.nickname if Game.guest.active else "Accesso"
	_access.icon = _avatar.texture if Game.guest.active else null
	if _composition.player.has_area():
		_layout_corner()


func _open_profile() -> void:
	_nickname.text = Game.guest.nickname
	_manual.button_pressed = Game.guest.manual
	_date.editable = Game.guest.manual
	_date.text = Game.guest.display(int(Time.get_unix_time_from_system()))
	_date.set_meta("original", _date.text)
	_logout.visible = Game.guest.active
	_message.text = "Senza accesso i risultati restano anonimi."
	_profile.open()


func _load_photo(path: String) -> void:
	if _photo_job != null:
		return
	_photo_job = CoverJob.new(path)
	var job := _photo_job
	_photo_job.start()
	while not _photo_job.is_done():
		await get_tree().process_frame
		if _photo_job != job:
			return
	_photo_job.collect()
	var image := _photo_job.image
	_photo_job = null
	if image == null or image.is_empty() or image.save_png(AVATAR) != OK:
		_message.text = "Immagine illeggibile o troppo grande."
		return
	_avatar.texture = ImageTexture.create_from_image(image)
	_avatar.visible = true
	_refresh_access()
	_message.text = "Immagine salvata sul dispositivo."


func _exit_tree() -> void:
	if _photo_job != null:
		_photo_job.collect()
		_photo_job = null


func _save_profile(active: bool) -> void:
	var profile := Game.guest
	if active:
		if not GuestProfile.valid_name(_nickname.text):
			_message.text = "Inserisci un nickname da 1 a 24 caratteri."
			return
		if not _manual.button_pressed:
			profile.manual = false
		elif not profile.manual or _date.text != _date.get_meta("original"):
			if not profile.set_manual(_date.text.strip_edges(), int(Time.get_unix_time_from_system())):
				_message.text = "Data o ora non valida."
				return
		profile.nickname = _nickname.text.strip_edges()
	profile.active = active
	_refresh_access()
	if Game.save_guest() != OK:
		_message.text = "Profilo attivo solo per questa sessione."
		return
	_profile.close_drawer()


## Modalità foto: --azione=accesso apre il profilo ospite, =temi il menu dei temi, =ospite mostra
## la home con un nome (solo in memoria).
func _on_before_photo() -> void:
	match str(user_args().get("azione", "")):
		"accesso":
			_open_profile()
		"temi":
			_theme_pill.show_popup()
		"coda":
			_player_card._mode.show_popup()
		"ospite":
			Game.guest.nickname = "Fungiod_Lama"
			Game.guest.active = true
			_refresh_access()
