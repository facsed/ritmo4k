## Disegno delle zone touch durante la partita: il bordo superiore della hitbox estesa delle
## colonne. Mostrato su dispositivi touch o col mouse come dito.
class_name TouchOverlay
extends Control

var mania_zones: Array[Rect2] = []


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _draw() -> void:
	for z in mania_zones:
		draw_line(z.position, Vector2(z.end.x, z.position.y), Color(Palette.ACCENT_MANIA, 0.25), 1.0)
