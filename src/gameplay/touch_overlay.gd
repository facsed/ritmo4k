## Disegno delle zone touch durante la partita (feedback visivo immediato sul tocco):
## Tamburo a fasce (bordo blu / centro rosso), tamburo tattile (cerchio e corona) oppure,
## nel 4K, il bordo superiore della hitbox estesa. Mostrato su dispositivi touch o col mouse come dito.
class_name TouchOverlay
extends Control

var is_taiko: bool = false
var mania_zones: Array[Rect2] = []
var taiko_zones: Array[Dictionary] = []
## Corsie premute (aggiornate dal gameplay).
var pressed: Array[bool] = [false, false, false, false]

var _font: Font


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_font = get_theme_default_font()


func _lane_colour(lane: int) -> Color:
	return Palette.ACCENT_KAT if TaikoRuleset.lane_is_kat(lane) else Palette.ACCENT_DON


func _is_down(lane: int) -> bool:
	return lane >= 0 and lane < pressed.size() and pressed[lane]


func _draw() -> void:
	if not is_taiko:
		for i in mania_zones.size():
			var z: Rect2 = mania_zones[i]
			draw_line(z.position, Vector2(z.end.x, z.position.y), Color(Palette.ACCENT_MANIA, 0.25), 1.0)
		return
	if taiko_zones.is_empty():
		return
	if taiko_zones[0].has("rect"):
		for z in taiko_zones:
			var r: Rect2 = z["rect"]
			var lane: int = z["lane"]
			var c: Color = _lane_colour(lane)
			draw_rect(r, Color(c, 0.32 if _is_down(lane) else 0.10))
			draw_rect(r.grow(-2.0), Color(c, 0.45), false, 2.0)
			if _font != null:
				var label: String = "bordo" if TaikoRuleset.lane_is_kat(lane) else "centro"
				draw_string(_font, Vector2(r.position.x, r.end.y - 18.0), label, HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 20, Color(c, 0.8))
		return
	# tamburo tattile: le voci condividono centro e raggi
	var center: Vector2 = taiko_zones[0]["center"]
	for z in taiko_zones:
		var lane2: int = z["lane"]
		var inner: float = z["inner"]
		var outer: float = float(z["outer"])
		if outer > 1.0e6:
			outer = inner * 2.0  # "tutto lo schermo è bordo": disegniamo solo una corona indicativa
		var side: int = z["side"]
		var a0: float = PI * 0.5 if side < 0 else -PI * 0.5
		var c2: Color = _lane_colour(lane2)
		var alpha: float = 0.38 if _is_down(lane2) else 0.14
		if inner <= 0.0:
			# mezzo disco: un arco spesso quanto il raggio
			draw_arc(center, outer * 0.5, a0, a0 + PI, 32, Color(c2, alpha), outer)
		else:
			var mid: float = (inner + outer) * 0.5
			draw_arc(center, mid, a0, a0 + PI, 48, Color(c2, alpha), outer - inner)
	var r_in: float = taiko_zones[0]["outer"]
	draw_arc(center, r_in, 0.0, TAU, 64, Color(Palette.TEXT_PRIMARY, 0.5), 2.0)
	draw_line(center + Vector2(0, -size.y), center, Color(Palette.TEXT_PRIMARY, 0.3), 1.0)
