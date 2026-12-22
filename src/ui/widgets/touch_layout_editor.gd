## Editor del layout touch (Impostazioni → Layout touch): lo schermo in miniatura, tagliato nelle
## quattro zone che userà la partita (sempre da `TouchInputRouter.compute_mania_zones()`).
## Si trascinano i tre confini, prendendoli in qualsiasi punto della loro altezza, e la linea in
## alto che lascia libera la parte superiore. Con Settings.touch_mirrored i confini esterni si
## muovono a specchio e quello centrale resta fermo.
## `changed` durante il trascinamento, `committed` al rilascio.
class_name TouchLayoutEditor
extends Control

signal changed(splits: Array[float], top: float)
signal committed(splits: Array[float], top: float)

const NONE := -1
const TOP := 3         ## maniglia della linea in alto; 0..2 sono i confini
const HANDLE_R := 13.0
const GRAB_R := 30.0   ## raggio di presa: più largo del disegno, per le dita

## Dimensione dello schermo simulato (1280×720 orizzontale, 720×1280 verticale).
var device_size: Vector2 = Vector2(1280, 720)
## Campo di gioco della skin, solo come riferimento (coordinate del dispositivo).
var stage: Rect2 = Rect2()
## Nomi dei tasti da scrivere sulle zone (facoltativo).
var lane_labels: PackedStringArray = PackedStringArray()

var _pointer := -2
var _drag: int = NONE
var _grab_offset: Vector2 = Vector2.ZERO
var _start_splits: Array[float] = []
var _start_top: float = 0.0
var _handles: Array[Dictionary] = []   ## { key, pos (px nel controllo) }
var _font: Font


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	custom_minimum_size = Vector2(260, 200)
	_font = UiTheme.default_font()
	clip_contents = true
	resized.connect(_cancel_drag)
	visibility_changed.connect(_cancel_drag)
	get_window().focus_exited.connect(_cancel_drag)
	# Metodo (non lambda): Godot scollega da solo il segnale quando questo nodo viene liberato.
	Settings.changed.connect(_on_settings_changed)


func _on_settings_changed(_key: String) -> void:
	queue_redraw()


## Rettangolo dello "schermo" simulato dentro il controllo (stesso aspetto del dispositivo).
func screen_rect() -> Rect2:
	var pad: float = HANDLE_R + 4.0
	var avail: Vector2 = (size - Vector2(pad, pad) * 2.0).max(Vector2.ONE)
	var s: float = minf(avail.x / device_size.x, avail.y / device_size.y)
	var sz: Vector2 = device_size * maxf(s, 0.01)
	return Rect2((size - sz) * 0.5, sz)


func _scale() -> float:
	return screen_rect().size.x / device_size.x


## Da coordinate del dispositivo a coordinate del controllo.
func _map_rect(r: Rect2) -> Rect2:
	var sr: Rect2 = screen_rect()
	var k: float = _scale()
	return Rect2(sr.position + r.position * k, r.size * k)


# ------------------------------------------------------------------ disegno

func _draw() -> void:
	var sr: Rect2 = screen_rect()
	# Cornice del telefono e schermo.
	draw_style_box(UiTheme.box(Palette.NIGHT, Palette.MIST, 2, 10), sr.grow(6))
	draw_rect(sr, Color(Palette.OCEAN, 0.62))
	_handles.clear()
	var zones: Array[Rect2] = TouchInputRouter.compute_mania_zones(device_size)
	if zones.is_empty():
		return
	for i in zones.size():
		var r: Rect2 = _map_rect(zones[i])
		var tint: Color = Palette.LAVENDER if i == 0 or i == zones.size() - 1 else Palette.IVORY
		draw_rect(r, Color(tint, 0.2))
	if stage.has_area():
		var field: Rect2 = _map_rect(stage).intersection(sr)
		draw_rect(field, Color(Palette.NIGHT, 0.45))
		draw_rect(field, Color(Palette.MIST, 0.5), false, 1.0)
	for i in zones.size():
		var r: Rect2 = _map_rect(zones[i])
		var label: String = lane_labels[i] if i < lane_labels.size() else str(i + 1)
		draw_string(_font, Vector2(r.position.x, r.end.y - 34), label, HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 24, Palette.IVORY)
		draw_string(_font, Vector2(r.position.x, r.end.y - 12), "%d%%" % roundi(zones[i].size.x / device_size.x * 100.0),
				HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 14, Palette.MIST)
		if i > 0:
			_split_line(i - 1, r)
	var top: float = _map_rect(zones[0]).position.y
	draw_line(Vector2(sr.position.x, top), Vector2(sr.end.x, top), _line_color(TOP), 2.0)
	# A un quarto della larghezza: al centro si sovrapporrebbe ai confini.
	_handles.append({"key": TOP, "pos": Vector2(sr.position.x + sr.size.x * 0.125, top)})
	for h in _handles:
		var inset := Vector2.ONE * (HANDLE_R + 3)
		h["pos"] = (h["pos"] as Vector2).clamp(inset, (size - inset).max(inset))
		draw_circle(h["pos"], HANDLE_R + 3, Palette.NIGHT)
		draw_circle(h["pos"], HANDLE_R, _line_color(h["key"]))


func _split_line(index: int, zone: Rect2) -> void:
	var x: float = zone.position.x
	draw_line(Vector2(x, zone.position.y), Vector2(x, zone.end.y), _line_color(index), 2.0)
	if index == 1 and Settings.touch_mirrored:
		return  # a specchio il centro è fisso: niente maniglia
	_handles.append({"key": index, "pos": Vector2(x, zone.get_center().y)})


func _line_color(key: int) -> Color:
	return Palette.ACCENT_GOLD if key == _drag else Palette.LAVENDER


# ------------------------------------------------------------------ input

func _cancel_drag() -> void:
	if _drag != NONE:
		changed.emit(_start_splits, _start_top)
	_drag = NONE
	_pointer = -2
	queue_redraw()


func _gui_input(event: InputEvent) -> void:
	var touch := event is InputEventScreenTouch or event is InputEventScreenDrag
	if not touch and not (event is InputEventMouseMotion or (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT)):
		return
	var id: int = event.index if touch else -1
	var button := event is InputEventMouseButton or event is InputEventScreenTouch
	if button and event.pressed and _pointer == -2:
		_start_drag(event.position)
		if _drag != NONE:
			_pointer = id
	if id != _pointer:
		return
	accept_event()
	if button and event.canceled:
		_cancel_drag()
	elif button and not event.pressed:
		_drag = NONE
		_pointer = -2
		committed.emit(Settings.touch_splits(), Settings.touch_zone_top)
		queue_redraw()
	elif not button:
		_update_drag(event.position)


## Prima le maniglie, poi le linee dei confini in tutta la loro altezza.
func _start_drag(p: Vector2) -> void:
	_drag = NONE
	var best: float = GRAB_R
	for h in _handles:
		var distance: float = p.distance_to(h["pos"])
		if distance <= best:
			best = distance
			_drag = h["key"]
			_grab_offset = (h["pos"] as Vector2) - p
	if _drag == NONE and screen_rect().has_point(p):
		best = GRAB_R
		for h in _handles:
			var dx: float = absf(p.x - (h["pos"] as Vector2).x)
			if h["key"] != TOP and dx <= best:
				best = dx
				_drag = h["key"]
				_grab_offset = (h["pos"] as Vector2) - p
	_start_splits = Settings.touch_splits()
	_start_top = Settings.touch_zone_top
	queue_redraw()


func _update_drag(p: Vector2) -> void:
	var sr: Rect2 = screen_rect()
	var at: Vector2 = (p + _grab_offset - sr.position) / sr.size
	var splits: Array[float] = Settings.touch_splits()
	var top: float = Settings.touch_zone_top
	if _drag == TOP:
		top = clampf(snappedf(at.y, 0.01), 0.0, 0.6)
	elif _drag != NONE:
		splits = TouchLayout.move_split(splits, _drag, snappedf(at.x, 0.01), Settings.touch_mirrored)
	changed.emit(splits, top)
	queue_redraw()
