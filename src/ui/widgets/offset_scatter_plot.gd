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


func _ready() -> void:
	custom_minimum_size = Vector2(240, 160)
	_font = UiTheme.mono_font()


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
	draw_rect(plot, Color(Palette.BG_CANVAS, 0.7))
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
	draw_line(Vector2(plot.position.x, mid), Vector2(plot.end.x, mid), Color(Palette.TEXT_PRIMARY, 0.5), 1.0)
	# Etichette dell'asse y.
	draw_string(_font, Vector2(0, plot.position.y + 12), "+%d" % roundi(yr), HORIZONTAL_ALIGNMENT_RIGHT, left - 6, 12, Palette.TEXT_MUTED)
	draw_string(_font, Vector2(0, mid + 4), "0", HORIZONTAL_ALIGNMENT_RIGHT, left - 6, 12, Palette.TEXT_MUTED)
	draw_string(_font, Vector2(0, plot.end.y - 2), "-%d" % roundi(yr), HORIZONTAL_ALIGNMENT_RIGHT, left - 6, 12, Palette.TEXT_MUTED)
	draw_string(_font, Vector2(plot.position.x + 4, plot.position.y + 14), "in ritardo", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Palette.TEXT_MUTED)
	draw_string(_font, Vector2(plot.position.x + 4, plot.end.y - 4), "in anticipo", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Palette.TEXT_MUTED)
	if events.is_empty():
		draw_string(UiTheme.default_font(), Vector2(plot.position.x, mid - 10), "Nessun colpo registrato", HORIZONTAL_ALIGNMENT_CENTER, plot.size.x, 15, Palette.TEXT_MUTED)
		return
	var t0: float = events[0].time_ms
	var t1: float = events[0].time_ms
	for e in events:
		t0 = minf(t0, e.time_ms)
		t1 = maxf(t1, e.time_ms)
	var span: float = maxf(1.0, t1 - t0)
	for e in events:
		if not Judgement.is_basic(e.judgement):
			continue
		var x: float = plot.position.x + (e.time_ms - t0) / span * plot.size.x
		if not e.has_offset():
			draw_line(Vector2(x, plot.position.y), Vector2(x, plot.end.y), Color(Palette.JUDGE_MANCATO, 0.3), 1.0)
			# marcatore × sul bordo: il MANCATO si riconosce anche senza distinguere i colori
			var by: float = plot.end.y - 5.0
			draw_line(Vector2(x - 3.5, by - 3.5), Vector2(x + 3.5, by + 3.5), Palette.JUDGE_MANCATO, 1.5)
			draw_line(Vector2(x - 3.5, by + 3.5), Vector2(x + 3.5, by - 3.5), Palette.JUDGE_MANCATO, 1.5)
			continue
		var y: float = mid - clampf(e.offset_ms, -yr, yr) * k
		draw_circle(Vector2(x, y), 2.2, Palette.judgement_color(e.judgement))
	# Scarto medio tratteggiato.
	var ym: float = mid - clampf(mean_ms, -yr, yr) * k
	var x0: float = plot.position.x
	while x0 < plot.end.x:
		draw_line(Vector2(x0, ym), Vector2(minf(x0 + 8.0, plot.end.x), ym), Palette.ACCENT_GOLD, 1.5)
		x0 += 14.0
