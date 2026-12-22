## Geometria delle zone di tocco (logica pura, niente Settings: i valori arrivano come parametri).
## La usano TouchInputRouter (in partita) e,
## tramite TouchInputRouter.compute_mania_zones, l'editor del layout touch nelle Impostazioni.
## Tutte le coordinate sono nello spazio del viewport; "safe" è l'area sicura (senza notch,
## fori della fotocamera e barre dei gesti) già convertita in coordinate del viewport.
class_name TouchLayout
extends RefCounted

## Larghezza minima di una zona, in frazione dello schermo: sotto, un dito non la trova più.
const MIN_ZONE := 0.1
const DEFAULT_SPLITS: Array[float] = [0.25, 0.5, 0.75]


## Zone 4K: lo schermo intero tagliato in quattro fasce verticali, da sinistra a destra.
## Non seguono la skin né il campo: le dita hanno tutto lo spazio che c'è, bordi compresi
## (nei bordi con notch o barre non si gioca, ma un tocco lì non deve andare perso).
## - splits: i tre confini in frazione della larghezza (vedi clean_splits).
## - top: frazione dell'altezza, dall'alto, che non reagisce (0 = tutto lo schermo).
static func mania_zones(screen: Rect2, splits: Array[float], top: float = 0.0) -> Array[Rect2]:
	var zones: Array[Rect2] = []
	if screen.size.x <= 0.0 or screen.size.y <= 0.0:
		return zones
	var clean: Array[float] = clean_splits(splits)
	var y: float = screen.position.y + screen.size.y * clampf(top, 0.0, 0.9)
	var left: float = screen.position.x
	for i in clean.size() + 1:
		var right: float = screen.end.x if i == clean.size() else screen.position.x + clean[i] * screen.size.x
		zones.append(Rect2(left, y, right - left, screen.end.y - y))
		left = right
	return zones


## Confini validi: in ordine e con almeno MIN_ZONE per zona, qualunque cosa ci sia nel profilo.
static func clean_splits(splits: Array[float]) -> Array[float]:
	var out: Array[float] = []
	var previous: float = 0.0
	for i in DEFAULT_SPLITS.size():
		var v: float = splits[i] if i < splits.size() and is_finite(splits[i]) else DEFAULT_SPLITS[i]
		v = clampf(v, previous + MIN_ZONE, 1.0 - MIN_ZONE * (DEFAULT_SPLITS.size() - i))
		out.append(v)
		previous = v
	return out


## Sposta un confine fermandosi prima dei vicini. Con mirrored i due esterni si muovono a
## specchio e il centrale resta a metà schermo.
static func move_split(splits: Array[float], index: int, value: float, mirrored: bool) -> Array[float]:
	var out: Array[float] = clean_splits(splits)
	if mirrored:
		var side: float = out[0]
		if index == 0:
			side = value
		elif index == 2:
			side = 1.0 - value
		side = clampf(side, MIN_ZONE, 0.5 - MIN_ZONE)
		return [side, 0.5, 1.0 - side]
	var low: float = (out[index - 1] if index > 0 else 0.0) + MIN_ZONE
	var high: float = (out[index + 1] if index < out.size() - 1 else 1.0) - MIN_ZONE
	out[index] = clampf(value, low, high)
	return out


## Rende simmetrici i confini tenendo la media delle due zone esterne.
static func mirror_splits(splits: Array[float]) -> Array[float]:
	var clean: Array[float] = clean_splits(splits)
	return move_split(clean, 0, (clean[0] + 1.0 - clean[2]) * 0.5, true)


## Zona sotto il punto p (-1 solo sopra la fascia sensibile). Confronta i confini uno dopo l'altro
## invece di usare has_point: niente fessure tra zone vicine e niente colpi persi sul bordo.
static func mania_lane_at(zones: Array[Rect2], p: Vector2) -> int:
	if zones.is_empty() or p.y < zones[0].position.y:
		return -1
	for i in zones.size() - 1:
		if p.x < zones[i].end.x:
			return i
	return zones.size() - 1


## Converte l'area sicura dello schermo (pixel fisici, DisplayServer.get_display_safe_area())
## nello spazio del viewport, conoscendo posizione e dimensione della finestra.
## insets_px (sx, su, dx, giù in px del viewport) simula un notch per le prove su PC.
static func safe_rect_in_viewport(viewport_size: Vector2, screen_safe: Rect2i, window_pos: Vector2i,
		window_size: Vector2i, insets_px: Vector4 = Vector4.ZERO) -> Rect2:
	var full := Rect2(Vector2.ZERO, viewport_size)
	var r: Rect2 = full
	if screen_safe.size.x > 0 and screen_safe.size.y > 0 and window_size.x > 0 and window_size.y > 0:
		var scale := Vector2(viewport_size.x / window_size.x, viewport_size.y / window_size.y)
		var local := Rect2(Vector2(screen_safe.position - window_pos) * scale, Vector2(screen_safe.size) * scale)
		r = full.intersection(local)
		if r.size.x <= 0.0 or r.size.y <= 0.0:
			r = full
	r = Rect2(r.position + Vector2(insets_px.x, insets_px.y),
			r.size - Vector2(insets_px.x + insets_px.z, insets_px.y + insets_px.w))
	if r.size.x <= 1.0 or r.size.y <= 1.0:
		return full
	return r
