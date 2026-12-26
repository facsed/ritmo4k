## Grafico a dispersione degli scarti nel tempo (schermata Risultati).
## Asse x = tempo della canzone, asse y = scarto in ms (sopra = in ritardo, sotto = in anticipo).
## Sullo sfondo le bande delle finestre di giudizio, colorate come i giudizi; i MISS senza
## scarto sono linee rosse verticali. Linea tratteggiata = scarto medio.
class_name OffsetScatterPlot
extends Control

var events: Array[HitEvent] = []
## Bande: [{ "judgement": Judgement.Type, "ms": float (mezza ampiezza) }], dalla più stretta.
var bands: Array[Dictionary] = []
var mean_ms: float = 0.0
var _font: Font
## Punto pieno (metà sinistra) e anello (metà destra): una sola immagine per tutti i colpi.
static var _marks: ImageTexture
const MARK := 32
var _points := PackedVector2Array()
var _colors := PackedColorArray()
var _uvs := PackedVector2Array()
var _order := PackedInt32Array()


func _ready() -> void:
	custom_minimum_size = Vector2(240, 160)
	_font = UiTheme.mono_font()
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS


func setup(p_events: Array[HitEvent], p_bands: Array[Dictionary], p_mean: float) -> void:
	events = p_events
	bands = p_bands
	mean_ms = p_mean
	queue_redraw()


## Ampiezza dell'asse y: la banda più larga (o il massimo scarto osservato).
func y_range() -> float:
	var r: float = 20.0
	for b in bands:
		r = maxf(r, float(b["ms"]))
	if bands.is_empty():
		for e in events:
			if e.has_offset():
				r = maxf(r, absf(e.offset_ms))
	return r


func _draw() -> void:
	var left: float = 44.0
	var plot := Rect2(left, 6, maxf(10.0, size.x - left - 6), maxf(10.0, size.y - 12))
	draw_rect(plot, Color(Palette.NIGHT, 0.7))
	var yr: float = y_range()
	var mid: float = plot.get_center().y
	var k: float = plot.size.y * 0.5 / yr
	# Bande dalla più larga alla più stretta, così le strette restano visibili sopra.
	for i in range(bands.size() - 1, -1, -1):
		var b: Dictionary = bands[i]
		var h: float = float(b["ms"]) * k
		var c: Color = Palette.judgement_color(b["judgement"])
		draw_rect(Rect2(plot.position.x, mid - h, plot.size.x, h * 2.0), Color(c, 0.10))
		draw_line(Vector2(plot.position.x, mid - h), Vector2(plot.end.x, mid - h), Color(c, 0.35), 1.0)
		draw_line(Vector2(plot.position.x, mid + h), Vector2(plot.end.x, mid + h), Color(c, 0.35), 1.0)
	draw_line(Vector2(plot.position.x, mid), Vector2(plot.end.x, mid), Color(Palette.MOONLIGHT, 0.5), 1.0)
	# Etichette dell'asse y.
	draw_string(_font, Vector2(0, plot.position.y + 12), "+%d" % roundi(yr), HORIZONTAL_ALIGNMENT_RIGHT, left - 6, 12, Palette.MIST)
	draw_string(_font, Vector2(0, mid + 4), "0", HORIZONTAL_ALIGNMENT_RIGHT, left - 6, 12, Palette.MIST)
	draw_string(_font, Vector2(0, plot.end.y - 2), "-%d" % roundi(yr), HORIZONTAL_ALIGNMENT_RIGHT, left - 6, 12, Palette.MIST)
	draw_string(_font, Vector2(plot.position.x + 4, plot.position.y + 14), "in ritardo", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Palette.MIST)
	draw_string(_font, Vector2(plot.position.x + 4, plot.end.y - 4), "in anticipo", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Palette.MIST)
	if events.is_empty():
		draw_string(UiTheme.default_font(), Vector2(plot.position.x, mid - 10), "Nessun colpo registrato", HORIZONTAL_ALIGNMENT_CENTER, plot.size.x, 15, Palette.MIST)
		return
	var t0: float = _time_of(events[0])
	var t1: float = _time_of(events[0])
	for e in events:
		t0 = minf(t0, _time_of(e))
		t1 = maxf(t1, _time_of(e))
	var span: float = maxf(1.0, t1 - t0)
	_points.clear()
	_colors.clear()
	_uvs.clear()
	_order.clear()
	var misses := PackedVector2Array()
	for e in events:
		if not Judgement.is_basic(e.judgement):
			continue
		var x: float = plot.position.x + (_time_of(e) - t0) / span * plot.size.x
		if e.judgement == Judgement.Type.MISS:
			misses.append(Vector2(x, plot.position.y))
			misses.append(Vector2(x, plot.end.y))
			continue
		if not e.has_offset():
			continue
		var y: float = mid - clampf(e.offset_ms, -yr, yr) * k
		_add_mark(Vector2(x, y), e.is_tail, Palette.judgement_color(e.judgement))
	if not misses.is_empty():
		draw_multiline(misses, Color(Palette.ACCENT_RED, 0.35), 1.0)
	# Tutti i colpi in un disegno solo: uno per uno erano 2.500 ordini alla scheda grafica a ogni
	# fotogramma, e il telefono scendeva a 44 FPS.
	if not _order.is_empty():
		RenderingServer.canvas_item_add_triangle_array(get_canvas_item(), _order, _points, _colors, _uvs,
				PackedInt32Array(), PackedFloat32Array(), _mark_texture().get_rid())
	# Scarto medio tratteggiato.
	var ym: float = mid - clampf(mean_ms, -yr, yr) * k
	var x0: float = plot.position.x
	while x0 < plot.end.x:
		draw_line(Vector2(x0, ym), Vector2(minf(x0 + 8.0, plot.end.x), ym), Palette.IVORY, 1.5)
		x0 += 14.0


func _add_mark(at: Vector2, ring: bool, color: Color) -> void:
	# L'immagine ha un bordo vuoto: il segno ne occupa i tre quarti.
	var r: float = (3.95 if ring else 2.2) / 0.75
	var u: float = 0.5 if ring else 0.0
	var i: int = _points.size()
	_points.append_array([at + Vector2(-r, -r), at + Vector2(r, -r), at + Vector2(r, r), at + Vector2(-r, r)])
	_uvs.append_array([Vector2(u, 0), Vector2(u + 0.5, 0), Vector2(u + 0.5, 1), Vector2(u, 1)])
	_colors.append_array([color, color, color, color])
	_order.append_array([i, i + 1, i + 2, i, i + 2, i + 3])


static func _mark_texture() -> ImageTexture:
	if _marks != null:
		return _marks
	var img := Image.create_empty(MARK * 2, MARK, false, Image.FORMAT_RGBA8)
	var radius: float = MARK * 0.5 * 0.75
	for y in MARK:
		for x in MARK:
			var d: float = Vector2(x + 0.5 - MARK * 0.5, y + 0.5 - MARK * 0.5).length()
			var disc: float = clampf(radius - d + 0.5, 0.0, 1.0)
			# Anello spesso 1,5 su un raggio esterno di 3,95.
			var hole: float = clampf(radius * (1.0 - 1.5 / 3.95) - d + 0.5, 0.0, 1.0)
			img.set_pixel(x, y, Color(1, 1, 1, disc))
			img.set_pixel(x + MARK, y, Color(1, 1, 1, disc - hole))
	img.generate_mipmaps()
	_marks = ImageTexture.create_from_image(img)
	return _marks


static func _time_of(e: HitEvent) -> float:
	return float(e.get_meta("target_ms", e.time_ms))
