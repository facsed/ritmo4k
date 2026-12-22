## Home Void Requiem. Il trasporto resta di proprietà di MusicService.
class_name MainHub
extends UiScreen

static var _menu_material: ShaderMaterial

var _sky: HubBackdrop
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
	_sky = HubBackdrop.new()
	add_child(_sky)


func _build() -> void:
	Game.library_request = ""
	if Game.skin == null:
		Game.skin = SkinLoader.load_by_name(Settings.skin_name)
	var inset := MarginContainer.new()
	Ui.expand(inset, true, true)
	inset.add_theme_constant_override("margin_left", 16)
	inset.add_theme_constant_override("margin_right", 20)
	body.add_child(inset)
	var column := Ui.vbox(0)
	inset.add_child(column)
	var content := Control.new()
	Ui.expand(content, true, true)
	column.add_child(content)

	var menu := Control.new()
	menu.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.add_child(menu)
	var title := _art(Rect2(0, 0, 460, 206))
	title.accessibility_name = "Ritmo4K"
	title.position = Vector2.ZERO
	menu.add_child(title)
	_action(menu, "Gioca", Rect2(21, 206, 428, 99), _on_play)
	_action(menu, "Importa", Rect2(26, 305, 391, 71), func() -> void: Router.goto(Router.IMPORT))
	_action(menu, "Skin e layout", Rect2(26, 376, 380, 76), func() -> void: _open_settings(SettingsScreen.TAB_TOUCH))

	_library_label = Ui.label("", "SmallLabel")
	_library_label.position = Vector2(40, 460)
	_library_label.custom_minimum_size = Vector2(226, 35)
	_library_label.add_theme_font_size_override("font_size", 16)
	_library_label.add_theme_color_override("font_color", Palette.MIST)
	_library_label.add_theme_stylebox_override("normal", _pill(false))
	_library_label.draw.connect(_draw_badge.bind(_library_label, false))
	menu.add_child(_library_label)
	var motion := MenuButton.new()
	motion.position = Vector2(40, 515)
	motion.custom_minimum_size = Vector2(328, 35)
	motion.flat = false
	motion.text = "TEMA: VOID REQUIEM (OSCURO)"
	motion.alignment = HORIZONTAL_ALIGNMENT_LEFT
	motion.add_theme_font_size_override("font_size", 16)
	motion.add_theme_color_override("font_color", Palette.MIST)
	for state in ["normal", "hover", "pressed", "hover_pressed", "focus"]:
		motion.add_theme_stylebox_override(state, _pill(state != "normal"))
	motion.draw.connect(_draw_badge.bind(motion, true))
	var options := motion.get_popup()
	options.add_check_item("Animazioni", 0)
	options.set_item_checked(0, HubBackdrop.motion)
	options.id_pressed.connect(func(_id: int) -> void:
		HubBackdrop.motion = not HubBackdrop.motion
		_sky.stars.set_process(HubBackdrop.motion)
		options.set_item_checked(0, HubBackdrop.motion)
	)
	menu.add_child(motion)

	var actions := Ui.hbox(12)
	content.add_child(actions)
	_access = Ui.button("Accesso", _open_profile, "MoonPlayer", 46)
	_access.icon_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_access.add_theme_constant_override("h_separation", 12)
	_access.add_theme_font_size_override("font_size", 18)
	actions.add_child(_access)
	var settings := Ui.button("", func() -> void: _open_settings(SettingsScreen.TAB_OFFSET), "MoonPlayer", 46)
	settings.custom_minimum_size = Vector2(48, 46)
	settings.tooltip_text = "Calibrazione e impostazioni"
	settings.accessibility_name = settings.tooltip_text
	settings.draw.connect(_gear.bind(settings))
	actions.add_child(settings)
	actions.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE)
	actions.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	actions.position.y = 14
	_build_profile()
	_continue_slot = Ui.vbox(0)
	column.add_child(_continue_slot)
	content.resized.connect(_fit_menu.bind(menu, content))
	_fit_menu(menu, content)

	Imports.changed.connect(_update_library_label)
	Library.scan_started.connect(_update_library_label)
	Library.scan_progress.connect(_on_scan_progress)
	Library.library_changed.connect(_on_library_changed)
	# Cache verificata una volta per sessione (anche quando la lista dalla cache non è vuota).
	Library.verify_once()
	_on_library_changed()


## Le coordinate dell'atlante coincidono con quelle del disegno a 1349 × 698.
## I nodi sono pulsanti reali, separati dallo sfondo per focus, pressione e animazioni.
const MENU_ART := preload("res://assets/resonance/reference_home.png")


func _fit_menu(menu: Control, content: Control) -> void:
	if content.size.y <= 0.0 or content.size.x <= 0.0:
		return
	if size.y > size.x:
		# In verticale l'illustrazione occupa la metà alta: menu grande e centrato sotto la figura.
		menu.scale = Vector2.ONE * minf(content.size.x * 0.68 / 460.0, content.size.y * 0.44 / 560.0)
		menu.position = Vector2((content.size.x - 460.0 * menu.scale.x) * 0.5, content.size.y - 575.0 * menu.scale.y)
		return
	var scale_x := clampf((content.size.x + 68.0) / 1349.0, 0.8, 1.2)
	var scale_y := (content.size.y + MusicPlayerCard.HEIGHT + 32.0) / 698.0
	menu.scale = Vector2.ONE * minf(scale_x, minf(scale_y, content.size.y / 540.0))
	menu.position = Vector2(-32, -16 + maxf(0, (content.size.y - 582 * menu.scale.y) * 0.5))


## Le coordinate logiche del ritaglio restano 460 × 452 anche per atlanti più grandi.
func _art(rect: Rect2) -> TextureRect:
	var texture := AtlasTexture.new()
	texture.atlas = MENU_ART
	var atlas_scale := Vector2(MENU_ART.get_size()) / Vector2(460, 452)
	texture.region = Rect2(rect.position * atlas_scale, rect.size * atlas_scale)
	texture.filter_clip = true
	var artwork := TextureRect.new()
	artwork.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	artwork.size = rect.size
	artwork.texture = texture
	artwork.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if _menu_material == null:
		_menu_material = _make_menu_material()
	artwork.material = _menu_material
	return artwork


static func _make_menu_material() -> ShaderMaterial:
	var fade := ShaderMaterial.new()
	fade.shader = preload("res://src/ui/widgets/void_menu.gdshader")

	return fade


func _action(menu: Control, caption: String, region: Rect2, callback: Callable) -> void:
	var button := Button.new()
	# Il bagliore esterno non è interattivo. Evita sovrapposizioni di un pixel
	# quando il viewport arrotonda le coordinate scalate del menu.
	var hit := region.grow_individual(0, -3, 0, -3)
	button.position = hit.position
	button.custom_minimum_size = hit.size
	button.accessibility_name = caption
	button.focus_mode = Control.FOCUS_ALL
	button.pressed.connect(callback)
	var artwork := _art(Rect2(0, region.position.y, 460, region.size.y))
	artwork.position = Vector2(-hit.position.x, region.position.y - hit.position.y)
	button.add_child(artwork)
	for state in ["normal", "hover", "pressed", "hover_pressed", "focus"]:
		button.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	button.draw.connect(_highlight.bind(button, artwork))
	menu.add_child(button)


func _highlight(button: Button, artwork: TextureRect) -> void:
	var glow := 1.0
	if button.is_pressed():
		glow = 0.8
	elif button.is_hovered() or button.has_focus():
		glow = 1.24
	artwork.self_modulate = Color(glow, glow, glow)


func _pill(active: bool) -> StyleBoxFlat:
	var box := UiTheme.box(Color("383751ed") if active else Color("252537e6"),
			Palette.LAVENDER if active else Color("646379"), 1, 16, 0, 4)
	box.content_margin_left = 47
	box.content_margin_right = 14
	box.shadow_color = Color("080712ac")
	box.shadow_size = 6
	return box


func _draw_badge(node: Control, palette: bool) -> void:
	var c := Vector2(27, node.size.y * 0.5)
	var ink := Color("aaa5cb")
	if palette:
		node.draw_circle(c, 9.0, ink, true, -1, true)
		for p in [Vector2(-4, 0), Vector2(-2, -4), Vector2(3, -4), Vector2(5, 5)]:
			node.draw_circle(c + p, 4.0 if p.y > 0 else 1.3, Palette.OCEAN, true, -1, true)
		var d := Vector2(node.size.x - 20, c.y)
		node.draw_colored_polygon(PackedVector2Array([d + Vector2(-6,-4), d + Vector2(6,-4), d + Vector2(0,5)]), Palette.MIST)
	else:
		node.draw_rect(Rect2(c + Vector2(-10,-5), Vector2(20,12)), ink)
		node.draw_rect(Rect2(c + Vector2(-10,-8), Vector2(9,4)), ink)
		node.draw_line(c + Vector2(-10,-4), c + Vector2(10,-4), Palette.OCEAN, 1)


func _gear(button: Button) -> void:
	var c := button.size * 0.5
	var ink := Color("c2b9e3")
	button.draw_arc(c, 7, 0, TAU, 40, ink, 5, true)
	for i in 8:
		var v := Vector2.RIGHT.rotated(i * TAU / 8)
		button.draw_line(c + v * 8, c + v * 12, ink, 5, true)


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
	_library_label.text = "LIBRERIA: %d MAPPE" % n
	_library_label.reset_size()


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
	_access.custom_minimum_size.x = 274 if Game.guest.active else 142
	_access.text = "Accesso: " + Game.guest.nickname.left(12) if Game.guest.active else "Accesso"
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


## Modalità foto: --azione=accesso apre il pannello del profilo ospite.
func _on_before_photo() -> void:
	if str(user_args().get("azione", "")) == "accesso":
		_open_profile()
