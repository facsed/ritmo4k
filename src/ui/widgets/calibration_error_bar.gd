## Barra degli errori del wizard dell'offset (fase 3): bande delle finestre di giudizio, una
## tacca per tocco (l'ultima più luminosa) e un triangolo dorato sullo scarto medio.
## Sinistra = in anticipo, destra = in ritardo (stessa convenzione della barra in partita).
## Disegnata con _draw(): nessun nodo creato per tocco.
class_name CalibrationErrorBar
extends Control

## Bande: { "judgement": Judgement.Type, "ms": float } dalla più stretta alla più larga.
var bands: Array[Dictionary] = []
var offsets: PackedFloat64Array = PackedFloat64Array()
var judgements: PackedInt32Array = PackedInt32Array()
var mean_ms: float = 0.0
var show_mean: bool = false
## Scritte "in anticipo" / "in ritardo" sotto la barra.
var show_labels: bool = true


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


## Bande dalle finestre del ruleset (rate 1 nel wizard: nessuna conversione).
func set_windows(w: HitWindows) -> void:
	bands.clear()
	if w == null:
		return
	for j in w.order:
		bands.append({"judgement": j, "ms": w.window(j)})
	queue_redraw()


func clear() -> void:
	offsets.clear()
	judgements.clear()
	show_mean = false
	queue_redraw()


func add(offset_ms: float, j: int) -> void:
	offsets.append(offset_ms)
	judgements.append(j)
	queue_redraw()


func set_mean(ms: float) -> void:
	mean_ms = ms
	show_mean = not offsets.is_empty()
	queue_redraw()


func _range_ms() -> float:
	return float(bands[bands.size() - 1]["ms"]) if not bands.is_empty() else 100.0


func _x(ms: float) -> float:
	var r: float = _range_ms()
	return size.x * 0.5 + clampf(ms, -r, r) / r * size.x * 0.5


func _draw() -> void:
	var bar_h: float = minf(size.y, 14.0)
	var y0: float = (minf(size.y, 30.0) - bar_h) * 0.5
	# Bande dalla più larga alla più stretta (quella stretta resta sopra).
	for i in range(bands.size() - 1, -1, -1):
		var ms: float = float(bands[i]["ms"])
		var c: Color = Palette.judgement_color(int(bands[i]["judgement"]) as Judgement.Type)
		var x0: float = _x(-ms)
		draw_rect(Rect2(x0, y0, _x(ms) - x0, bar_h), Color(c, 0.22))
	draw_line(Vector2(size.x * 0.5, y0 - 6.0), Vector2(size.x * 0.5, y0 + bar_h + 6.0), Palette.TEXT_PRIMARY, 2.0)
	var n: int = offsets.size()
	for i in n:
		var x: float = _x(offsets[i])
		var c: Color = Palette.judgement_color(judgements[i] as Judgement.Type)
		var last: bool = i == n - 1
		draw_line(Vector2(x, y0 - (6.0 if last else 2.0)), Vector2(x, y0 + bar_h + (6.0 if last else 2.0)),
				Color(c, 1.0 if last else 0.7), 3.0 if last else 2.0)
	if show_mean:
		var xm: float = _x(mean_ms)
		var tip := Vector2(xm, y0 - 3.0)
		draw_colored_polygon(PackedVector2Array([tip, tip + Vector2(-7, -10), tip + Vector2(7, -10)]), Palette.ACCENT_GOLD)
	if show_labels and size.y >= 40.0:
		var f: Font = UiTheme.default_font()
		var fs: int = UiTheme.FONT_SIZE_SMALL
		var ty: float = y0 + bar_h + 22.0
		draw_string(f, Vector2(0, ty), "in anticipo", HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Palette.TEXT_MUTED)
		draw_string(f, Vector2(0, ty), "in ritardo", HORIZONTAL_ALIGNMENT_RIGHT, size.x, fs, Palette.TEXT_MUTED)
