## Anteprima ed editor "drag & resize" del layout touch (Impostazioni → Layout touch).
## Le zone si disegnano SEMPRE da `TouchInputRouter.compute_mania_zones()` /
## `compute_taiko_zones()` (Agent B), cioè esattamente quelle che userà la partita.
## Maniglie (cerchi) per modificare a dito:
## - 4K: trascina lo stage → spostamento orizzontale; maniglia in alto → altezza hitbox;
##   maniglia a destra → larghezza colonne; maniglia in basso → margine inferiore.
## - Tamburo a fasce: maniglia in alto → altezza delle fasce.
## - Tamburo "DRUM": maniglia sull'anello esterno → raggio esterno; su quello interno → raggio interno.
## I valori si cambiano in proporzione al movimento (funziona qualunque sia la normalizzazione
## usata dal router): `changed` durante il trascinamento, `committed` al rilascio.
class_name TouchLayoutEditor
extends Control

signal changed(key: String, value: float)
signal committed(key: String, value: float)

const HANDLE_R := 13.0
const GRAB_R := 30.0   ## raggio di presa: più largo del disegno, per le dita

## "mania" o "taiko".
var mode: String = "mania"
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
	if mode == "mania":
		_draw_mania(sr)
	else:
		_draw_taiko(sr)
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


func _draw_taiko(sr: Rect2) -> void:
	var zones: Array[Dictionary] = TouchInputRouter.compute_taiko_zones(device_size)
	var top_y: float = INF
	var center_x: float = sr.get_center().x
	for z in zones:
		var lane: int = int(z.get("lane", 0))
		var kat: bool = TaikoRuleset.lane_is_kat(lane)
		var c: Color = Palette.ACCENT_KAT if kat else Palette.ACCENT_DON
		var name: String = "bordo" if kat else "centro"
		if z.has("rect"):
			var r: Rect2 = _map_rect(z["rect"])
			top_y = minf(top_y, r.position.y)
			draw_rect(r.grow(-1.5), Color(c, 0.22))
			draw_rect(r.grow(-1.5), Color(c, 0.85), false, 1.5)
			draw_string(_font, Vector2(r.position.x, r.get_center().y + 6), name, HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 15, Palette.TEXT_PRIMARY)
		elif z.has("center"):
			var cen: Vector2 = _map_point(z["center"])
			var k: float = _scale()
			var inner: float = float(z.get("inner", 0.0)) * k
			var outer: float = float(z.get("outer", 0.0)) * k
			var side: int = int(z.get("side", 1))
			# Mezza corona (bordo) o mezzo disco (centro) dal lato indicato.
			var a0: float = PI * 0.5 if side < 0 else -PI * 0.5
			var rr: float = outer
			if rr > 1e6:
				rr = maxf(inner * 1.5, sr.size.x)
			rr = minf(rr, sr.size.length())
			_draw_half_disc(cen, rr, a0, Color(c, 0.3 if kat else 0.5))
			draw_arc(cen, rr, a0, a0 + PI, 48, Color(c, 0.9), 1.5, true)
			var lp: Vector2 = cen + Vector2(side * (rr * 0.6 if not kat else (inner + outer) * 0.5), 6)
			draw_string(_font, lp - Vector2(30, 0), name, HORIZONTAL_ALIGNMENT_CENTER, 60, 13, Palette.TEXT_PRIMARY)
			if (kat and side > 0 and not Settings.taiko_rim_whole_screen) or (not kat and side < 0):
				var key: String = "taiko_drum_outer_radius" if kat else "taiko_drum_inner_radius"
				_handles.append({"key": key, "pos": cen + Vector2(side * rr, 0), "center": cen})
	if Settings.taiko_layout == "DRUM":
		top_y = sr.end.y - sr.size.y * Settings.taiko_zone_height
	if top_y < INF:
		_handles.append({"key": "taiko_zone_height", "pos": Vector2(center_x, top_y)})


func _draw_half_disc(c: Vector2, r: float, a0: float, col: Color) -> void:
	var pts := PackedVector2Array([c])
	for i in 25:
		var a: float = a0 + PI * i / 24.0
		pts.append(c + Vector2(cos(a), sin(a)) * r)
	draw_colored_polygon(pts, col)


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
		"taiko_zone_height":
			v = clampf(_drag_start_value - d.y / sr.size.y, 0.2, 1.0)
		"taiko_drum_inner_radius", "taiko_drum_outer_radius":
			var ref := maxf(1, minf(sr.size.y * Settings.taiko_zone_height * TouchLayout.DRUM_REFERENCE, sr.size.x * 0.5))
			var inside := _drag_key == "taiko_drum_inner_radius"
			v = clampf(_drag_start_value + (-d.x if inside else d.x) / ref, 0.1, 1.0 if inside else 1.5)
	_drag_value = snappedf(v, 0.01)
	changed.emit(_drag_key, _drag_value)
	queue_redraw()
