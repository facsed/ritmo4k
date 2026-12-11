## Barra degli errori (in basso al centro): bande delle finestre di giudizio, tacche colorate
## degli ultimi colpi (in anticipo a sinistra, in ritardo a destra) e freccia della media mobile.
class_name HitErrorBar
extends Control

const TICK_LIFE_USEC := 3000000

var model := HitErrorModel.new()
## Finestre di giudizio del ruleset (ms nella scala della mappa) e rate per riportarle in ms reali.
var windows: HitWindows
var rate: float = 1.0

var _tri := PackedVector2Array([Vector2.ZERO, Vector2.ZERO, Vector2.ZERO])  # freccia della media (riusata)


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func add(offset_ms: float, judgement: int) -> void:
	model.add(offset_ms, judgement, Time.get_ticks_usec())
	queue_redraw()


func clear() -> void:
	model.clear()
	queue_redraw()


func _process(_delta: float) -> void:
	if model.count() > 0:
		queue_redraw()  # le tacche sfumano col tempo


func _max_window() -> float:
	if windows == null:
		return 150.0
	var m: float = 1.0
	for j in windows.order:
		m = maxf(m, windows.window(j))
	return m / maxf(0.05, rate)


func _draw() -> void:
	var half: float = size.x * 0.5
	var cy: float = size.y * 0.5
	var max_w: float = _max_window()
	var band_h: float = size.y * 0.28
	# bande dalla più larga alla più stretta, così le strette restano visibili sopra
	if windows != null:
		for idx in range(windows.order.size() - 1, -1, -1):
			var j: int = windows.order[idx]
			var w: float = windows.window(j) / maxf(0.05, rate) / max_w * half
			draw_rect(Rect2(half - w, cy - band_h * 0.5, w * 2.0, band_h), Color(Palette.judgement_color(j as Judgement.Type), 0.35))
	else:
		draw_rect(Rect2(0, cy - band_h * 0.5, size.x, band_h), Color(Palette.TEXT_MUTED, 0.25))
	draw_rect(Rect2(half - 1.0, 0, 2.0, size.y), Color(Palette.TEXT_PRIMARY, 0.8))
	var now: int = Time.get_ticks_usec()
	for i in model.count():
		var age: int = now - model.usec_at(i)
		if age > TICK_LIFE_USEC:
			continue
		var x: float = half + clampf(model.offset_at(i) / max_w, -1.0, 1.0) * half
		var a: float = 1.0 - float(age) / TICK_LIFE_USEC
		draw_rect(Rect2(x - 1.5, cy - size.y * 0.4, 3.0, size.y * 0.8), Color(Palette.judgement_color(model.judgement_at(i) as Judgement.Type), a))
	if model.has_mean:
		var mx: float = half + clampf(model.mean_ms / max_w, -1.0, 1.0) * half
		_tri[0] = Vector2(mx - 6, -2)
		_tri[1] = Vector2(mx + 6, -2)
		_tri[2] = Vector2(mx, 7)
		draw_colored_polygon(_tri, Palette.TEXT_PRIMARY)
