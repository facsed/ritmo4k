## Home Resonance. Il trasporto resta di proprietà di MusicService.
class_name MainHub
extends UiScreen

var _library_label: Label
var _continue_slot: VBoxContainer
var _player_card: MusicPlayerCard
var _quit_armed_until: int = 0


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
	add_child(HubBackdrop.new())


func _build() -> void:
	Game.library_request = ""
	if Game.skin == null:
		Game.skin = SkinLoader.load_by_name(Settings.skin_name)
	var inset := MarginContainer.new()
	Ui.expand(inset, true, true)
	for edge in ["left", "right", "top", "bottom"]:
		inset.add_theme_constant_override("margin_" + edge, 12)
	body.add_child(inset)
	var column := Ui.vbox()
	inset.add_child(column)
	var content := Ui.hbox(0)
	Ui.expand(content, true, true)
	column.add_child(content)
	var menu := Ui.vbox(6)
	menu.custom_minimum_size.x = 440
	menu.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	content.add_child(menu)
	var title := Ui.label("Ritmo4K", "MoonTitle")
	menu.add_child(title)
	var play := _action("Gioca", "play", _on_play)
	menu.add_child(play)
	menu.add_child(_action("Importa", "import", func() -> void: Router.goto(Router.IMPORT)))
	menu.add_child(_action("Skin e layout", "layers", func() -> void: _open_settings(SettingsScreen.TAB_TOUCH)))
	_library_label = Ui.label("", "SmallLabel")
	_library_label.add_theme_color_override("font_color", Palette.MIST)
	_library_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	menu.add_child(_library_label)
	var space := Control.new()
	space.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.add_child(space)
	var settings := _action("", "gear", func() -> void: _open_settings(SettingsScreen.TAB_OFFSET))
	settings.tooltip_text = "Calibrazione e impostazioni"
	settings.accessibility_name = settings.tooltip_text
	settings.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_access = Ui.button("Accesso", _open_profile, "GhostButton")
	_access.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	content.add_child(_access)
	content.add_child(settings)
	_build_profile()
	_continue_slot = Ui.vbox(0)
	column.add_child(_continue_slot)

	Imports.changed.connect(_update_library_label)
	Library.scan_started.connect(_update_library_label)
	Library.scan_progress.connect(_on_scan_progress)
	Library.library_changed.connect(_on_library_changed)
	# Cache verificata una volta per sessione (anche quando la lista dalla cache non è vuota).
	Library.verify_once()
	_on_library_changed()


func _action(caption: String, kind: String, callback: Callable) -> Button:
	var b := MenuButtonArt.new()
	b.kind = kind
	b.theme_type_variation = "MoonPlay" if kind == "play" else "MoonAction"
	b.custom_minimum_size = Vector2(56, 56) if kind == "gear" else Vector2(360, 68 if kind == "play" else 60)
	b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	b.accessibility_name = caption
	b.focus_mode = Control.FOCUS_ALL
	b.pressed.connect(callback)
	b.caption = caption
	return b


class MenuButtonArt extends Button:
	var kind: String
	var caption: String

	func _draw() -> void:
		var color := Palette.MOONLIGHT
		var c := Vector2(28, size.y * 0.5)
		var w := size.x
		var h := size.y
		if kind == "play":
			var fill := Palette.IVORY
			if is_pressed():
				fill = Palette.LAVENDER
			elif is_hovered():
				fill = Color.WHITE
			draw_colored_polygon(PackedVector2Array([Vector2(3,3), Vector2(w-30,3),
				Vector2(w-3,30), Vector2(w-3,h-3), Vector2(3,h-3)]), fill)
			color = Palette.OCEAN
			draw_colored_polygon(PackedVector2Array([c+Vector2(-7,-13), c+Vector2(14,0), c+Vector2(-7,13)]), color)
		elif kind == "gear":
			draw_circle(c, 22, Color(Palette.NIGHT, 0.65), true, -1, true)
			draw_arc(c, 11, 0, TAU, 40, color, 2, true)
			draw_arc(c, 4, 0, TAU, 24, color, 2, true)
			for i in 8:
				var v := Vector2.RIGHT.rotated(i * TAU / 8)
				draw_line(c + v * 11, c + v * 16, color, 4, true)
			return
		elif kind == "import":
			draw_line(c + Vector2(0,6), c + Vector2(0,-14), color, 2, true)
			draw_polyline(PackedVector2Array([c+Vector2(-8,-6), c+Vector2(0,-14), c+Vector2(8,-6)]), color, 2, true)
			draw_polyline(PackedVector2Array([c+Vector2(-13,2), c+Vector2(-13,12), c+Vector2(13,12), c+Vector2(13,2)]), color, 2, true)
		else:
			for i in 3:
				var p := c + Vector2(0, i * 6 - 6)
				draw_polyline(PackedVector2Array([p+Vector2(-15,0), p+Vector2(0,8), p+Vector2(15,0)]), color, 2, true)
			draw_polyline(PackedVector2Array([c+Vector2(-15,-6), c+Vector2(0,-14), c+Vector2(15,-6)]), color, 2, true)
		var font := get_theme_font("font")
		var fs := get_theme_font_size("font_size")
		var baseline := c.y + (font.get_ascent(fs) - font.get_descent(fs)) * 0.5
		draw_string(font, Vector2(62, baseline), caption, HORIZONTAL_ALIGNMENT_LEFT, w-70, fs, color)
		if kind != "play":
			draw_line(Vector2(0,h-1), Vector2(w,h-1), Color(Palette.MIST,0.42), 1)


func _on_play() -> void:
	Router.goto(Router.SONG_SELECT)


func _open_settings(tab: int) -> void:
	SettingsScreen.initial_tab = tab
	Router.goto(Router.SETTINGS)


func _on_scan_progress(done: int, total: int) -> void:
	if Imports.busy:
		return
	_library_label.text = "Scansione della libreria: %d/%d…" % [done, total]


func _update_library_label() -> void:
	if Imports.busy:
		_library_label.text = "Importa · " + Imports.summary
		return
	if Library.is_scanning():
		_library_label.text = "Scansione della libreria…"
		return
	var n: int = Library.get_all().size()
	_library_label.text = "Libreria: %d mappe" % n if n > 0 else "Libreria vuota: importa un pacchetto .osz per iniziare."


func _on_library_changed() -> void:
	_update_library_label()
	_build_continue()


## Card "Continua" = player musicale (MusicPlayerCard): brano dell'ultima mappa giocata, con
## precedente/successiva dalla cronologia. Creata una volta; al cambio della libreria si
## aggiorna solo la musica (MusicService ricostruisce la cronologia).
func _build_continue() -> void:
	if _player_card == null:
		_player_card = MusicPlayerCard.new()
		_player_card.open_requested.connect(_on_player_open)
		_continue_slot.add_child(_player_card)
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
		UiToast.show_on(self, "Premi di nuovo Indietro per uscire", Palette.TEXT_MUTED)
	return true


func _build_profile() -> void:
	_profile = UiDrawer.new("Accesso · Guest locale", 480)
	add_child(_profile)
	var box := _profile.content
	_avatar.custom_minimum_size.y = 90
	_avatar.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_avatar.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	box.add_child(_avatar)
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
	_refresh_access()


func _refresh_access() -> void:
	_access.text = "Accesso · " + Game.guest.nickname.left(12) if Game.guest.active else "Accesso"
	_access.icon = _avatar.texture if Game.guest.active else null
	_access.add_theme_constant_override("icon_max_width", 36)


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
	_photo_job.start()
	while not _photo_job.is_done():
		await get_tree().process_frame
	_photo_job.collect()
	var image := _photo_job.image
	_photo_job = null
	if image == null or image.is_empty() or image.save_png(AVATAR) != OK:
		_message.text = "Immagine illeggibile o troppo grande."
		return
	_avatar.texture = ImageTexture.create_from_image(image)
	_refresh_access()
	_message.text = "Immagine salvata sul dispositivo."


func _exit_tree() -> void:
	if _photo_job != null:
		_photo_job.collect()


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
