## Geometria delle zone di tocco (logica pura, niente Settings: i valori arrivano come parametri).
## La usano TouchInputRouter (in partita), i playfield (colonne allineate alle zone) e,
## tramite TouchInputRouter.compute_*_zones, l'editor del layout touch nelle Impostazioni.
## Tutte le coordinate sono nello spazio del viewport; "safe" è l'area sicura (senza notch,
## fori della fotocamera e barre dei gesti) già convertita in coordinate del viewport.
class_name TouchLayout
extends RefCounted

## Larghezza base di una colonna 4K in orizzontale, in frazione dell'altezza sicura.
const MANIA_LANDSCAPE_COLUMN := 0.17
## Raggio di riferimento del tamburo tattile, in frazione dell'altezza della fascia touch.
const DRUM_REFERENCE := 1.25

## Ordine delle 4 fasce del Tamburo da sinistra a destra (valori di TaikoRuleset.Lane:
## 0 = bordo sx, 1 = centro sx, 2 = centro dx, 3 = bordo dx).
const TAIKO_PRESETS: Dictionary = {
	"KDDK": [0, 1, 2, 3],
	"DDKK": [1, 2, 0, 3],
	"KKDD": [0, 3, 1, 2],
}


## Zone 4K: un Rect2 per colonna, da sinistra a destra.
## - layout "landscape": colonne larghe MANIA_LANDSCAPE_COLUMN × altezza; "portrait": tutta la larghezza.
## - column_width: moltiplicatore della larghezza (le colonne restano sempre dentro l'area sicura).
## - bottom_margin: frazione dell'altezza lasciata libera sotto la linea dei tasti.
## - offset_x: spostamento orizzontale dello stage in frazione della larghezza (-0,5..0,5).
## - hitbox_height: frazione della corsia sensibile al tocco, misurata dal basso (le dita,
##   specialmente gli anulari, tendono a toccare più in alto dei tasti: la zona si estende in su).
##   Anche la fascia del margine inferiore conta come zona della colonna.
static func mania_zones(safe: Rect2, layout: String, hitbox_height: float, column_width: float,
		bottom_margin: float, offset_x: float, keys: int = 4) -> Array[Rect2]:
	var zones: Array[Rect2] = []
	if keys <= 0 or safe.size.x <= 0.0 or safe.size.y <= 0.0:
		return zones
	var base: float
	if layout == "portrait":
		base = safe.size.x / keys
	else:
		base = minf(safe.size.y * MANIA_LANDSCAPE_COLUMN, safe.size.x / keys)
	var w: float = minf(base * maxf(0.1, column_width), safe.size.x / keys)
	var stage_w: float = w * keys
	var x0: float = safe.position.x + (safe.size.x - stage_w) * 0.5 + offset_x * safe.size.x
	x0 = clampf(x0, safe.position.x, safe.end.x - stage_w)
	var lane_bottom: float = mania_lane_bottom(safe, bottom_margin)
	var lane_h: float = lane_bottom - safe.position.y
	var top: float = lane_bottom - lane_h * clampf(hitbox_height, 0.05, 1.0)
	for c in keys:
		zones.append(Rect2(x0 + c * w, top, w, safe.end.y - top))
	return zones


## Fondo della corsia 4K (dove finisce la zona dei tasti), tenendo conto del margine inferiore.
static func mania_lane_bottom(safe: Rect2, bottom_margin: float) -> float:
	return safe.end.y - clampf(bottom_margin, 0.0, 0.5) * safe.size.y


## Zone del Tamburo.
## Layout a fasce ("KDDK", "DDKK", "KKDD"): 4 fasce affiancate nella parte bassa, alta
## zone_height × altezza sicura. Ogni voce: { "lane": int, "rect": Rect2 }.
## Layout "DRUM" (tamburo tattile): cerchio interno diviso sx/dx = centro, corona sx/dx = bordo.
## Ogni voce: { "lane", "center": Vector2, "inner": float, "outer": float, "side": -1|1 }
## dove inner..outer è l'intervallo di distanza dal centro che appartiene alla voce.
## rim_whole_screen: tutto ciò che sta fuori dal cerchio interno è bordo.
static func taiko_zones(safe: Rect2, layout: String, zone_height: float, inner_radius: float,
		outer_radius: float, rim_whole_screen: bool) -> Array[Dictionary]:
	var zones: Array[Dictionary] = []
	var zone_h: float = safe.size.y * clampf(zone_height, 0.1, 1.0)
	if layout == "DRUM":
		var g: Dictionary = drum_geometry(safe, zone_height, inner_radius, outer_radius)
		var c: Vector2 = g["center"]
		var r_in: float = g["inner"]
		var r_out: float = 1.0e9 if rim_whole_screen else float(g["outer"])
		zones.append({"lane": 1, "center": c, "inner": 0.0, "outer": r_in, "side": -1})
		zones.append({"lane": 2, "center": c, "inner": 0.0, "outer": r_in, "side": 1})
		zones.append({"lane": 0, "center": c, "inner": r_in, "outer": r_out, "side": -1})
		zones.append({"lane": 3, "center": c, "inner": r_in, "outer": r_out, "side": 1})
		return zones
	var order: Array = TAIKO_PRESETS.get(layout, TAIKO_PRESETS["KDDK"])
	var w: float = safe.size.x / 4.0
	for i in 4:
		zones.append({"lane": int(order[i]), "rect": Rect2(safe.position.x + i * w, safe.end.y - zone_h, w, zone_h)})
	return zones


## Centro e raggi (in px) del tamburo tattile.
static func drum_geometry(safe: Rect2, zone_height: float, inner_radius: float, outer_radius: float) -> Dictionary:
	var zone_h: float = safe.size.y * clampf(zone_height, 0.1, 1.0)
	var r_ref: float = minf(zone_h * DRUM_REFERENCE, safe.size.x * 0.5)
	var center := Vector2(safe.get_center().x, safe.end.y - zone_h * 0.05)
	var r_in: float = r_ref * clampf(inner_radius, 0.05, 1.0)
	var r_out: float = maxf(r_in + 1.0, r_ref * clampf(outer_radius, 0.05, 2.0))
	return {"center": center, "inner": r_in, "outer": r_out}


## Colonna 4K sotto il punto p (-1 se fuori da tutte le zone).
static func mania_lane_at(zones: Array[Rect2], p: Vector2) -> int:
	for i in zones.size():
		if zones[i].has_point(p):
			return i
	return -1


## Corsia del Tamburo (TaikoRuleset.Lane) sotto il punto p (-1 se nessuna).
static func taiko_lane_at(zones: Array[Dictionary], p: Vector2) -> int:
	for z in zones:
		if z.has("rect"):
			if (z["rect"] as Rect2).has_point(p):
				return int(z["lane"])
		else:
			var c: Vector2 = z["center"]
			var side: int = -1 if p.x < c.x else 1
			if side != int(z["side"]):
				continue
			var d: float = p.distance_to(c)
			if d >= float(z["inner"]) and d < float(z["outer"]):
				return int(z["lane"])
	return -1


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
