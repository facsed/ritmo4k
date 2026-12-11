## Layout della modalità Tamburo per una skin: data la corsia (rettangolo della barra, tamburo
## compreso a sinistra) restituisce bersaglio, tamburo, barre e le funzioni per note e rulli.
## Le regole e le costanti sono in TaikoSkinSpec (con le fonti).
##
## SPAZIO DI MISURA: la barra è alta 200 pixel SD (TaikoSkinSpec.BAR_HEIGHT), quindi
## pixel playfield = pixel SD × altezza corsia / 200. Le dimensioni in sizes sono in pixel SD
## (SkinElement.logical_size(): @2x dimezzato).
##
## ORDINE DI DISEGNO (z):
##  10 taiko-bar-right (stirata dal bordo del tamburo alla fine della corsia)
##  11 taiko-bar-right-glow (sopra, visibile nel kiai)
##  15 taiko-slider (striscia che scorre sopra la corsia)
##  20 taiko-bar-left (grandezza naturale, in alto a sinistra)
##  21 metà del tamburo (inner = centro, outer = bordo; le metà destra/sinistra specchiate)
##  30 bersaglio: approachcircle + taikobigcircle trasparenti; taiko-glow nel kiai
##  40 stanghette (taiko-barline), 50 rulli, 60 note (base tinta + overlay non tinto)
##  70 esplosioni dei colpi (taiko-hit*), fiori (taiko-flower-group), 80 mascotte, 90 girandola
class_name TaikoLayout
extends RefCounted

var lane: Rect2 = Rect2()
## Pixel del playfield per pixel SD.
var px_per_sd: float = 1.0
var hit_target: Vector2 = Vector2.ZERO
## Diametro (px) di una nota normale e di una grande.
var note_diameter: float = 0.0
var big_note_diameter: float = 0.0
## Elementi statici ordinati per z.
var items: Array[SkinDrawItem] = []

var _spec: SkinSpec
var _sizes: Dictionary = {}


static func compute(spec: SkinSpec, p_lane: Rect2, sizes: Dictionary) -> TaikoLayout:
	var L := TaikoLayout.new()
	L._spec = spec
	L._sizes = sizes
	L.lane = p_lane
	L.px_per_sd = p_lane.size.y / TaikoSkinSpec.BAR_HEIGHT
	L.hit_target = Vector2(p_lane.position.x + TaikoSkinSpec.HIT_TARGET_X * L.px_per_sd, p_lane.get_center().y)
	L.note_diameter = TaikoSkinSpec.NOTE_SIZE * p_lane.size.y
	L.big_note_diameter = L.note_diameter * TaikoSkinSpec.STRONG_SCALE
	L._build_items()
	return L


func has(key: String) -> bool:
	return _sizes.has(key) and (_sizes[key] as Vector2).x > 0.0


func sd_size(key: String) -> Vector2:
	return _sizes.get(key, Vector2.ZERO)


func resolve(keys: Array) -> String:
	for k in keys:
		if has(str(k)):
			return str(k)
	return ""


## Bordo destro del tamburo (inizio della zona in cui scorrono le note).
func drum_right() -> float:
	return lane.position.x + TaikoSkinSpec.DRUM_WIDTH * px_per_sd


# ------------------------------------------------------------------ note (dinamiche)

## Una nota centrata in centre_x: [base, overlay]. La base è tinta Don/Kat (o colore del rullo),
## l'overlay no. overlay_frame lo sceglie il playfield (TaikoLayout.overlay_frame()).
func note_items(centre_x: float, big: bool, kat: bool, roll_head: bool = false) -> Array[SkinDrawItem]:
	var out: Array[SkinDrawItem] = []
	var d: float = big_note_diameter if big else note_diameter
	var centre := Vector2(centre_x, lane.get_center().y)
	var base_key: String = resolve(["taiko_bigcircle", "taiko_hitcircle"] if big else ["taiko_hitcircle"])
	var ov_key: String = resolve(["taiko_bigcircle_overlay", "taiko_hitcircle_overlay"] if big else ["taiko_hitcircle_overlay"])
	var base := _circle("note_base", base_key, centre, d, 60)
	if roll_head:
		base.colour = _spec.taiko.colour_roll_head
	else:
		base.colour = _spec.taiko.colour_kat if kat else _spec.taiko.colour_don
	out.append(base)
	if ov_key != "":
		out.append(_circle("note_overlay", ov_key, centre, d, 61))
	return out


## Corpo e coda di un rullo fra head_x e tail_x. t_colour: 0..1 lungo la sfumatura giallo → rosso.
func roll_items(head_x: float, tail_x: float, big: bool, t_colour: float = 0.0) -> Array[SkinDrawItem]:
	var out: Array[SkinDrawItem] = []
	var d: float = big_note_diameter if big else note_diameter
	var cy: float = lane.get_center().y
	var tint: Color = _spec.taiko.roll_tint(t_colour)
	var x0: float = minf(head_x, tail_x)
	var body := SkinDrawItem.make("roll_body", resolve(["taiko_roll_middle"]),
			Rect2(x0, cy - d * 0.5, absf(tail_x - head_x), d), Vector2(0, 0.5), 50)
	body.colour = tint
	_set_scale(body)
	out.append(body)
	if has("taiko_roll_end"):
		var s: Vector2 = sd_size("taiko_roll_end")
		var w: float = s.x * d / maxf(1.0, s.y)  # "fit" in altezza
		var end := SkinDrawItem.make("roll_end", "taiko_roll_end", Rect2(maxf(head_x, tail_x), cy - d * 0.5, w, d), Vector2(0, 0.5), 50)
		end.colour = tint
		_set_scale(end)
		out.append(end)
	return out


## Tick del rullo (sliderscorepoint) centrato in x, grandezza naturale.
func tick_item(x: float) -> SkinDrawItem:
	var s: Vector2 = sd_size("slider_score_point") * px_per_sd
	var it := SkinDrawItem.make("roll_tick", resolve(["slider_score_point"]),
			SkinDrawItem.anchored_rect(Vector2(x, lane.get_center().y), s, Vector2(0.5, 0.5)), Vector2(0.5, 0.5), 55)
	_set_scale(it)
	return it


## Stanghetta di misura centrata in x: alta 0,88 della corsia, larga quanto l'immagine.
func barline_item(x: float) -> SkinDrawItem:
	var w: float = maxf(1.0, sd_size("taiko_barline").x * px_per_sd)
	var h: float = lane.size.y * TaikoSkinSpec.BARLINE_HEIGHT
	var it := SkinDrawItem.make("barline", resolve(["taiko_barline"]),
			SkinDrawItem.anchored_rect(Vector2(x, lane.get_center().y), Vector2(w, h), Vector2(0.5, 0.5)), Vector2(0.5, 0.5), 40)
	_set_scale(it)
	return it


## Esplosione di un colpo ("taiko_hit300", "taiko_hit300k", ...) sul bersaglio.
func explosion_item(key: String) -> SkinDrawItem:
	var k: String = resolve([key, key.trim_suffix("k")])
	var s: Vector2 = sd_size(k) * px_per_sd
	var it := SkinDrawItem.make("explosion", k, SkinDrawItem.anchored_rect(hit_target, s, Vector2(0.5, 0.5)), Vector2(0.5, 0.5), 70)
	it.visible_when = "event"
	_set_scale(it)
	return it


## Fotogramma dell'overlay delle note (0/1) secondo il riferimento: fermo a 0 sotto 50 di combo,
## alternato ogni battuta da 50, ogni mezza battuta da 150. time_since_timing_ms = tempo dal punto
## di timing rosso, beat_ms = durata della battuta.
static func overlay_frame(combo: int, time_since_timing_ms: float, beat_ms: float) -> int:
	if combo < 50 or beat_ms <= 0.0:
		return 0
	var mult: float = 2.0 if combo >= 150 else 1.0
	var period: float = beat_ms * 2.0 / mult
	return 0 if fposmod(absf(time_since_timing_ms), period) >= beat_ms / mult else 1


# ------------------------------------------------------------------ elementi statici

func _build_items() -> void:
	items.clear()
	var u: float = px_per_sd
	var right_x: float = drum_right()
	var bar_r := Rect2(right_x, lane.position.y, maxf(0.0, lane.end.x - right_x), lane.size.y)
	var br := SkinDrawItem.make("bar_right", resolve(["taiko_bar_right"]), bar_r, Vector2.ZERO, 10)
	_set_scale(br)
	items.append(br)
	if has("taiko_bar_right_glow"):
		var glow := SkinDrawItem.make("bar_right_glow", "taiko_bar_right_glow", bar_r, Vector2.ZERO, 11)
		glow.visible_when = "kiai"
		_set_scale(glow)
		items.append(glow)
	if has("taiko_slider"):
		var ss: Vector2 = sd_size("taiko_slider") * u
		var sl := SkinDrawItem.make("scroller", "taiko_slider", Rect2(lane.position.x, lane.position.y - ss.y, ss.x, ss.y), Vector2(0, 1), 15)
		_set_scale(sl)
		items.append(sl)
	var bl_size: Vector2 = sd_size("taiko_bar_left") * u if has("taiko_bar_left") else Vector2(TaikoSkinSpec.DRUM_WIDTH * u, lane.size.y)
	var bl := SkinDrawItem.make("bar_left", resolve(["taiko_bar_left"]), Rect2(lane.position, bl_size), Vector2.ZERO, 20)
	_set_scale(bl)
	items.append(bl)
	# Metà del tamburo: inner = metà sinistra del centro, outer = metà destra del bordo; le altre
	# due metà sono le stesse immagini specchiate in orizzontale.
	var pos: Dictionary = _spec.taiko.drum_positions()
	for part in ["inner_left", "inner_right", "outer_left", "outer_right"]:
		var key: String = "taiko_drum_inner" if str(part).begins_with("inner") else "taiko_drum_outer"
		var s: Vector2 = sd_size(key) * u
		var p: Vector2 = lane.position + (pos[part] as Vector2) * u
		var it := SkinDrawItem.make("drum_" + str(part), resolve([key]), Rect2(p, s), Vector2.ZERO, 21)
		it.flip_h = part == "inner_right" or part == "outer_left"
		it.visible_when = "pressed"
		_set_scale(it)
		items.append(it)
	# Bersaglio
	if has("approachcircle"):
		var a := _sprite("target_ring", "approachcircle", hit_target, TaikoSkinSpec.APPROACH_SCALE, 30)
		a.colour = Color(1, 1, 1, TaikoSkinSpec.APPROACH_ALPHA)
		items.append(a)
	if has("taiko_bigcircle"):
		var t := _sprite("target_circle", "taiko_bigcircle", hit_target, TaikoSkinSpec.HIT_TARGET_SCALE, 30)
		t.colour = Color(1, 1, 1, TaikoSkinSpec.TARGET_CIRCLE_ALPHA)
		items.append(t)
	if has("taiko_glow"):
		var g := _sprite("kiai_glow", "taiko_glow", hit_target, TaikoSkinSpec.HIT_TARGET_SCALE, 31)
		g.colour = _spec.taiko.colour_glow
		g.visible_when = "kiai"
		items.append(g)
	if has("taiko_flower_group"):
		var fs: Vector2 = sd_size("taiko_flower_group") * u
		var f := SkinDrawItem.make("flower", "taiko_flower_group",
				SkinDrawItem.anchored_rect(Vector2(hit_target.x, lane.position.y), fs, Vector2(0.5, 1.0)), Vector2(0.5, 1.0), 72)
		f.visible_when = "event"
		_set_scale(f)
		items.append(f)
	for p in ["idle", "kiai", "fail", "clear"]:
		var key: String = "pippidon_" + p
		if has(key):
			var ps: Vector2 = sd_size(key) * u
			var pip := SkinDrawItem.make("mascot_" + p, key, SkinDrawItem.anchored_rect(lane.position, ps, Vector2(0, 1)), Vector2(0, 1), 80)
			pip.visible_when = "event"
			_set_scale(pip)
			items.append(pip)
	# Girandola (swell)
	if has("spinner_circle"):
		var sc := _sprite("swell_circle", "spinner_circle", hit_target, TaikoSkinSpec.SPINNER_CIRCLE_SCALE, 90)
		sc.visible_when = "event"
		items.append(sc)
	if has("spinner_approachcircle"):
		var sa := _sprite("swell_approach", "spinner_approachcircle", hit_target, TaikoSkinSpec.SPINNER_APPROACH_SCALE, 91)
		sa.visible_when = "event"
		items.append(sa)
	if has("spinner_warning"):
		var sw := _sprite("swell_warning", "spinner_warning", hit_target, 1.0, 92)
		sw.visible_when = "event"
		items.append(sw)
	items.sort_custom(func(a: SkinDrawItem, b: SkinDrawItem) -> bool: return a.z < b.z)


## Cerchio di nota di diametro d: lo sprite è pensato per 128 unità SD.
func _circle(id: String, key: String, centre: Vector2, d: float, z: int) -> SkinDrawItem:
	var s: Vector2 = sd_size(key) * (d / TaikoSkinSpec.CIRCLE_SPRITE) if key != "" else Vector2(d, d)
	var it := SkinDrawItem.make(id, key, SkinDrawItem.anchored_rect(centre, s, Vector2(0.5, 0.5)), Vector2(0.5, 0.5), z)
	_set_scale(it)
	return it


func _sprite(id: String, key: String, centre: Vector2, scale: float, z: int) -> SkinDrawItem:
	var s: Vector2 = sd_size(key) * px_per_sd * scale
	var it := SkinDrawItem.make(id, key, SkinDrawItem.anchored_rect(centre, s, Vector2(0.5, 0.5)), Vector2(0.5, 0.5), z)
	_set_scale(it)
	return it


func _set_scale(it: SkinDrawItem) -> void:
	var s: Vector2 = sd_size(it.key)
	it.scale = Vector2(it.rect.size.x / s.x, it.rect.size.y / s.y) if s.x > 0.0 and s.y > 0.0 else Vector2.ONE
	if it.flip_h:
		it.scale.x = -it.scale.x
	if it.flip_v:
		it.scale.y = -it.scale.y
