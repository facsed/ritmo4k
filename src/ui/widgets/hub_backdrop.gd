## Ritaglio statico ancorato alla luna. Nessun aggiornamento per frame.
class_name HubBackdrop
extends Control

const MOON: Texture2D = preload("res://assets/resonance/moon.png")


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _draw() -> void:
	if size.x <= 0 or size.y <= 0:
		return
	var source := MOON.get_size()
	var visible_size := size / maxf(size.x / source.x, size.y / source.y)
	# Conservare il cielo sugli ultrawide e i pilastri sul tablet.
	var origin := (source - visible_size) * Vector2(0.65, 0.18)
	draw_texture_rect_region(MOON, Rect2(Vector2.ZERO, size), Rect2(origin, visible_size))
