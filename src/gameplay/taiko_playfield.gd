## Campo di gioco del Tamburo (corsia orizzontale, note da destra verso il recettore a sinistra).
## Interfaccia CONGELATA (stessi campi di ManiaPlayfield), proprietario: Agent B. Stub minimo.
class_name TaikoPlayfield
extends Control

var beatmap: BeatmapData
var skin: SkinConfig
var scroll_multiplier: float = 1.0
var time_ms: float = 0.0
var states: PackedByteArray = PackedByteArray()
var preview_mode: bool = false
## "4:3" | "16:9" | "full"
var aspect_lock: String = "16:9"
var visual_mods: Array[int] = []


func set_beatmap(b: BeatmapData) -> void:
	beatmap = b
	queue_redraw()


func set_time(ms: float) -> void:
	time_ms = ms
	queue_redraw()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Palette.SURFACE_CARD)
	if beatmap == null:
		return
	var cy: float = size.y * 0.5
	var rx: float = 80.0
	draw_circle(Vector2(rx, cy), 30, Palette.SURFACE_ELEVATED)
	var px_per_ms: float = 0.4 * scroll_multiplier
	for o in beatmap.hit_objects:
		var x: float = rx + (o.time_ms - time_ms) * px_per_ms
		if x > size.x + 60:
			break
		if x < -60:
			continue
		var c: Color = Palette.ACCENT_KAT if o.is_kat else Palette.ACCENT_DON
		draw_circle(Vector2(x, cy), 34 if o.is_big else 22, c)
