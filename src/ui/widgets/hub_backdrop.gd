## Fondale animato dell'hub, tutto procedurale (niente immagini): a destra quattro corsie
## con note che scendono verso una linea di giudizio, in basso a sinistra un tamburo
## stilizzato (centro rosso, bordo blu) che pulsa a 120 BPM. Molto tenue: non disturba i pulsanti.
class_name HubBackdrop
extends Control

const BPM := 120.0

var _t: float = 0.0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(delta: float) -> void:
	_t += delta
	queue_redraw()


func _draw() -> void:
	var beat: float = 60.0 / BPM
	var phase: float = fmod(_t, beat) / beat
	var pulse: float = exp(-phase * 6.0)
	# Bagliore diagonale di fondo.
	draw_circle(Vector2(size.x * 0.85, size.y * 0.1), size.y * 0.9, Color(Palette.ACCENT_MANIA, 0.025))
	draw_circle(Vector2(size.x * 0.05, size.y * 1.05), size.y * 0.7, Color(Palette.ACCENT_DON, 0.03))

	# Corsie 4K a destra.
	var lane_w: float = 46.0
	var x0: float = size.x - lane_w * 4 - 40.0
	var line_y: float = size.y * 0.86
	for c in 4:
		var x: float = x0 + c * lane_w
		draw_rect(Rect2(x, 0, lane_w - 4, size.y), Color(Palette.SURFACE_CARD, 0.35))
	var speed: float = size.y * 0.55  # px al secondo
	for i in 16:
		# Schema fisso e pseudo-casuale delle note (colonna e istante), ripetuto in loop.
		var col: int = (i * 7 + i / 3) % 4
		var t_hit: float = i * beat * 0.5
		var period: float = 16 * beat * 0.5
		var dt: float = fposmod(t_hit - _t, period)
		var y: float = line_y - dt * speed
		if y < -20:
			continue
		var c2: Color = Palette.ACCENT_MANIA if col == 0 or col == 3 else Palette.TEXT_PRIMARY
		draw_rect(Rect2(x0 + col * lane_w + 4, y - 10, lane_w - 12, 10), Color(c2, 0.22))
	draw_line(Vector2(x0, line_y), Vector2(x0 + lane_w * 4 - 4, line_y), Color(Palette.ACCENT_MANIA, 0.25 + 0.3 * pulse), 2.0)

	# Tamburo in basso a sinistra.
	var center := Vector2(size.x * 0.1, size.y * 0.92)
	var r: float = size.y * 0.22
	draw_circle(center, r * (1.0 + 0.03 * pulse), Color(Palette.ACCENT_KAT, 0.10))
	draw_arc(center, r, 0, TAU, 96, Color(Palette.ACCENT_KAT, 0.25), 3.0, true)
	draw_circle(center, r * 0.62, Color(Palette.ACCENT_DON, 0.10 + 0.08 * pulse))
	draw_arc(center, r * 0.62, 0, TAU, 72, Color(Palette.ACCENT_DON, 0.3), 2.0, true)
