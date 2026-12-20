## Card "Continua" dell'hub trasformata in player musicale: copertina (sfondo della mappa),
## titolo, artista, precedente / play-pausa / successiva e barra di avanzamento.
## Toccare la card apre il Song Select su quella mappa (open_requested); i pulsanti agiscono
## solo sull'audio (hanno MOUSE_FILTER_STOP: il tocco non arriva alla card).
## Senza cronologia mostra un invito a scegliere un brano.
class_name MusicPlayerCard
extends Button

signal open_requested(osu_path: String)

const HEIGHT := 88.0
const COVER := 60.0
const CONTROL_SIZE := 56.0
const PROGRESS_HZ := 15.0

var _cover: TextureRect
var _time: Label
var _elapsed_sec := -1
var _length_sec := -1
var _title: Label
var _artist: Label
var _play: Button
var _prev: Button
var _next: Button
var _track := Control.new()
var _pointer := -2
var _progress: ProgressBar
var _info: BeatmapInfo = null
var _tick: float = 0.0
## Copertine già caricate (al massimo 5: sono immagini ridotte a 256 px).
const CoverJob := preload("res://src/ui/logic/cover_job.gd")
const Latest := preload("res://src/ui/logic/latest_job.gd")
var _covers := LruCache.new(5, 2 * 1024 * 1024)
var _requests := Latest.new()


func _ready() -> void:
	custom_minimum_size = Vector2(0, HEIGHT)
	focus_mode = Control.FOCUS_ALL
	clip_contents = true
	theme_type_variation = "MoonPlayer"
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
	_title = _label(text, "")
	_title.add_theme_font_size_override("font_size", 20)
	_artist = _label(text, "MutedLabel")

	_progress = ProgressBar.new()
	_progress.show_percentage = false
	_progress.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_progress.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_progress.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_progress.custom_minimum_size = Vector2(48, 4)
	_progress.add_theme_stylebox_override("background", UiTheme.box(Color(Palette.MIST, 0.4), Palette.MIST, 0, 2, 0, 0))
	_progress.add_theme_stylebox_override("fill", UiTheme.box(Palette.IVORY, Palette.IVORY, 0, 2, 0, 0))
	_track.custom_minimum_size = Vector2(48, 48)
	_track.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(_track)
	_track.add_child(_progress)
	_progress.anchor_right = 1
	_progress.anchor_top = 0.5
	_progress.anchor_bottom = 0.5
	_progress.offset_top = -2
	_progress.offset_bottom = 2
	_track.gui_input.connect(_scrub)
	_time = Ui.label("")
	_time.add_theme_font_override("font", UiTheme.mono_font())
	_time.add_theme_font_size_override("font_size", 16)
	_time.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(_time)

	var mode := OptionButton.new()
	for caption in ["Mix", "Recenti", "Libreria", "Ripeti 1"]:
		mode.add_item(caption)
	mode.select(MusicService.queue_mode)
	mode.tooltip_text = "Coda musicale · Mix dà priorità ai brani recenti"
	mode.custom_minimum_size.y = CONTROL_SIZE
	mode.item_selected.connect(MusicService.set_queue_mode)
	row.add_child(mode)
	_prev = _control(TransportButton.Icon.PREV, "Brano precedente", func() -> void: MusicService.prev_history())
	_play = _control(TransportButton.Icon.PLAY, "Riproduci / pausa", func() -> void: MusicService.toggle_pause())
	_next = _control(TransportButton.Icon.NEXT, "Brano successivo", func() -> void: MusicService.next_history())
	for b in [_prev, _play, _next]:
		row.add_child(b)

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
	_time.visible = has
	_elapsed_sec = -1
	_time.text = ""
	set_process(has or _requests.active != null)
	_title.text = info.display_title() if has else "Scegli un brano da suonare"
	var origin := "Etterna" if has and info.osu_path.get_slice("#", 0).get_extension().to_lower() in ["sm", "ssc"] else "osu!"
	_artist.text = ("%s  ·  %s  ·  %s" % [info.artist, info.version, origin]) if has else "Nessun audio disponibile nella coda"
	for b in [_prev, _play, _next]:
		b.visible = has
	_pointer = -2
	_track.visible = has
	_requests.invalidate()
	_cover.texture = _request_cover(info.background_path) if has else null
	_cover.visible = _cover.texture != null
	_progress.value = 0.0


func _on_state(playing: bool) -> void:
	(_play as TransportButton).icon_kind = TransportButton.Icon.PAUSE if playing else TransportButton.Icon.PLAY
	_play.queue_redraw()
	_play.tooltip_text = "Pausa" if playing else "Riproduci"


## Avanzamento a 15 Hz (più spesso non si vede, e risparmia batteria).
func _process(delta: float) -> void:
	if _requests.active != null:
		var job: CoverJob = _requests.poll()
		if job != null and job.image != null and _info != null and _info.background_path == job.path:
			_cover.texture = ImageTexture.create_from_image(job.image)
			_covers.put(job.path, _cover.texture, job.image.get_data_size())
			_cover.visible = true
	if _info == null:
		set_process(_requests.active != null)
		return
	_tick += delta
	if _tick < 1.0 / PROGRESS_HZ:
		return
	_tick = 0.0
	if _pointer != -2:
		return
	var length: float = MusicService.get_length_ms()
	var position_ms := MusicService.get_playback_time_ms()
	var elapsed := floori(position_ms / 1000.0)
	var total := floori(length / 1000.0)
	if elapsed != _elapsed_sec or total != _length_sec:
		_elapsed_sec = elapsed
		_length_sec = total
		_time.text = UiFormat.mm_ss(position_ms) + " / " + UiFormat.mm_ss(length)
	_progress.value = clampf(position_ms / length, 0.0, 1.0) * 100.0 if length > 0.0 else 0.0


func _request_cover(path: String) -> Texture2D:
	if path.is_empty():
		return null
	if _covers.has(path):
		return _covers.get_value(path) as Texture2D
	_requests.submit(CoverJob.new(path))
	return null


func _exit_tree() -> void:
	var job := _requests.detach()
	if job != null:
		Library.retire_job(job)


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


func _scrub(event: InputEvent) -> void:
	var touch := event is InputEventScreenTouch or event is InputEventScreenDrag
	if not touch and not (event is InputEventMouseMotion or (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT)):
		return
	var id: int = event.index if touch else -1
	var button := event is InputEventScreenTouch or event is InputEventMouseButton
	var duration := MusicService.get_length_ms()
	if duration <= 0 or MusicService.current != _info or (button and event.canceled):
		_pointer = -2
		return
	if button and event.pressed and _pointer == -2:
		_pointer = id
	if id != _pointer:
		return
	var ratio := clampf(event.position.x / maxf(1, _track.size.x), 0, 1)
	_progress.value = ratio * 100
	_time.text = UiFormat.mm_ss(duration * ratio) + " / " + UiFormat.mm_ss(duration)
	_track.accept_event()
	if button and not event.pressed:
		_pointer = -2
		_elapsed_sec = -1
		MusicService.seek_current(_info, duration * ratio)
