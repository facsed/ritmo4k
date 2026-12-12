## Card "Continua" dell'hub trasformata in player musicale: copertina (sfondo della mappa),
## titolo, artista, precedente / play-pausa / successiva e barra di avanzamento.
## Toccare la card apre il Song Select su quella mappa (open_requested); i pulsanti agiscono
## solo sull'audio (hanno MOUSE_FILTER_STOP: il tocco non arriva alla card).
## Senza cronologia mostra un invito a scegliere un brano.
class_name MusicPlayerCard
extends Button

signal open_requested(osu_path: String)

const HEIGHT := 112.0
const COVER := 88.0
const CONTROL_SIZE := 56.0
const PROGRESS_HZ := 15.0

var _cover: TextureRect
var _kicker: Label
var _title: Label
var _artist: Label
var _play: Button
var _prev: Button
var _next: Button
var _progress: ProgressBar
var _info: BeatmapInfo = null
var _tick: float = 0.0
## Copertine già caricate (al massimo 5: sono immagini ridotte a 256 px).
var _covers := LruCache.new(5)


func _ready() -> void:
	custom_minimum_size = Vector2(0, HEIGHT)
	focus_mode = Control.FOCUS_ALL
	clip_contents = true
	add_theme_stylebox_override("normal", UiTheme.box(Palette.SURFACE_CARD, Palette.BORDER, 1, 14))
	add_theme_stylebox_override("hover", UiTheme.box(UiTheme.shade(Palette.SURFACE_CARD, 0.06), Palette.ACCENT_MANIA, 1, 14))
	add_theme_stylebox_override("pressed", UiTheme.box(Palette.SURFACE_ELEVATED, Palette.ACCENT_MANIA, 1, 14))
	add_theme_stylebox_override("focus", UiTheme.box(Color(0, 0, 0, 0), UiTheme.FOCUS, 2, 14))
	pressed.connect(func() -> void:
		if _info != null:
			open_requested.emit(_info.osu_path)
		else:
			open_requested.emit(""))

	var row := HBoxContainer.new()
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	row.offset_left = 12
	row.offset_right = -12
	row.offset_top = 10
	row.offset_bottom = -14
	row.add_theme_constant_override("separation", 14)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(row)
	_cover = TextureRect.new()
	_cover.custom_minimum_size = Vector2(COVER, COVER)
	_cover.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_cover.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_cover.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_cover.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cover.clip_contents = true
	row.add_child(_cover)

	var text := VBoxContainer.new()
	text.add_theme_constant_override("separation", 0)
	text.alignment = BoxContainer.ALIGNMENT_CENTER
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(text)
	_kicker = _label(text, "SmallLabel")
	_kicker.add_theme_color_override("font_color", Palette.ACCENT_MANIA)
	_title = _label(text, "")
	_title.add_theme_font_size_override("font_size", 20)
	_artist = _label(text, "MutedLabel")

	_prev = _control(TransportButton.Icon.PREV, "Brano precedente", func() -> void: MusicService.prev_history())
	_play = _control(TransportButton.Icon.PLAY, "Riproduci / pausa", func() -> void: MusicService.toggle_pause())
	_next = _control(TransportButton.Icon.NEXT, "Brano successivo", func() -> void: MusicService.next_history())
	for b in [_prev, _play, _next]:
		row.add_child(b)

	_progress = ProgressBar.new()
	_progress.show_percentage = false
	_progress.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_progress.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_progress.offset_left = 14
	_progress.offset_right = -14
	_progress.offset_top = -7
	_progress.offset_bottom = -3
	_progress.add_theme_stylebox_override("background", UiTheme.box(Palette.BORDER, Palette.BORDER, 0, 2, 0, 0))
	_progress.add_theme_stylebox_override("fill", UiTheme.box(Palette.ACCENT_MANIA, Palette.ACCENT_MANIA, 0, 2, 0, 0))
	add_child(_progress)

	MusicService.metadata_changed.connect(_on_metadata)
	MusicService.playback_state_changed.connect(_on_state)
	_on_metadata(MusicService.current)
	_on_state(MusicService.is_playing())


func _label(parent: Control, variation: String) -> Label:
	var l := Ui.label("", variation)
	l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	l.clip_text = true
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	return l


func _control(icon: int, tip: String, on_press: Callable) -> Button:
	var b := TransportButton.new()
	b.icon_kind = icon
	b.tooltip_text = tip
	b.custom_minimum_size = Vector2(CONTROL_SIZE, CONTROL_SIZE)
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b.focus_mode = Control.FOCUS_ALL
	b.mouse_filter = Control.MOUSE_FILTER_STOP  # il tocco resta al pulsante, non apre il Song Select
	b.theme_type_variation = "GhostButton"
	b.pressed.connect(on_press)
	return b


func _on_metadata(info: BeatmapInfo) -> void:
	_info = info
	var has: bool = info != null
	_kicker.text = "CONTINUA  ›" if has else "INIZIA"
	_title.text = info.display_title() if has else "Scegli un brano da suonare"
	_artist.text = ("%s  ·  %s" % [info.artist, info.version]) if has else "Le mappe giocate compaiono qui con la loro musica"
	for b in [_prev, _play, _next]:
		b.visible = has
	_progress.visible = has
	_cover.texture = _load_cover(info) if has else null
	_cover.visible = _cover.texture != null
	_progress.value = 0.0


func _on_state(playing: bool) -> void:
	(_play as TransportButton).icon_kind = TransportButton.Icon.PAUSE if playing else TransportButton.Icon.PLAY
	_play.queue_redraw()
	_play.tooltip_text = "Pausa" if playing else "Riproduci"


## Avanzamento a 15 Hz (più spesso non si vede, e risparmia batteria).
func _process(delta: float) -> void:
	if _info == null:
		return
	_tick += delta
	if _tick < 1.0 / PROGRESS_HZ:
		return
	_tick = 0.0
	var length: float = MusicService.get_length_ms()
	_progress.value = clampf(MusicService.get_playback_time_ms() / length, 0.0, 1.0) * 100.0 if length > 0.0 else 0.0


## Sfondo della mappa ridotto a 256 px (poca memoria anche con 5 copertine in cache).
func _load_cover(info: BeatmapInfo) -> Texture2D:
	if info.background_path == "":
		return null
	if _covers.has(info.background_path):
		return _covers.get_value(info.background_path) as Texture2D
	var real: String = AudioLoader._find_case_insensitive(info.background_path)
	var tex: Texture2D = null
	if real != "":
		var img := Image.load_from_file(real)
		if img != null and not img.is_empty():
			var k: float = 256.0 / maxf(img.get_width(), img.get_height())
			if k < 1.0:
				img.resize(maxi(1, int(img.get_width() * k)), maxi(1, int(img.get_height() * k)), Image.INTERPOLATE_BILINEAR)
			tex = ImageTexture.create_from_image(img)
	_covers.put(info.background_path, tex)
	return tex


## Pulsante di trasporto con l'icona disegnata (niente glifi: non tutti i font li hanno).
class TransportButton extends Button:
	enum Icon { PREV, PLAY, PAUSE, NEXT }
	var icon_kind: int = Icon.PLAY

	func _draw() -> void:
		var c: Vector2 = size * 0.5
		var s: float = 9.0
		var col: Color = Palette.TEXT_PRIMARY if not disabled else Palette.TEXT_MUTED
		match icon_kind:
			Icon.PLAY:
				draw_colored_polygon(PackedVector2Array([c + Vector2(-s * 0.7, -s), c + Vector2(s, 0), c + Vector2(-s * 0.7, s)]), col)
			Icon.PAUSE:
				draw_rect(Rect2(c + Vector2(-s * 0.8, -s), Vector2(s * 0.6, s * 2.0)), col)
				draw_rect(Rect2(c + Vector2(s * 0.2, -s), Vector2(s * 0.6, s * 2.0)), col)
			Icon.PREV, Icon.NEXT:
				var d: float = -1.0 if icon_kind == Icon.PREV else 1.0
				for k in 2:
					var x0: float = (k - 1.0) * s * d * 0.9
					draw_colored_polygon(PackedVector2Array([c + Vector2(x0 - s * 0.45 * d, -s * 0.8),
							c + Vector2(x0 + s * 0.55 * d, 0), c + Vector2(x0 - s * 0.45 * d, s * 0.8)]), col)
				draw_rect(Rect2(c + Vector2(s * 1.05 * d - (2.0 if d > 0 else 0.0), -s * 0.8), Vector2(2.5, s * 1.6)), col)