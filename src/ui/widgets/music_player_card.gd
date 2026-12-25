## Card "Continua" dell'hub trasformata in player musicale: copertina (sfondo della mappa),
## titolo, artista, precedente / play-pausa / successiva e barra di avanzamento.
## Toccare la card apre il Song Select su quella mappa (open_requested); i pulsanti agiscono
## solo sull'audio (hanno MOUSE_FILTER_STOP: il tocco non arriva alla card).
## Senza cronologia mostra un invito a scegliere un brano.
class_name MusicPlayerCard
extends Button

signal open_requested(osu_path: String)

const HEIGHT := 84.0
const COVER := 60.0
const CONTROL_SIZE := 56.0
const PROGRESS_HZ := 15.0
const BANDS := 32
const SPECTRUM_HZ := 30.0
var _levels := PackedFloat32Array()
var _edges := PackedFloat32Array()
var _listening := false
var _spectrum_tick := 0.0

var _theme: HubTheme = HubTheme.current()
var _unit: float = 1.0
var _gaps: Array[Control] = []
var _mode := OptionButton.new()
var _row := HBoxContainer.new()
## Seconda riga (solo impilata): traccia e tempo a tutta larghezza.
var _low := HBoxContainer.new()
var _stacked: bool = false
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
## Barre dello spettro: un riquadro solo, i livelli arrivano allo shader senza ridisegnare.
var _bars := ColorRect.new()
var _bars_ink := ShaderMaterial.new()
var _disc: Texture2D = null
var _disc_unit: float = 0.0
var _pointer := -2
var _progress: ProgressBar
var _info: BeatmapInfo = null
var _tick: float = 0.0
## Copertine già caricate (al massimo 5: sono immagini ridotte a 256 px).
const CoverJob := preload("res://src/ui/logic/cover_job.gd")
const Latest := preload("res://src/ui/logic/latest_job.gd")
var _covers := LruCache.new(5, 6 * 1024 * 1024)
var _requests := Latest.new()


func _ready() -> void:
	_levels.resize(BANDS)
	_edges.resize(BANDS + 1)
	var upper := minf(16000.0, AudioServer.get_mix_rate() * 0.48)
	for i in BANDS + 1:
		# Bande più strette sui bassi senza ripetere la stessa cella FFT.
		_edges[i] = 32.0 + 300.0 * (pow(1.0 + (upper - 32.0) / 300.0, float(i) / BANDS) - 1.0)
	custom_minimum_size = Vector2(0, HEIGHT)
	focus_mode = Control.FOCUS_ALL
	# Niente clip_contents: taglierebbe l'ombra del pannello a un rettangolo con gli angoli vivi.
	pressed.connect(func() -> void:
		if _info != null:
			open_requested.emit(_info.osu_path)
		else:
			open_requested.emit(""))

	var row := _row
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(row)
	_low.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_low.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_low.visible = false
	add_child(_low)
	_cover = TextureRect.new()
	_cover.custom_minimum_size = Vector2(COVER, COVER)
	_cover.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_cover.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_cover.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_cover.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cover.clip_contents = true
	_cover.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	row.add_child(_cover)
	_cover.draw.connect(_draw_disc)

	var text := VBoxContainer.new()
	text.add_theme_constant_override("separation", 0)
	text.alignment = BoxContainer.ALIGNMENT_CENTER
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(text)
	_title = _label(text, "")
	_artist = _label(text, "MutedLabel")
	text.size_flags_stretch_ratio = 0.95
	row.add_child(_separator())

	_progress = ProgressBar.new()
	_progress.show_percentage = false
	_progress.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_progress.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_progress.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_progress.custom_minimum_size = Vector2(48, 4)
	_track.custom_minimum_size = Vector2(48, 48)
	_track.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(_track)
	_track.add_child(_progress)
	# La barra è figlia della traccia: senza questo coprirebbe il pallino disegnato dalla traccia.
	_progress.show_behind_parent = true
	_bars_ink.shader = preload("res://src/ui/widgets/spectrum_bars.gdshader")
	_bars.material = _bars_ink
	_bars.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bars.show_behind_parent = true
	_track.add_child(_bars)
	_track.draw.connect(_draw_spectrum)
	_progress.value_changed.connect(func(_value: float) -> void: _track.queue_redraw())
	_progress.anchor_right = 1
	_progress.anchor_top = 0.5
	_progress.anchor_bottom = 0.5
	_track.gui_input.connect(_scrub)
	_time = Ui.label("")
	_time.size_flags_vertical = Control.SIZE_SHRINK_END
	_time.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_time.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(_time)
	row.add_child(_separator())

	var mode := _mode
	for caption in ["Mix", "Recenti", "Libreria", "Ripeti 1"]:
		mode.add_item(caption)
	mode.select(MusicService.queue_mode)
	mode.tooltip_text = "Coda musicale · Mix dà priorità ai brani recenti"
	mode.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	mode.fit_to_longest_item = false
	mode.clip_text = true
	mode.item_selected.connect(MusicService.set_queue_mode)
	row.add_child(mode)
	_prev = _control(TransportButton.Icon.PREV, "Brano precedente", func() -> void: MusicService.prev_history())
	_play = _control(TransportButton.Icon.PLAY, "Riproduci / pausa", func() -> void: MusicService.toggle_pause())
	_next = _control(TransportButton.Icon.NEXT, "Brano successivo", func() -> void: MusicService.next_history())
	for b in [_prev, _play, _next]:
		row.add_child(b)

	resized.connect(_fit_row)
	apply_theme(_theme, _unit)
	MusicService.metadata_changed.connect(_on_metadata)
	MusicService.playback_state_changed.connect(_on_state)
	_on_metadata(MusicService.current)
	_on_state(MusicService.is_playing())


## Tinte del tema e grandezza (unit = 1 per una card alta HEIGHT). I caratteri cambiano corpo
## invece di essere scalati: restano nitidi.
func apply_theme(t: HubTheme, unit: float, stacked: bool = false) -> void:
	_theme = t
	_unit = unit
	_disc = null
	if _title == null:
		return
	if stacked != _stacked:
		_stack(stacked)
	for state in ["normal", "hover", "pressed", "hover_pressed", "focus"]:
		var box: StyleBoxFlat = HubControls.panel(t, state, 11.0, unit)
		box.draw_center = state != "focus"
		box.bg_color.a = 0.92
		add_theme_stylebox_override(state, box)
	custom_minimum_size.y = (HomeComposition.PLAYER_STACKED if stacked else HEIGHT) * unit
	_row.offset_left = 14 * unit
	_row.offset_right = -14 * unit
	_row.offset_top = 10 * unit
	_row.offset_bottom = (-58 if stacked else -10) * unit
	_low.offset_left = 18 * unit
	_low.offset_right = -18 * unit
	_low.offset_top = 76 * unit
	_low.offset_bottom = -8 * unit
	_low.add_theme_constant_override("separation", roundi(10 * unit))
	_cover.custom_minimum_size = Vector2(COVER, COVER) * unit
	_title.add_theme_font_size_override("font_size", roundi(22 * unit))
	_title.add_theme_color_override("font_color", t.ink)
	_artist.add_theme_font_size_override("font_size", roundi(18 * unit))
	_artist.add_theme_color_override("font_color", t.ink_soft)
	_track.custom_minimum_size = Vector2(48, 48) * unit
	_progress.offset_top = 20 * unit
	_progress.offset_bottom = 24 * unit
	_progress.custom_minimum_size = Vector2(48, 4) * unit
	var edge: int = roundi(2 * unit)
	_progress.add_theme_stylebox_override("background", UiTheme.box(Color(t.ink_soft, 0.35), t.ink_soft, 0, edge, 0, 0))
	_progress.add_theme_stylebox_override("fill", UiTheme.box(t.ink, t.ink, 0, edge, 0, 0))
	_time.add_theme_font_size_override("font_size", roundi(16 * unit))
	_time.add_theme_color_override("font_color", t.ink_soft)
	_time.custom_minimum_size.x = 100 * unit
	_mode.custom_minimum_size = Vector2(112, 40) * unit
	_mode.add_theme_icon_override("arrow", HubControls.arrow(t, unit))
	_mode.add_theme_constant_override("arrow_margin", roundi(9 * unit))
	_mode.add_theme_color_override("font_color", t.ink)
	_mode.add_theme_font_size_override("font_size", roundi(18 * unit))
	HubControls.style_popup(_mode.get_popup(), t, unit)
	for state in ["normal", "hover", "pressed", "hover_pressed", "focus"]:
		var chip: StyleBoxFlat = HubControls.panel(t, state, 6.0, unit)
		chip.bg_color = Color(t.primary, 0.55 if state == "normal" else 0.8)
		chip.draw_center = state != "focus"
		chip.shadow_size = 0
		chip.content_margin_left = 11 * unit
		chip.content_margin_right = 11 * unit
		_mode.add_theme_stylebox_override(state, chip)
	for b: TransportButton in [_prev, _play, _next]:
		b.custom_minimum_size = Vector2(CONTROL_SIZE, CONTROL_SIZE) * unit
		b.ink = t.ink
		b.unit = unit
		b.queue_redraw()
	for gap in _gaps:
		gap.custom_minimum_size.x = 12 * unit
		gap.queue_redraw()
	_cover.queue_redraw()
	_fit_row()


## Sposta traccia e tempo tra la riga unica e la seconda riga.
func _stack(on: bool) -> void:
	_stacked = on
	_low.visible = on
	_gaps[1].visible = not on
	var target: Container = _low if on else _row
	_track.reparent(target, false)
	_time.reparent(target, false)
	if not on:
		var at: int = _gaps[0].get_index() + 1
		_row.move_child(_track, at)
		_row.move_child(_time, at + 1)


## Larghezza in unità del disegno: decide che cosa ci sta.
func _span() -> float:
	return size.x / _unit


func _fit_row() -> void:
	_row.add_theme_constant_override("separation", roundi((14 if _span() >= 940 else 5) * _unit))
	# Nelle righe strette il titolo vale più della traccia.
	(_title.get_parent() as Control).size_flags_stretch_ratio = 0.95 if _stacked or _span() >= 940 else 1.6
	_time.visible = _info != null and (_stacked or _span() >= 720)
	_cover.visible = _info != null and _span() >= 660
	_track.queue_redraw()


func _separator() -> Control:
	var gap := Control.new()
	gap.custom_minimum_size.x = 12
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	gap.draw.connect(func() -> void:
		gap.draw_line(Vector2(6, 3) * _unit, Vector2(6 * _unit, gap.size.y - 3 * _unit), Color(_theme.ink_soft, 0.4), 1.3 * _unit, true))
	_gaps.append(gap)
	return gap


## Disco di riserva durante il caricamento o per brani privi di copertina.
func _draw_disc() -> void:
	if _cover.texture != null:
		return
	var c := _cover.size * 0.5
	_cover.draw_style_box(UiTheme.box(_theme.title_bottom, _theme.title_top, 1, roundi(6 * _unit)), Rect2(Vector2.ZERO, _cover.size))
	if _disc == null or _disc_unit != _unit:
		_disc = _make_disc(_theme, _unit)
		_disc_unit = _unit
	_cover.draw_texture_rect(_disc, Rect2(c - Vector2.ONE * 30.0 * _unit, Vector2.ONE * 60.0 * _unit), false)


## Immagine unica: con cerchi e archi separati il disco costava ottanta chiamate di disegno a
## ogni fotogramma, più di tutto il resto della home.
static func _make_disc(t: HubTheme, unit: float) -> Texture2D:
	var shapes: String = ""
	for i in 12:
		var r: float = 27.0 - i * 2.0
		var from: Vector2 = Vector2.ONE * 30.0 + Vector2.from_angle(i) * r
		var to: Vector2 = Vector2.ONE * 30.0 + Vector2.from_angle(i + 3.0) * r
		shapes += '<circle cx="30" cy="30" r="%f" fill="#%s"/>' % [r, t.primary.lerp(t.title_top, i / 12.0).to_html(false)]
		shapes += '<path d="M%f %fA%f %f 0 0 1 %f %f" fill="none" stroke="#fff" stroke-opacity="0.467" stroke-width="%f"/>' % [
				from.x, from.y, r, r, to.x, to.y, 1.0 / unit]
	shapes += '<circle cx="30" cy="30" r="3" fill="#%s"/>' % t.night.to_html(false)
	return UiTheme.svg(shapes, Vector2i(60, 60), unit)


## Attiva l'analizzatore solo durante la riproduzione con la card visibile.
func _listen(enable: bool) -> void:
	if enable == _listening:
		return
	_listening = enable
	MusicService.listen_spectrum(enable)
	_levels.fill(0.0)
	_track.queue_redraw()


func _sample_spectrum(delta: float) -> void:
	_spectrum_tick += delta
	if _spectrum_tick < 1.0 / SPECTRUM_HZ:
		return
	var dt := _spectrum_tick
	_spectrum_tick = 0.0
	var was_listening := _listening
	_listen(Settings.hub_motion and _track.is_visible_in_tree() and MusicService.is_playing())
	# Lascia passare un mix dopo aver riattivato l'effetto.
	if not _listening or not was_listening:
		return
	var fft := MusicService.menu_spectrum()
	if fft == null:
		return
	var decay := exp(-dt / 0.14)
	for i in BANDS:
		var stereo := fft.get_magnitude_for_frequency_range(_edges[i], _edges[i + 1])
		var db := linear_to_db(maxf(0.00001, maxf(stereo.x, stereo.y)))
		var level := clampf((db + 68.0) / 60.0, 0.0, 1.0)
		_levels[i] = maxf(level * level, _levels[i] * decay)
	_bars_ink.set_shader_parameter("levels", _levels)


func _draw_spectrum() -> void:
	var ratio := float(_progress.value) / 100.0
	var width := _track.size.x
	if _time.visible and not _stacked:
		width += (_time.get_parent() as Control).get_theme_constant("separation") + _time.size.x
	var count := maxi(1, int(width / (6 * _unit)))
	# Lo spettro prosegue sopra il tempo, ma il seek termina al bordo della traccia.
	var cursor_x := _track.size.x * ratio
	var fade := maxf(1.0, width * 0.06)
	var y := _track.size.y * 0.5
	var ahead := Color(_theme.ink_soft, 0.75)
	# Le barre partono 9 unità sotto il centro e salgono al massimo di 35, più una di respiro per lato.
	_bars.position = Vector2(0.0, y - 27.0 * _unit)
	_bars.size = Vector2(width, 37.0 * _unit)
	for entry: Array in [["levels", _levels], ["box", _bars.size], ["count", float(count)], ["unit", _unit], ["cursor", cursor_x],
			["fade", fade], ["played", Vector4(_theme.glow.r, _theme.glow.g, _theme.glow.b, _theme.glow.a)],
			["ahead", Vector4(ahead.r, ahead.g, ahead.b, ahead.a)]]:
		_bars_ink.set_shader_parameter(entry[0], entry[1])
	_track.draw_circle(Vector2(cursor_x, y + 22 * _unit), 6 * _unit, Color.WHITE, true, -1, true)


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
	_on_state(MusicService.is_playing())
	_levels.fill(0.0)
	if info == null:
		_listen(false)
	_info = info
	var has: bool = info != null
	_time.visible = has and (_stacked or _span() >= 720)
	_elapsed_sec = -1
	_time.text = ""
	set_process(has or _requests.active != null)
	_title.text = info.display_title() if has else "Scegli un brano da suonare"
	# Modalità del brano invece della provenienza: niente nomi di altri giochi (AGENTS.md).
	var origin: String = Ui.mode_name(info.key_count) if has else ""
	_artist.text = ("%s  ·  %s  ·  %s" % [info.artist, info.version, origin]) if has else "Nessun audio disponibile nella coda"
	for b in [_prev, _play, _next]:
		b.visible = has
	_pointer = -2
	_track.visible = has
	_requests.invalidate()
	_cover.texture = _request_cover(info.background_path) if has else null
	_cover.visible = has and _span() >= 660
	_cover.queue_redraw()
	_progress.value = 0.0
	_track.queue_redraw()


func _on_state(playing: bool) -> void:
	if not playing:
		_listen(false)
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
			_cover.visible = _span() >= 660
	if _info == null:
		set_process(_requests.active != null)
		return
	_sample_spectrum(delta)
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
	_requests.submit(CoverJob.new(path, 512))
	return null


func _exit_tree() -> void:
	_listen(false)
	var job := _requests.detach()
	if job != null:
		Library.retire_job(job)


## Pulsante di trasporto con l'icona disegnata (niente glifi: non tutti i font li hanno).
class TransportButton extends Button:
	enum Icon { PREV, PLAY, PAUSE, NEXT }
	var icon_kind: int = Icon.PLAY
	var ink: Color = Palette.MOONLIGHT
	var unit: float = 1.0

	func _draw() -> void:
		var c: Vector2 = size * 0.5
		var s: float = 13.0 * unit
		var col: Color = ink if not disabled else Palette.MUTED
		match icon_kind:
			Icon.PLAY:
				draw_colored_polygon(PackedVector2Array([c + Vector2(-s * 0.7, -s), c + Vector2(s, 0), c + Vector2(-s * 0.7, s)]), col)
			Icon.PAUSE:
				draw_rect(Rect2(c + Vector2(-s * 0.8, -s), Vector2(s * 0.6, s * 2.0)), col)
				draw_rect(Rect2(c + Vector2(s * 0.2, -s), Vector2(s * 0.6, s * 2.0)), col)
			Icon.PREV, Icon.NEXT:
				var d: float = -1.0 if icon_kind == Icon.PREV else 1.0
				draw_colored_polygon(PackedVector2Array([c + Vector2(-10 * d, -11) * unit, c + Vector2(7 * d, 0) * unit, c + Vector2(-10 * d, 11) * unit]), col)
				draw_line(c + Vector2(9 * d, -11) * unit, c + Vector2(9 * d, 11) * unit, col, 4 * unit, true)


func _scrub(event: InputEvent) -> void:
	var touch := event is InputEventScreenTouch or event is InputEventScreenDrag
	if not touch and not (event is InputEventMouseMotion or (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT)):
		return
	var id: int = event.index if touch else -1
	var button := event is InputEventScreenTouch or event is InputEventMouseButton
	var duration := MusicService.get_length_ms()
	if button and event.canceled and id != _pointer:
		return
	if duration <= 0 or MusicService.current != _info or (button and event.canceled):
		_pointer = -2
		# In pausa il secondo corrente resta invariato dopo l'annullamento.
		_elapsed_sec = -1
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
