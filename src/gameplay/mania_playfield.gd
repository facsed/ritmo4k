## Campo di gioco 4K, disegnato dentro il proprio rettangolo (Control).
## Usato sia in partita sia, in sola lettura, nell'anteprima del Song Select (preview_mode).
## Interfaccia CONGELATA, proprietario: Agent B. Stub minimo dell'Orchestrator.
class_name ManiaPlayfield
extends Control

var beatmap: BeatmapData
var skin: SkinConfig
## Velocità 1..40 (tempo a schermo = 13720 × (hit_position/480) / scroll_speed ms).
var scroll_speed: float = 20.0
## Tempo della canzone in ms (scala mappa), già con l'offset visivo applicato dal chiamante.
var time_ms: float = 0.0
## Stati degli oggetti (Ruleset.ObjectState); vuoto = tutti in attesa (anteprima).
var states: PackedByteArray = PackedByteArray()
## Sola lettura: niente tasti illuminati, niente effetti di giudizio.
var preview_mode: bool = false
## Colonne premute (illuminazione), aggiornate dal gameplay.
var pressed: Array[bool] = [false, false, false, false]
## Mod visive attive (ModId.Id): HIDDEN, FADE_IN, FLASHLIGHT, CONSTANT_SPEED.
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
	var w: float = size.x / 4.0
	var line_y: float = size.y * 0.85
	var visible_ms: float = 13720.0 * (402.0 / 480.0) / maxf(1.0, scroll_speed)
	for o in beatmap.hit_objects:
		if o.time_ms > time_ms + visible_ms:
			break
		var y: float = line_y - (o.time_ms - time_ms) / visible_ms * line_y
		if y > size.y + 50:
			continue
		draw_rect(Rect2(o.column * w + 2, y - 12, w - 4, 12), Palette.ACCENT_MANIA)
	draw_line(Vector2(0, line_y), Vector2(size.x, line_y), Palette.TEXT_PRIMARY, 2)
