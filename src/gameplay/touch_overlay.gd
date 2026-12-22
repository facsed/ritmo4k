## Le quattro zone di tocco durante la partita: tinta leggera, confini e luce sulla zona premuta.
## Mostrato su dispositivi touch o col mouse come dito.
## Le tinte stanno solo ai lati del campo: sopra le note coprirebbero quello che si deve leggere.
## Dentro il campo restano i confini, e solo sotto la linea di giudizio.
class_name TouchOverlay
extends Control

const FILL_ALPHA := 0.4
const PRESSED_ALPHA := 0.95
const LINE_ALPHA := 0.9

var opacity: float = 0.5

var _zones: Array[Rect2] = []
var _stage: Rect2 = Rect2()
var _hit_y: float = 0.0
var _down: PackedByteArray = PackedByteArray([0, 0, 0, 0])
# Riusati a ogni disegno: nessuna allocazione per colpo.
var _points: PackedVector2Array = PackedVector2Array()
var _colors: PackedColorArray = PackedColorArray()


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_points.resize(4)
	_colors.resize(4)


func set_layout(zones: Array[Rect2], stage: Rect2, hit_y: float) -> void:
	_zones = zones
	_stage = stage
	_hit_y = hit_y
	queue_redraw()


func set_lane(lane: int, down: bool) -> void:
	if lane < 0 or lane >= _down.size() or bool(_down[lane]) == down:
		return
	_down[lane] = 1 if down else 0
	if visible and opacity > 0.0:
		queue_redraw()


func _draw() -> void:
	if opacity <= 0.0:
		return
	for i in _zones.size():
		var z: Rect2 = _zones[i]
		var tint: Color = Palette.LAVENDER if i == 0 or i == _zones.size() - 1 else Palette.IVORY
		var alpha: float = (PRESSED_ALPHA if _down[i] == 1 else FILL_ALPHA) * opacity
		_fade(z.position.x, minf(z.end.x, _stage.position.x), z, Color(tint, alpha))
		_fade(maxf(z.position.x, _stage.end.x), z.end.x, z, Color(tint, alpha))
		if i == 0:
			continue
		var x: float = z.position.x
		var inside: bool = x > _stage.position.x and x < _stage.end.x
		var top: float = maxf(z.position.y, _hit_y) if inside else z.position.y
		draw_line(Vector2(x, top), Vector2(x, z.end.y), Color(Palette.LAVENDER, LINE_ALPHA * opacity), 2.0)
	if not _zones.is_empty() and _zones[0].position.y > 0.0:
		var y: float = _zones[0].position.y
		var line := Color(Palette.LAVENDER, LINE_ALPHA * opacity)
		draw_line(Vector2(0.0, y), Vector2(maxf(0.0, _stage.position.x), y), line, 2.0)
		draw_line(Vector2(_stage.end.x, y), Vector2(size.x, y), line, 2.0)


## Fascia da x0 a x1, piena in basso (dove stanno le dita) e trasparente in alto.
func _fade(x0: float, x1: float, z: Rect2, color: Color) -> void:
	if x1 <= x0:
		return
	var clear := Color(color, color.a * 0.15)
	_points[0] = Vector2(x0, z.position.y)
	_points[1] = Vector2(x1, z.position.y)
	_points[2] = Vector2(x1, z.end.y)
	_points[3] = Vector2(x0, z.end.y)
	_colors[0] = clear
	_colors[1] = clear
	_colors[2] = color
	_colors[3] = color
	draw_polygon(_points, _colors)
