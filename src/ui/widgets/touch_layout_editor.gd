## Anteprima ed editor "drag & resize" del layout touch (Impostazioni → Layout touch).
## Le zone si disegnano SEMPRE da `TouchInputRouter.compute_mania_zones()`,
## cioè esattamente quelle che userà la partita.
## Maniglie (cerchi) per modificare a dito:
## - 4K: trascina lo stage → spostamento orizzontale; maniglia in alto → altezza hitbox;
##   maniglia a destra → larghezza colonne; maniglia in basso → margine inferiore.
## I valori si cambiano in proporzione al movimento (funziona qualunque sia la normalizzazione
## usata dal router): `changed` durante il trascinamento, `committed` al rilascio.
class_name TouchLayoutEditor
extends Control

signal changed(key: String, value: float)
signal committed(key: String, value: float)

const HANDLE_R := 13.0
const GRAB_R := 30.0   ## raggio di presa: più largo del disegno, per le dita

## Dimensione dello schermo simulato (1280×720 orizzontale, 720×1280 verticale).
var device_size: Vector2 = Vector2(1280, 720)
## Nomi dei tasti da scrivere sulle zone (facoltativo).
var lane_labels: PackedStringArray = PackedStringArray()

var _pointer := -2
var _drag_key: String = ""
var _drag_start_pos: Vector2 = Vector2.ZERO
var _drag_start_value: float = 0.0
var _drag_ref: float = 1.0
var _drag_value: float = 0.0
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


func _map_point(p: Vector2) -> Vector2:
	return screen_rect().position + p * _scale()


# ------------------------------------------------------------------ disegno

func _draw() -> void:
	var sr: Rect2 = screen_rect()
	# Cornice del telefono e schermo.
	draw_style_box(UiTheme.box(Palette.NIGHT, Palette.MIST, 2, 10), sr.grow(6))
	draw_rect(sr, Color(Palette.OCEAN, 0.62))
	_handles.clear()
	_draw_mania(sr)
	for h in _handles:
		var point: Vector2 = h["pos"]
		var inset := Vector2.ONE * (HANDLE_R + 3)
		h["pos"] = point.clamp(sr.position, sr.end).clamp(inset, (size - inset).max(inset))
		var active: bool = h["key"] == _drag_key
		draw_circle(h["pos"], HANDLE_R + 3, Palette.BG_CANVAS)
		draw_circle(h["pos"], HANDLE_R, Palette.ACCENT_GOLD if active else Palette.TEXT_PRIMARY)
		draw_circle(h["pos"], HANDLE_R - 5, Palette.OCEAN if not active else Palette.ACCENT_GOLD.darkened(0.3))


func _draw_mania(sr: Rect2) -> void:
	var zones: Array[Rect2] = TouchInputRouter.compute_mania_zones(device_size)
	if zones.is_empty():
		return
	var union: Rect2 = _map_rect(zones[0])
	for i in zones.size():
		var r: Rect2 = _map_rect(zones[i])
		union = union.merge(r)
		var c: Color = Palette.LAVENDER if i == 0 or i == zones.size() - 1 else Palette.TEXT_PRIMARY
		draw_rect(r.grow(-1.5), Color(c, 0.16))
		draw_rect(r.grow(-1.5), Color(c, 0.7), false, 1.5)
		var lab: String = lane_labels[i] if i < lane_labels.size() else str(i + 1)
		draw_string(_font, Vector2(r.position.x, r.end.y - 12), lab, HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 16, Palette.TEXT_PRIMARY)
	_handles.append({"key": "mania_hitbox_height", "pos": Vector2(union.get_center().x, union.position.y)})
	_handles.append({"key": "mania_column_width", "pos": Vector2(union.end.x, union.get_center().y)})
	_handles.append({"key": "mania_bottom_margin", "pos": Vector2(union.position.x, sr.end.y - Settings.mania_bottom_margin * sr.size.y)})
	_handles.append({"key": "mania_stage_offset_x", "pos": union.get_center(), "body": union})


# ------------------------------------------------------------------ input

func _cancel_drag() -> void:
	if _drag_key != "":
		changed.emit(_drag_key, _drag_start_value)
	_drag_key = ""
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
		if _drag_key != "":
			_pointer = id
	if id != _pointer:
		return
	accept_event()
	if button and event.canceled:
		_cancel_drag()
	elif button and not event.pressed:
		var key := _drag_key
		_drag_key = ""
		_pointer = -2
		committed.emit(key, _drag_value)
		queue_redraw()
	elif not button:
		_update_drag(event.position)


func _start_drag(p: Vector2) -> void:
	_drag_key = ""
	# Scegli la più vicina quando i raggi di presa si sovrappongono.
	var best := GRAB_R
	var selected := {}
	for h in _handles:
		var distance := p.distance_to(h.pos)
		if distance <= best:
			best = distance
			selected = h
	if not selected.is_empty():
		_begin(selected, p)
		return
	for h in _handles:
		if h.has("body") and (h["body"] as Rect2).has_point(p):
			_begin(h, p)
			return


func _begin(h: Dictionary, p: Vector2) -> void:
	_drag_key = h["key"]
	_drag_start_pos = p
	_drag_start_value = float(Settings.get(_drag_key))
	_drag_value = _drag_start_value
	var sr := screen_rect()
	var base := sr.size.x / 4 if Settings.mania_layout == "portrait" else minf(sr.size.y * TouchLayout.MANIA_LANDSCAPE_COLUMN, sr.size.x / 4)
	_drag_ref = maxf(1, base * 2)
	queue_redraw()


func _update_drag(p: Vector2) -> void:
	var sr: Rect2 = screen_rect()
	var d: Vector2 = p - _drag_start_pos
	var v: float = _drag_start_value
	match _drag_key:
		"mania_stage_offset_x":
			v = clampf(_drag_start_value + d.x / sr.size.x, -0.5, 0.5)
		"mania_bottom_margin":
			v = clampf(_drag_start_value - d.y / sr.size.y, 0.0, 0.4)
		"mania_hitbox_height":
			v = clampf(_drag_start_value - d.y / (sr.size.y * (1.0 - Settings.mania_bottom_margin)), 0.3, 1.0)
		"mania_column_width":
			v = clampf(_drag_start_value + d.x / _drag_ref, 0.5, 1.6)
	_drag_value = snappedf(v, 0.01)
	changed.emit(_drag_key, _drag_value)
	queue_redraw()
