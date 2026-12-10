## Router dell'input: multitouch raw (InputEventScreenTouch) + tastiera, mappa dito -> corsia,
## timestamp preso all'istante dell'evento. Niente Button nel gameplay.
## Interfaccia CONGELATA, proprietario: Agent B. Stub dell'Orchestrator.
class_name TouchInputRouter
extends Node

## time_ms = tempo della canzone (dal SongClock) al momento dell'evento.
signal lane_pressed(lane: int, time_ms: float)
signal lane_released(lane: int, time_ms: float)

## Zone di tocco 4K (Rect2 in coordinate del viewport), una per colonna, secondo le
## impostazioni (layout, hitbox, larghezza colonne, margine, spostamento). Usata anche
## dall'editor del layout touch nelle Impostazioni (Agent C) per disegnare l'anteprima.
static func compute_mania_zones(viewport_size: Vector2) -> Array[Rect2]:
	var zones: Array[Rect2] = []
	var w: float = viewport_size.x / 4.0
	for c in 4:
		zones.append(Rect2(c * w, 0, w, viewport_size.y))
	return zones


## Zone del Tamburo. Ogni voce: { "lane": TaikoRuleset.Lane, "rect": Rect2 } per i layout a fasce,
## oppure { "lane", "center": Vector2, "inner": float, "outer": float, "side": -1|1 } per "DRUM".
static func compute_taiko_zones(viewport_size: Vector2) -> Array[Dictionary]:
	var zones: Array[Dictionary] = []
	var w: float = viewport_size.x / 4.0
	var h: float = viewport_size.y * 0.5
	var lanes: Array[int] = [TaikoRuleset.Lane.KAT_LEFT, TaikoRuleset.Lane.DON_LEFT, TaikoRuleset.Lane.DON_RIGHT, TaikoRuleset.Lane.KAT_RIGHT]
	for i in 4:
		zones.append({"lane": lanes[i], "rect": Rect2(i * w, viewport_size.y - h, w, h)})
	return zones
