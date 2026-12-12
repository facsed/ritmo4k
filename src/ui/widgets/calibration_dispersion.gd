## Dispersione dei tocchi della fase 1: un puntino per tocco sull'asse ±150 ms (in grigio gli
## outlier scartati dalla statistica), linea dorata = stima, fascia = intervallo di confidenza.
class_name CalibrationDispersion
extends Control

const RANGE_MS := 150.0

var deltas: PackedFloat64Array = PackedFloat64Array()
var estimate: CalibrationStats.Estimate = null


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func setup(p_deltas: PackedFloat64Array, p_estimate: CalibrationStats.Estimate) -> void:
	deltas = p_deltas
	estimate = p_estimate
	queue_redraw()


func _x(ms: float) -> float:
	var w: float = size.x - 48.0
	return 24.0 + (clampf(ms, -RANGE_MS, RANGE_MS) + RANGE_MS) / (2.0 * RANGE_MS) * w


func _draw() -> void:
	var f: Font = UiTheme.mono_font()
	var y: float = size.y * 0.55
	if estimate != null and is_finite(estimate.ci95_half_ms) and estimate.sample_count > 0:
		var a: float = _x(estimate.offset_ms - estimate.ci95_half_ms)
		var b: float = _x(estimate.offset_ms + estimate.ci95_half_ms)
		draw_rect(Rect2(a, y - 30.0, maxf(2.0, b - a), 38.0), Color(Palette.ACCENT_GOLD, 0.14))
	draw_line(Vector2(_x(-RANGE_MS), y), Vector2(_x(RANGE_MS), y), Palette.BORDER, 2.0)
	for ms in [-150, -100, -50, 0, 50, 100, 150]:
		var x: float = _x(float(ms))
		draw_line(Vector2(x, y - 5.0), Vector2(x, y + 5.0), Palette.TEXT_MUTED, 1.0)
		draw_string(f, Vector2(x - 30.0, y + 22.0), ("%+d" % ms) if ms != 0 else "0", HORIZONTAL_ALIGNMENT_CENTER, 60, 12, Palette.TEXT_MUTED)
	var inl: PackedFloat64Array = estimate.inliers if estimate != null else PackedFloat64Array()
	for i in deltas.size():
		var d: float = deltas[i]
		var is_in: bool = inl.has(d)
		var col: Color = Palette.ACCENT_MANIA if is_in else Color(Palette.TEXT_MUTED, 0.6)
		# Puntini sfalsati in verticale per non sovrapporsi.
		draw_circle(Vector2(_x(d), y - 10.0 - float(i % 3) * 7.0), 4.0, col)
	if estimate != null and estimate.sample_count > 0:
		var xm: float = _x(estimate.offset_ms)
		draw_line(Vector2(xm, y - 34.0), Vector2(xm, y + 6.0), Palette.ACCENT_GOLD, 3.0)
