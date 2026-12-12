## Barra degli errori (in basso al centro): bande delle finestre di giudizio, tacche colorate
## degli ultimi colpi (in anticipo a sinistra, in ritardo a destra) e freccia della media mobile.
##
## Prestazioni: si ridisegna solo mentre qualche tacca sta ancora sfumando (prima lo faceva a ogni
## frame per tutta la partita); i colori dei giudizi e la finestra più larga si calcolano una volta.
class_name HitErrorBar
extends Control

const TICK_LIFE_USEC := 3000000

var model := HitErrorModel.new()
## Finestre di giudizio del ruleset (ms nella scala della mappa) e rate per riportarle in ms reali.
var windows: HitWindows:
	set(v):
		windows = v
		_max_w = -1.0
		queue_redraw()
var rate: float = 1.0:
	set(v):
		rate = v
		_max_w = -1.0
		queue_redraw()

var _tri := PackedVector2Array([Vector2.ZERO, Vector2.ZERO, Vector2.ZERO])  # freccia della media (riusata)
## Colore di ogni giudizio, indice = Judgement.Type (0..7): Palette.judgement_color ne costruisce
## alcuni da una stringa esadecimale a ogni chiamata, qui li si legge da un array.
var _colors := PackedColorArray()
## Finestra più larga in ms reali (-1 = da ricalcolare).
var _max_w: float = -1.0
## Momento dell'ultima tacca aggiunta: dopo TICK_LIFE_USEC sono tutte sparite.
var _last_add_usec: int = 0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_colors.resize(Judgement.Type.TICK_MISS + 1)
	for j in _colors.size():
		_colors[j] = Palette.judgement_color(j as Judgement.Type)
	set_process(false)


func add(offset_ms: float, judgement: int) -> void:
	var now: int = Time.get_ticks_usec()
	model.add(offset_ms, judgement, now)
	_last_add_usec = now
	set_process(true)
	queue_redraw()


func clear() -> void:
	model.clear()
	set_process(false)
	queue_redraw()


func _process(_delta: float) -> void:
	# le tacche sfumano col tempo: ridisegno finché l'ultima non è sparita, poi mi fermo
	queue_redraw()
	if Time.get_ticks_usec() - _last_add_usec > TICK_LIFE_USEC:
		set_process(false)


func _max_window() -> float:
	if _max_w > 0.0:
		return _max_w
	if windows == null:
		return 150.0
	var m: float = 1.0
	for j in windows.order:
		m = maxf(m, windows.window(j))
	_max_w = m / maxf(0.05, rate)
	return _max_w


func _color(j: int) -> Color:
	return _colors[j] if j >= 0 and j < _colors.size() else Palette.TEXT_MUTED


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
			draw_rect(Rect2(half - w, cy - band_h * 0.5, w * 2.0, band_h), Color(_color(j), 0.35))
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
		var j2: int = model.judgement_at(i)
		# ridondanza non cromatica (v0.6): le tacche del MAX sono più alte, i MANCATO più bassi
		var hk: float = 0.48 if j2 == Judgement.Type.PERFECT else (0.22 if j2 == Judgement.Type.MISS else 0.4)
		draw_rect(Rect2(x - 1.5, cy - size.y * hk, 3.0, size.y * hk * 2.0), Color(_color(j2), a))
	if model.has_mean:
		var mx: float = half + clampf(model.mean_ms / max_w, -1.0, 1.0) * half
		_tri[0] = Vector2(mx - 6, -2)
		_tri[1] = Vector2(mx + 6, -2)
		_tri[2] = Vector2(mx, 7)
		draw_colored_polygon(_tri, Palette.TEXT_PRIMARY)
