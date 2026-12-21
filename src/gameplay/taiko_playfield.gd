## Campo di gioco del Tamburo: corsia orizzontale, le note arrivano da destra verso il bersaglio
## a sinistra, accanto al tamburo. Interfaccia pubblica CONGELATA (beatmap, skin, set_beatmap,
## set_time, preview_mode, states, pressed, on_judged, ...): aggiunte solo compatibili.
##
## Spazio di riferimento 800×600 (come la specifica): il bersaglio sta a ~165 unità dal bordo
## sinistro e ogni oggetto ha la propria velocità fissa = 175 × SliderMultiplier × SV / beat
## (ScrollMapper.taiko_velocity) × moltiplicatore utente. "aspect_lock" decide quante unità
## stanno nella larghezza: "4:3" = 800, "16:9" ≈ 1067, "full" = la scala viene dall'altezza.
##
## DUE MODI DI DISEGNO (come ManiaPlayfield):
## - skin importata: TaikoLayout (barre, tamburo specchiato, bersaglio, note con base TINTA e
##   overlay NON tinto e animato in base alla combo, rulli con testa/corpo/coda/tick, girandola,
##   esplosioni) disegnata con draw_texture_rect_region sulle pagine dell'atlas;
## - skin integrata: cerchi, anelli e capsule SDF (SdfBatch, una draw call), tamburo vettoriale,
##   effetti additivi e scintille.
## STRATI: questo nodo (corsia, barline, note con texture, barra sinistra e tamburo della skin),
## _shapes (forme SDF), _fx (additivo: esplosioni, bagliori, scintille), _top (copertura, barra e
## tamburo procedurali, scritte). Finestra attiva con ricerca binaria sui tempi: niente cursori.
class_name TaikoPlayfield
extends Control

var beatmap: BeatmapData
var skin: SkinConfig
var rate := 1.0
var scroll_multiplier: float = 1.0


func _scroll_scale() -> float:
	return maxf(0.05, scroll_multiplier) / maxf(0.05, rate)


## Spostamento dell'effetto rispetto al bersaglio: dove stava la nota quando è stata colpita.
## offset_real è HitEvent.offset_ms, già diviso per il rate: per tornare ai ms di mappa della
## posizione si rimoltiplica per il rate. scroll_scale contiene già 1/rate.
static func effect_dx(offset_real: float, play_rate: float, velocity: float, scroll_scale: float) -> float:
	return -offset_real * play_rate * velocity * scroll_scale

var time_ms: float = 0.0
var states: PackedByteArray = PackedByteArray()
var preview_mode: bool = false
## Anteprima con effetti (autoplay del Song Select): recettori, lampi, combo e giudizi visibili
## anche in preview_mode. I comandi restano in sola lettura.
var preview_effects: bool = false
## Autoplay dell'anteprima: se presente, gli stati degli oggetti si leggono da lui.
var autoplay: PreviewAutoplayController = null
## "4:3" | "16:9" | "full"
var aspect_lock: String = "16:9"
var visual_mods: Array[int] = []

# --- campi aggiuntivi (non nel contratto) ---
## Corsie premute (TaikoRuleset.Lane: bordo sx, centro sx, centro dx, bordo dx) per il tamburo.
var pressed: Array[bool] = [false, false, false, false]
## true: gli effetti di colpo restano centrati sul bersaglio (lettura pulita negli stream);
## false: compaiono dove si trovava davvero la nota al momento del colpo.
var snap_hit_effects: bool = true
var combo: int = 0
var particles_enabled: bool = true

const RECEPTOR_X := 165.0     # unità dal bordo sinistro (skin integrata)
const LANE_H := 130.0         # altezza della corsia in unità
const AREA_H := 200.0         # altezza di riferimento del controllo in modalità "full"
const SMALL_R := 0.29         # raggio nota piccola / LANE_H (skin integrata)
const BIG_R := 0.43
const EFFECTS := 6            # effetti di colpo contemporanei (pool circolare)
const EFFECT_USEC := 260000
const LANE_FLASH_USEC := 120000
const SWELL_COLOUR := Color("#2DD4BF")

var _vel := PackedFloat32Array()        # velocità di ogni oggetto (unità/ms, senza moltiplicatore)
var _starts := PackedFloat64Array()     # tempi d'inizio (crescenti)
var _end_max := PackedFloat64Array()    # massimo progressivo delle fini (finestra attiva)
var _bar_t := PackedFloat64Array()
var _bar_v := PackedFloat32Array()
var _beats: BeatTracker = BeatTracker.new()
var _v_min: float = 0.2
var _constant: bool = false

# geometria del frame
var _k: float = 1.0
var _rx: float = 0.0
var _cy: float = 0.0
var _lane_h: float = 0.0
var _lane_end: float = 0.0
var _r_small: float = 20.0
var _r_big: float = 30.0
var _panel_w: float = 0.0

# skin importata
var _skinned: bool = false
var _T: TaikoLayout = null
var _geom_skin: SkinConfig = null
var _geom_size := Vector2.ZERO
var _geom_aspect: String = ""
var _pages: Array[Texture2D] = []
var _item_el: Array[SkinElement] = []
var _drum_lane := PackedInt32Array()     # per ogni elemento del layout: corsia del tamburo o -1
var _el_hit: SkinElement
var _el_hit_ov: SkinElement
var _el_big: SkinElement
var _el_big_ov: SkinElement
var _el_roll_mid: SkinElement
var _el_roll_end: SkinElement
var _el_tick: SkinElement
var _el_barline: SkinElement
var _el_warning: SkinElement
var _el_spin_circle: SkinElement
var _el_spin_approach: SkinElement
var _sz_hit := Vector2.ZERO
var _sz_hit_ov := Vector2.ZERO
var _sz_big := Vector2.ZERO
var _sz_big_ov := Vector2.ZERO
var _sz_tick := Vector2.ZERO
var _sz_warning := Vector2.ZERO
var _sz_spin_circle := Vector2.ZERO
var _sz_spin_approach := Vector2.ZERO
var _barline_w: float = 2.0
var _roll_end_ratio: float = 0.5
var _explosion_el: Array[SkinElement] = []     # [0, 100, 300, 0k, 100k, 300k]
var _explosion_sz: Array[Vector2] = []
var _colour_don := Color.WHITE
var _colour_kat := Color.WHITE
var _colour_roll_head := Color.WHITE

# tamburo procedurale: posizione ricalcolata quando cambia la dimensione
var _drum_size := Vector2.ZERO
var _drum_center := Vector2.ZERO
var _drum_r: float = 0.0

# effetti
var _fx_usec := PackedInt64Array()
var _fx_j := PackedInt32Array()
var _fx_big := PackedByteArray()
var _fx_kiai := PackedByteArray()
var _fx_x := PackedFloat32Array()   # scostamento dal bersaglio in unità (0 se snap)
var _fx_next: int = 0
var _lane_flash := PackedInt64Array([0, 0, 0, 0])
var _swell_idx: int = -1
var _swell_hits: int = 0
var _swell_text: String = ""
var _swell_shown: int = -1
var _swell_active: int = -1
var _particles := ParticlePool.new(128, 4321)
var _last_usec: int = 0
var _warm_frames: int = 0
var _font: Font
var _quad := PackedVector2Array([Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO])
var _quad_col := PackedColorArray([Color.WHITE, Color.WHITE, Color.WHITE, Color.WHITE])

var _shapes: SdfBatch
var _fx: Node2D
var _top: Node2D


func _ready() -> void:
	# giudizi e contatore della girandola: font dei numeri di gioco (MSDF, cifre tabulari)
	_font = GameTypography.get_combo_font()
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_fx_usec.resize(EFFECTS)
	_fx_j.resize(EFFECTS)
	_fx_big.resize(EFFECTS)
	_fx_kiai.resize(EFFECTS)
	_fx_x.resize(EFFECTS)
	_ensure_layers()


func _ensure_layers() -> void:
	if _shapes != null:
		return
	_shapes = SdfBatch.new(256)
	_shapes.name = "Forme"
	add_child(_shapes)
	_fx = Node2D.new()
	_fx.name = "Effetti"
	var add_mat := CanvasItemMaterial.new()
	add_mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	_fx.material = add_mat
	_fx.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_fx.draw.connect(_draw_fx)
	add_child(_fx)
	_top = Node2D.new()
	_top.name = "Sopra"
	_top.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_top.draw.connect(_draw_top)
	add_child(_top)


func set_beatmap(b: BeatmapData) -> void:
	beatmap = b
	_rebuild()
	queue_redraw()


func set_time(ms: float) -> void:
	time_ms = ms
	queue_redraw()


## Bagliore sul tamburo per un colpo sulla corsia lane (anche a vuoto).
func flash_lane(lane: int) -> void:
	if lane >= 0 and lane < 4:
		_lane_flash[lane] = Time.get_ticks_usec()


## Effetto di colpo e giudizio; conta i colpi della girandola.
func on_judged(e: HitEvent) -> void:
	if _quiet() or beatmap == null:
		return
	if e.object_index >= 0 and e.object_index < beatmap.hit_objects.size():
		var o: HitObjectData = beatmap.hit_objects[e.object_index]
		if o.kind == HitObjectData.Kind.SWELL and e.judgement == Judgement.Type.TICK_HIT:
			if _swell_idx != e.object_index:
				_swell_idx = e.object_index
				_swell_hits = 0
			_swell_hits += 1
	if not Judgement.is_basic(e.judgement):
		return
	var i: int = _fx_next
	_fx_next = (_fx_next + 1) % EFFECTS
	_fx_usec[i] = Time.get_ticks_usec()
	_fx_j[i] = e.judgement
	var big: bool = false
	var dx: float = 0.0
	if e.object_index >= 0 and e.object_index < beatmap.hit_objects.size():
		big = beatmap.hit_objects[e.object_index].is_big
		if not snap_hit_effects and e.has_offset() and e.object_index < _vel.size():
			# dove si trovava la nota: in anticipo era ancora a destra del bersaglio
			dx = effect_dx(e.offset_ms, rate, _vel[e.object_index], _scroll_scale())
	_fx_big[i] = 1 if big else 0
	_fx_kiai[i] = 1 if _beats.is_kiai(time_ms) else 0
	_fx_x[i] = dx
	if particles_enabled and not _skinned and e.judgement != Judgement.Type.MISS:
		var kat: bool = e.lane == TaikoRuleset.Lane.KAT_LEFT or e.lane == TaikoRuleset.Lane.KAT_RIGHT
		var col: Color = (Palette.ACCENT_KAT if kat else Palette.ACCENT_DON).lerp(Color.WHITE, 0.3)
		if e.judgement == Judgement.Type.GREAT or e.judgement == Judgement.Type.PERFECT:
			col = Palette.ACCENT_GOLD.lerp(Color.WHITE, 0.2)
		var origin := Vector2(_rx + dx * _k, _cy)
		_particles.emit(16 if big else 10, origin, 0.0, TAU, _lane_h * 2.2, 380.0, maxf(4.0, _lane_h * 0.05), col)


## Sola lettura senza effetti (anteprima statica).
func _quiet() -> bool:
	return preview_mode and not preview_effects


func reset_effects() -> void:
	_fx_usec.fill(0)
	_lane_flash.fill(0)
	_swell_idx = -1
	_swell_hits = 0
	_particles.clear()


## Vedi ManiaPlayfield.warm_up(): forme e materiale additivo disegnati invisibili per qualche frame.
func warm_up() -> void:
	_warm_frames = 3
	queue_redraw()


# ------------------------------------------------------------------ preparazione

func _skin() -> SkinConfig:
	if skin == null:
		skin = SkinLoader.builtin()
	return skin


func _rebuild() -> void:
	_vel.resize(0)
	_starts.resize(0)
	_end_max.resize(0)
	_bar_t.resize(0)
	_bar_v.resize(0)
	_beats = BeatTracker.from_beatmap(beatmap)
	if beatmap == null:
		return
	_constant = ModId.Id.CONSTANT_SPEED in visual_mods
	var n: int = beatmap.hit_objects.size()
	_vel.resize(n)
	_starts.resize(n)
	var ends := PackedFloat64Array()
	ends.resize(n)
	_v_min = INF
	for i in n:
		var o: HitObjectData = beatmap.hit_objects[i]
		_vel[i] = ScrollMapper.taiko_velocity(beatmap, o.time_ms, 1.0, _constant)
		_v_min = minf(_v_min, _vel[i])
		_starts[i] = o.time_ms
		ends[i] = maxf(o.time_ms, o.end_time_ms)
	_end_max = PlayfieldMath.prefix_max(ends)
	_bar_t = ScrollMapper.barline_times(beatmap, beatmap.last_object_end_ms() + 2000.0)
	_bar_v.resize(_bar_t.size())
	for i in _bar_t.size():
		_bar_v[i] = ScrollMapper.taiko_velocity(beatmap, _bar_t[i], 1.0, _constant)
		_v_min = minf(_v_min, _bar_v[i])
	_v_min = clampf(_v_min, 0.02, 100.0)


func _layout(s: SkinConfig) -> void:
	var r: float = 16.0 / 9.0
	match aspect_lock:
		"4:3": r = 4.0 / 3.0
		"16:9": r = 16.0 / 9.0
		_: r = -1.0
	if r > 0.0:
		_k = size.x / (600.0 * r)
	else:
		_k = size.y / AREA_H
	_k = minf(_k, size.y * 0.95 / LANE_H)
	_lane_h = LANE_H * _k
	_cy = size.y * 0.5
	_lane_end = size.x
	if r > 0.0:
		_lane_end = minf(size.x, (600.0 * r) * _k)
	if s != _geom_skin or size != _geom_size or aspect_lock != _geom_aspect:
		_geom_skin = s
		_geom_size = size
		_geom_aspect = aspect_lock
		_skinned = s.spec != null and s.manifest != null and not s.pages.is_empty()
		if _skinned:
			_layout_skin(s)
		else:
			_T = null
			_pages = []  # non clear(): potrebbe essere l'array delle pagine della skin precedente
	if _skinned:
		_rx = _T.hit_target.x
		_r_small = _T.note_diameter * 0.5
		_r_big = _T.big_note_diameter * 0.5
		_panel_w = _T.drum_right()
	else:
		_rx = RECEPTOR_X * _k
		_r_small = LANE_H * SMALL_R * _k
		_r_big = LANE_H * BIG_R * _k
		_panel_w = _rx - _r_big - 2.0 * _k
		if _drum_size != size:
			_build_drum()


func _layout_skin(s: SkinConfig) -> void:
	_pages = s.pages
	var lane := Rect2(0, size.y * 0.5 - _lane_h * 0.5, size.x, _lane_h)
	var sizes: Dictionary = s.manifest.sd_sizes()
	_T = TaikoLayout.compute(s.spec, lane, sizes)
	_item_el.resize(_T.items.size())
	_drum_lane.resize(_T.items.size())
	for i in _T.items.size():
		var it: SkinDrawItem = _T.items[i]
		_item_el[i] = s.element(it.key) if it.key != "" else null
		var lane_i: int = -1
		match it.id:
			"drum_inner_left": lane_i = TaikoRuleset.Lane.DON_LEFT
			"drum_inner_right": lane_i = TaikoRuleset.Lane.DON_RIGHT
			"drum_outer_left": lane_i = TaikoRuleset.Lane.KAT_LEFT
			"drum_outer_right": lane_i = TaikoRuleset.Lane.KAT_RIGHT
		_drum_lane[i] = lane_i
	_el_hit = s.element("taiko_hitcircle")
	_el_hit_ov = s.element("taiko_hitcircle_overlay")
	var big_key: String = _T.resolve(["taiko_bigcircle", "taiko_hitcircle"])
	var big_ov_key: String = _T.resolve(["taiko_bigcircle_overlay", "taiko_hitcircle_overlay"])
	_el_big = s.element(big_key) if big_key != "" else null
	_el_big_ov = s.element(big_ov_key) if big_ov_key != "" else null
	# lo sprite del cerchio è pensato per 128 unità SD (TaikoSkinSpec.CIRCLE_SPRITE)
	var f_small: float = _T.note_diameter / TaikoSkinSpec.CIRCLE_SPRITE
	var f_big: float = _T.big_note_diameter / TaikoSkinSpec.CIRCLE_SPRITE
	_sz_hit = _T.sd_size("taiko_hitcircle") * f_small
	_sz_hit_ov = _T.sd_size("taiko_hitcircle_overlay") * f_small
	_sz_big = _T.sd_size(big_key) * f_big
	_sz_big_ov = _T.sd_size(big_ov_key) * f_big
	_el_roll_mid = s.element("taiko_roll_middle")
	_el_roll_end = s.element("taiko_roll_end")
	var re: Vector2 = _T.sd_size("taiko_roll_end")
	_roll_end_ratio = re.x / maxf(1.0, re.y)
	_el_tick = s.element("slider_score_point")
	_sz_tick = _T.sd_size("slider_score_point") * _T.px_per_sd
	_el_barline = s.element("taiko_barline")
	_barline_w = maxf(1.0, _T.sd_size("taiko_barline").x * _T.px_per_sd)
	_el_warning = s.element("spinner_warning")
	_sz_warning = _T.sd_size("spinner_warning") * _T.px_per_sd
	_el_spin_circle = s.element("spinner_circle")
	_sz_spin_circle = _T.sd_size("spinner_circle") * _T.px_per_sd * TaikoSkinSpec.SPINNER_CIRCLE_SCALE
	_el_spin_approach = s.element("spinner_approachcircle")
	_sz_spin_approach = _T.sd_size("spinner_approachcircle") * _T.px_per_sd * TaikoSkinSpec.SPINNER_APPROACH_SCALE
	_explosion_el.clear()
	_explosion_sz.clear()
	for key in ["taiko_hit0", "taiko_hit100", "taiko_hit300", "taiko_hit0", "taiko_hit100k", "taiko_hit300k"]:
		var ei: SkinDrawItem = _T.explosion_item(key)
		_explosion_el.append(s.element(ei.key) if ei.key != "" else null)
		_explosion_sz.append(ei.rect.size)
	_colour_don = s.spec.taiko.colour_don
	_colour_kat = s.spec.taiko.colour_kat
	_colour_roll_head = s.spec.taiko.colour_roll_head


func _build_drum() -> void:
	_drum_size = size
	_drum_r = _lane_h * 0.40
	_drum_center = Vector2(_rx - _r_big - _drum_r - 8.0 * _k, _cy)
	if _drum_center.x - _drum_r < 4.0:
		_drum_center.x = _drum_r + 4.0


# ------------------------------------------------------------------ disegno

func _draw() -> void:
	if size.x < 4.0 or size.y < 4.0:
		return
	_ensure_layers()
	var s: SkinConfig = _skin()
	if beatmap != null and _constant != (ModId.Id.CONSTANT_SPEED in visual_mods):
		_rebuild()
	_layout(s)
	var now_usec: int = Time.get_ticks_usec()
	var dt_ms: float = clampf((now_usec - _last_usec) / 1000.0, 0.0, 100.0) if _last_usec > 0 else 0.0
	_last_usec = now_usec
	_shapes.begin()
	_shapes.set_anim_time(time_ms / 1000.0)
	_swell_active = -1
	if _skinned:
		_draw_lane_skinned(now_usec)
	else:
		_draw_lane_builtin()
	_draw_barlines()
	if not _skinned:
		_shapes.add(SdfBatch.Shape.RING, Vector2(_rx, _cy), Vector2(_r_big, 2.0), Color(Palette.TEXT_MUTED, 0.35), 0.0)
		_shapes.add(SdfBatch.Shape.RING, Vector2(_rx, _cy), Vector2(_r_small, 3.0), Color(Palette.TEXT_PRIMARY, 0.6), _receptor_glow(now_usec))
	_draw_objects()
	if _skinned:
		_draw_drum_skinned(now_usec)
	else:
		_draw_hit_rings(now_usec)
		_draw_drum_builtin(now_usec)
	if _warm_frames > 0:
		_warm_frames -= 1
		for shape in [SdfBatch.Shape.CIRCLE, SdfBatch.Shape.CAPSULE, SdfBatch.Shape.SWELL, SdfBatch.Shape.RING]:
			_shapes.add(shape, Vector2(4, 4), Vector2(2, 2), Color(1, 1, 1, 0.0), 0.0)
	_shapes.commit()
	if not _quiet() and _particles.alive_count() > 0:
		_particles.update(dt_ms)
	_fx.queue_redraw()
	_top.queue_redraw()


func _receptor_glow(now_usec: int) -> float:
	var g: float = 0.0
	for l in 4:
		g = maxf(g, _lane_glow(l, now_usec))
	return g


func _lane_rect() -> Rect2:
	return Rect2(0, _cy - _lane_h * 0.5, size.x, _lane_h)


func _draw_lane_builtin() -> void:
	var lane: Rect2 = _lane_rect()
	draw_rect(lane, Color(Palette.SURFACE_CARD, 0.95))
	var kiai: bool = _beats.is_kiai(time_ms)
	var pulse: float = _beats.pulse(time_ms)
	var edge: Color = Palette.ACCENT_GOLD if kiai else Palette.BORDER
	var edge_a: float = (0.5 + 0.4 * pulse) if kiai else 1.0
	draw_rect(Rect2(0, lane.position.y, size.x, 2.0), Color(edge, edge_a))
	draw_rect(Rect2(0, lane.end.y - 2.0, size.x, 2.0), Color(edge, edge_a))
	if _lane_end < size.x:
		# oltre il limite del rapporto d'aspetto la corsia è "spenta"
		draw_rect(Rect2(_lane_end, lane.position.y, size.x - _lane_end, _lane_h), Color(Palette.BG_CANVAS, 0.6))
	if kiai:
		var gold := Palette.ACCENT_GOLD
		_gradient_h(self, Rect2(_rx, lane.position.y, size.x - _rx, _lane_h), Color(gold, 0.16 + 0.14 * pulse), Color(gold, 0.0))


func _draw_lane_skinned(_now_usec: int) -> void:
	var kiai: bool = _beats.is_kiai(time_ms)
	var pulse: float = _beats.pulse(time_ms)
	for i in _T.items.size():
		var it: SkinDrawItem = _T.items[i]
		if it.z >= 40:
			break
		if it.z >= 20 and it.z < 30:
			continue  # barra sinistra e tamburo: dopo le note (coprono quelle mancate)
		var e: SkinElement = _item_el[i]
		if e == null:
			if it.id == "bar_right":
				draw_rect(it.rect, Color(Palette.SURFACE_CARD, 0.95))
			continue
		var col: Color = it.colour
		if it.visible_when == "kiai":
			if not kiai:
				continue
			col = Color(col, col.a * (0.55 + 0.45 * pulse))
		_blit(self, e, PlayfieldMath.frame_at(e, time_ms), it.rect, it.flip_h, it.flip_v, col)
	if _lane_end < size.x:
		draw_rect(Rect2(_lane_end, _cy - _lane_h * 0.5, size.x - _lane_end, _lane_h), Color(Palette.BG_CANVAS, 0.6))


func _draw_drum_skinned(now_usec: int) -> void:
	for i in _T.items.size():
		var it: SkinDrawItem = _T.items[i]
		if it.z < 20 or it.z >= 30:
			continue
		var e: SkinElement = _item_el[i]
		var a: float = 1.0
		if _drum_lane[i] >= 0:
			a = _lane_glow(_drum_lane[i], now_usec)
			if a <= 0.0:
				continue
		if e == null:
			if it.id == "bar_left":
				draw_rect(it.rect, Palette.SURFACE_ELEVATED)
			continue
		_blit(self, e, 0, it.rect, it.flip_h, it.flip_v, Color(it.colour, it.colour.a * a))


func _draw_barlines() -> void:
	if _bar_t.is_empty():
		return
	var top: float = _cy - _lane_h * 0.5
	var mult: float = _scroll_scale()
	var horizon: float = (_lane_end - _rx) / (_v_min * mult * _k)
	var i0: int = _bar_t.bsearch(time_ms - 50.0, true)
	var i1: int = _bar_t.bsearch(time_ms + horizon, false)
	var c := Color(Palette.TEXT_MUTED, 0.45)
	var bh: float = _lane_h * TaikoSkinSpec.BARLINE_HEIGHT
	for i in range(i0, i1):
		var x: float = _rx + (_bar_t[i] - time_ms) * _bar_v[i] * mult * _k
		if x < _rx or x > _lane_end:
			continue
		if _skinned and _el_barline != null:
			_blit(self, _el_barline, 0, Rect2(x - _barline_w * 0.5, _cy - bh * 0.5, _barline_w, bh), false, false, Color.WHITE)
		else:
			draw_rect(Rect2(x - 0.75, top, 1.5, _lane_h), c)


func _draw_objects() -> void:
	if beatmap == null or _starts.is_empty():
		return
	var objs: Array[HitObjectData] = beatmap.hit_objects
	var mult: float = _scroll_scale()
	var vk: float = _v_min * mult * _k
	# finestra in tempo: da quando una nota (alla velocità minima) è uscita a sinistra a quando
	# entra da destra; dentro, ogni oggetto viene poi scartato con la sua x vera
	var back_ms: float = (_rx + _r_big * 2.0) / vk
	var ahead_ms: float = (_lane_end - _rx + _r_big) / vk
	var r: Vector2i = PlayfieldMath.visible_range(_starts, _end_max, time_ms - back_ms, time_ms + ahead_ms)
	var overlay_frame: int = TaikoLayout.overlay_frame(combo, _beats.time_since_red(time_ms), _beats.beat_ms(time_ms))
	# dal più lontano al più vicino: le note in arrivo prima restano disegnate sopra
	for i in range(r.y - 1, r.x - 1, -1):
		var o: HitObjectData = objs[i]
		var st: int = _state(i)
		var v: float = _vel[i] * mult * _k
		var x: float = _rx + (o.time_ms - time_ms) * v
		match o.kind:
			HitObjectData.Kind.TAIKO_HIT:
				if st == Ruleset.ObjectState.HIT or x > _lane_end + _r_big or x < -_r_big * 2.0:
					continue
				var a: float = 0.4 if st == Ruleset.ObjectState.MISSED else _hidden_alpha(x)
				_draw_hit(x, o.is_kat, o.is_big, a, overlay_frame, false)
			HitObjectData.Kind.DRUMROLL:
				var x_end: float = _rx + (o.end_time_ms - time_ms) * v
				_draw_roll(o, x, x_end, v, overlay_frame)
			HitObjectData.Kind.SWELL:
				_draw_swell(i, o, x, overlay_frame)


func _state(i: int) -> int:
	if autoplay != null:
		# anteprima: lo stato lo tiene l'autoplay (letto, mai copiato: niente allocazioni)
		return autoplay.states[i] if i < autoplay.states.size() else Ruleset.ObjectState.PENDING
	return states[i] if i < states.size() else Ruleset.ObjectState.PENDING


func _hidden_alpha(x: float) -> float:
	if not ModId.Id.HIDDEN in visual_mods:
		return 1.0
	var f: float = (x - _rx) / maxf(1.0, _lane_end - _rx)
	return clampf((f - 0.3) / 0.25, 0.0, 1.0)


## Nota: base tinta (Don/Kat o colore della testa del rullo) + overlay non tinto.
func _draw_hit(x: float, kat: bool, big: bool, alpha: float, ov_frame: int, roll_head: bool) -> void:
	if alpha <= 0.0:
		return
	if _skinned:
		var base_el: SkinElement = _el_big if big else _el_hit
		if base_el != null:
			var col: Color = _colour_roll_head if roll_head else (_colour_kat if kat else _colour_don)
			var bs: Vector2 = _sz_big if big else _sz_hit
			_blit(self, base_el, 0, Rect2(Vector2(x, _cy) - bs * 0.5, bs), false, false, Color(col, alpha))
			var ov: SkinElement = _el_big_ov if big else _el_hit_ov
			if ov != null:
				var os: Vector2 = _sz_big_ov if big else _sz_hit_ov
				_blit(self, ov, ov.frame_for_step(ov_frame), Rect2(Vector2(x, _cy) - os * 0.5, os), false, false, Color(1, 1, 1, alpha))
			return
	var r: float = _r_big if big else _r_small
	var c: Color = Palette.ACCENT_GOLD if roll_head else (Palette.ACCENT_KAT if kat else Palette.ACCENT_DON)
	_shapes.add(SdfBatch.Shape.CIRCLE, Vector2(x, _cy), Vector2(r, r), Color(c, alpha), 0.0)


func _draw_roll(o: HitObjectData, x: float, x_end: float, v: float, ov_frame: int) -> void:
	if x > _lane_end + _r_big or x_end < -_r_big:
		return
	var r: float = _r_big if o.is_big else _r_small
	var a: float = _hidden_alpha(maxf(x, _rx))
	var x0: float = maxf(x, _rx) if time_ms >= o.time_ms else x
	# tinta del corpo: dal giallo al rosso mentre il rullo scorre sotto il bersaglio
	var progress: float = clampf((time_ms - o.time_ms) / maxf(1.0, float(o.end_time_ms - o.time_ms)), 0.0, 1.0)
	if _skinned and _el_roll_mid != null:
		var tint: Color = _skin().spec.taiko.roll_tint(progress)
		var d: float = r * 2.0
		_blit(self, _el_roll_mid, 0, Rect2(x0, _cy - r, maxf(0.0, x_end - x0), d), false, false, Color(tint, a))
		if _el_roll_end != null:
			_blit(self, _el_roll_end, 0, Rect2(x_end, _cy - r, d * _roll_end_ratio, d), false, false, Color(tint, a))
	else:
		var gold: Color = Palette.ACCENT_GOLD.lerp(Palette.ACCENT_DON, progress * 0.6)
		var half_w: float = maxf(0.0, x_end - x0) * 0.5 + r * 0.8
		_shapes.add(SdfBatch.Shape.CAPSULE, Vector2((x0 + x_end) * 0.5, _cy), Vector2(half_w, r * 0.8), Color(gold, 0.9 * a), 0.0)
	# tick ancora da colpire
	for t in o.ticks_ms:
		var tx: float = _rx + (t - time_ms) * v
		if tx < _rx - 2.0 or tx > _lane_end:
			continue
		if _skinned and _el_tick != null:
			_blit(self, _el_tick, 0, Rect2(Vector2(tx, _cy) - _sz_tick * 0.5, _sz_tick), false, false, Color(1, 1, 1, a))
		else:
			var tr: float = maxf(2.5, r * 0.14)
			_shapes.add(SdfBatch.Shape.DIAMOND, Vector2(tx, _cy), Vector2(tr, tr), Color(1, 1, 1, 0.95 * a), 0.0)
	if time_ms < o.time_ms:
		_draw_hit(x, false, o.is_big, a, ov_frame, true)  # testa del rullo


func _draw_swell(i: int, o: HitObjectData, x: float, ov_frame: int) -> void:
	var active: bool = time_ms >= o.time_ms and time_ms <= o.end_time_ms and _state(i) != Ruleset.ObjectState.HIT
	var px: float = _rx if active else x
	if not active and (time_ms > o.end_time_ms or x > _lane_end + _r_big):
		return
	if active:
		_swell_active = i
	if _skinned and (_el_big != null or _el_hit != null):
		if not active:
			_draw_hit(px, false, true, 1.0, ov_frame, true)
			if _el_warning != null:
				_blit(self, _el_warning, 0, Rect2(Vector2(px, _cy) - _sz_warning * 0.5, _sz_warning), false, false, Color.WHITE)
		return
	_shapes.add(SdfBatch.Shape.SWELL, Vector2(px, _cy), Vector2(_r_big, _r_big), SWELL_COLOUR, 0.6 if active else 0.0)


## Fotogramma dell'atlas nel rettangolo dell'immagine intera (vedi ManiaPlayfield._blit).
func _blit(ci: CanvasItem, e: SkinElement, frame_i: int, dst: Rect2, flip_h: bool, flip_v: bool, col: Color) -> void:
	if e == null or e.frames.is_empty():
		return
	var f: SkinFrame = e.frames[clampi(frame_i, 0, e.frames.size() - 1)]
	if f.page < 0 or f.page >= _pages.size():
		return
	var d: Rect2 = PlayfieldMath.content_dest(f, dst, flip_h, flip_v)
	ci.draw_texture_rect_region(_pages[f.page], PlayfieldMath.flipped(d, flip_h, flip_v), Rect2(f.region), col)


func _lane_glow(lane: int, now_usec: int) -> float:
	if _quiet():
		return 0.0
	var v: float = 0.0
	if lane < pressed.size() and pressed[lane]:
		v = 0.6
	if _lane_flash[lane] > 0:
		var age: int = now_usec - _lane_flash[lane]
		if age < LANE_FLASH_USEC:
			v = maxf(v, 1.0 - float(age) / LANE_FLASH_USEC)
	return v


# ------------------------------------------------------------------ effetti additivi

func _draw_fx() -> void:
	if size.x < 4.0 or _quiet():
		return
	var now_usec: int = Time.get_ticks_usec()
	var dot: Texture2D = ManiaPlayfield._dot()
	if _warm_frames > 0:
		_fx.draw_texture_rect(dot, Rect2(0, 0, 4, 4), false, Color(0, 0, 0, 0))
	for i in EFFECTS:
		if _fx_usec[i] == 0:
			continue
		var age: int = now_usec - _fx_usec[i]
		var j: int = _fx_j[i]
		var p := Vector2(_rx + _fx_x[i] * _k, _cy)
		if _skinned:
			var slot: int = _explosion_slot(j, _fx_kiai[i] == 1)
			var e: SkinElement = _explosion_el[slot] if slot >= 0 else null
			if e == null or j == Judgement.Type.MISS:
				continue  # il "mancato" non è additivo: lo disegna lo strato superiore
			var age_ms: float = age / 1000.0
			var dur: float = e.duration_ms() if e.frames.size() > 1 else EFFECT_USEC / 1000.0
			if age_ms > dur:
				continue
			var a: float = 1.0 if e.frames.size() > 1 else PlayfieldMath.fade_out(age_ms, dur, dur * 0.6)
			var sz: Vector2 = _explosion_sz[slot] * (1.15 if _fx_big[i] == 1 else 1.0)
			_blit(_fx, e, PlayfieldMath.frame_at(e, age_ms), Rect2(p - sz * 0.5, sz), false, false, Color(1, 1, 1, a))
			continue
		if age > EFFECT_USEC or j == Judgement.Type.MISS:
			continue
		var f: float = float(age) / EFFECT_USEC
		var r: float = (_r_big if _fx_big[i] == 1 else _r_small) * (1.0 + 0.6 * f)
		var col: Color = Palette.ACCENT_GOLD if j == Judgement.Type.GREAT or j == Judgement.Type.PERFECT else Palette.TEXT_PRIMARY
		var g: float = r * 2.4
		_fx.draw_texture_rect(dot, Rect2(p.x - g, p.y - g, g * 2.0, g * 2.0), false, Color(col, 0.35 * (1.0 - f)))
	if not _skinned:
		# bagliore del tamburo sulle corsie colpite
		for l in 4:
			var gl: float = _lane_glow(l, now_usec)
			if gl <= 0.0:
				continue
			var kat: bool = l == TaikoRuleset.Lane.KAT_LEFT or l == TaikoRuleset.Lane.KAT_RIGHT
			var c2: Color = Palette.ACCENT_KAT if kat else Palette.ACCENT_DON
			var gr: float = _drum_r * (1.5 if kat else 1.1)
			_fx.draw_texture_rect(dot, Rect2(_drum_center.x - gr, _drum_center.y - gr, gr * 2.0, gr * 2.0), false, Color(c2, 0.35 * gl))
	if _particles.alive_count() > 0:
		for i in _particles.capacity:
			if not _particles.is_alive(i):
				continue
			var k: float = _particles.strength(i)
			var sz2: float = _particles.size[i] * (0.5 + 0.5 * k)
			_fx.draw_texture_rect(dot, Rect2(_particles.px[i] - sz2, _particles.py[i] - sz2, sz2 * 2.0, sz2 * 2.0), false,
					Color(_particles.colour[i], k))


## Indice in _explosion_el: 0/1/2 = mancato/100/300, +3 nel Kiai (immagini "k").
func _explosion_slot(j: int, kiai: bool) -> int:
	var base: int = -1
	match j:
		Judgement.Type.MISS: base = 0
		Judgement.Type.OK, Judgement.Type.GOOD, Judgement.Type.MEH: base = 1
		Judgement.Type.GREAT, Judgement.Type.PERFECT: base = 2
	if base < 0:
		return -1
	return base + (3 if kiai else 0)


# ------------------------------------------------------------------ strato superiore

func _draw_top() -> void:
	if size.x < 4.0:
		return
	var now_usec: int = Time.get_ticks_usec()
	_draw_mod_covers()
	if _skinned:
		_draw_swell_skinned()
	_draw_swell_count()
	if not _quiet():
		_draw_labels(now_usec)


## Pannello e tamburo vettoriale: due metà, centro e bordo che si accendono quando premuti.
func _draw_drum_builtin(now_usec: int) -> void:
	# forme SDF dopo le note (coprono quelle mancate che proseguono a sinistra); il tamburo è una
	# sola forma: le intensità delle quattro corsie passano nel colore (vedi SdfBatch.Shape.DRUM)
	var panel := Rect2(0, _cy - _lane_h * 0.5, maxf(0.0, _panel_w), _lane_h)
	_shapes.add_rect(SdfBatch.Shape.RECT, panel, Palette.SURFACE_ELEVATED, 0.0)
	var glow := Color(_lane_glow(0, now_usec), _lane_glow(1, now_usec), _lane_glow(2, now_usec), _lane_glow(3, now_usec))
	_shapes.add(SdfBatch.Shape.DRUM, _drum_center, Vector2(_drum_r, _drum_r), glow, 0.0)


## Anelli dei colpi (skin integrata): forme SDF che si allargano e sfumano.
func _draw_hit_rings(now_usec: int) -> void:
	if _quiet():
		return
	for i in EFFECTS:
		if _fx_usec[i] == 0:
			continue
		var age: int = now_usec - _fx_usec[i]
		var j: int = _fx_j[i]
		if age > EFFECT_USEC or j == Judgement.Type.MISS:
			continue
		var f: float = float(age) / EFFECT_USEC
		var r: float = (_r_big if _fx_big[i] == 1 else _r_small) * (1.0 + 0.6 * f)
		var col: Color = Palette.ACCENT_GOLD if j == Judgement.Type.GREAT or j == Judgement.Type.PERFECT else Palette.TEXT_PRIMARY
		_shapes.add(SdfBatch.Shape.RING, Vector2(_rx + _fx_x[i] * _k, _cy), Vector2(r, maxf(2.0, 5.0 * _k) * (1.0 - f * 0.5)), Color(col, 1.0 - f), 1.0 - f)


## Girandola attiva della skin: cerchio che ruota e cerchio di avvicinamento che si stringe
## man mano che si danno i colpi richiesti.
func _draw_swell_skinned() -> void:
	if _swell_active < 0 or beatmap == null:
		return
	var o: HitObjectData = beatmap.hit_objects[_swell_active]
	var p := Vector2(_rx, _cy)
	if _el_spin_circle != null:
		_top.draw_set_transform(p, time_ms * 0.004)
		_blit(_top, _el_spin_circle, 0, Rect2(-_sz_spin_circle * 0.5, _sz_spin_circle), false, false, Color.WHITE)
		_top.draw_set_transform(Vector2.ZERO)
	if _el_spin_approach != null:
		var done: float = clampf(float(_swell_hits if _swell_idx == _swell_active else 0) / maxf(1.0, float(o.required_hits)), 0.0, 1.0)
		var sz: Vector2 = _sz_spin_approach * lerpf(1.0, 0.25, done)
		_blit(_top, _el_spin_approach, 0, Rect2(p - sz * 0.5, sz), false, false, Color.WHITE)


func _draw_swell_count() -> void:
	if _swell_active < 0 or _font == null or beatmap == null:
		return
	var o: HitObjectData = beatmap.hit_objects[_swell_active]
	var left: int = maxi(0, o.required_hits - (_swell_hits if _swell_idx == _swell_active else 0))
	if left != _swell_shown:
		_swell_shown = left
		_swell_text = str(left)
	var r: float = _r_big
	var fs: int = int(maxf(14.0, r * 0.8))
	# contorno scuro + testo: stessa texture del font, un solo batch
	_top.draw_string_outline(_font, Vector2(_rx - r * 2.0, _cy + fs * 0.35), _swell_text, HORIZONTAL_ALIGNMENT_CENTER, r * 4.0, fs, maxi(4, fs / 4), Color(Palette.BG_CANVAS, 0.9))
	_top.draw_string(_font, Vector2(_rx - r * 2.0, _cy + fs * 0.35), _swell_text, HORIZONTAL_ALIGNMENT_CENTER, r * 4.0, fs, Palette.TEXT_PRIMARY)


func _draw_labels(now_usec: int) -> void:
	# Scritta del giudizio solo per l'effetto più recente: con note ravvicinate le scritte
	# (stessa posizione con lo snap al bersaglio) si sovrapponevano.
	var newest: int = label_effect_index(_fx_usec, now_usec)
	if newest < 0:
		return
	var age: int = now_usec - _fx_usec[newest]
	var f: float = float(age) / EFFECT_USEC
	var j: int = _fx_j[newest]
	var p := Vector2(_rx + _fx_x[newest] * _k, _cy)
	if _skinned:
		# con la skin il giudizio è l'esplosione stessa; il "mancato" (non additivo) va qui
		var slot: int = _explosion_slot(j, _fx_kiai[newest] == 1)
		var e: SkinElement = _explosion_el[slot] if slot >= 0 else null
		if j == Judgement.Type.MISS and e != null:
			var sz: Vector2 = _explosion_sz[slot]
			_blit(_top, e, PlayfieldMath.frame_at(e, age / 1000.0), Rect2(p - sz * 0.5, sz), false, false, Color(1, 1, 1, 1.0 - f))
			return
		if e != null:
			return
	if _font == null:
		return
	var col: Color = Palette.ACCENT_DON if j == Judgement.Type.MISS else (Palette.ACCENT_GOLD if j == Judgement.Type.GREAT else Palette.TEXT_PRIMARY)
	var fs: int = int(maxf(14.0, 22.0 * _k))
	_top.draw_string(_font, Vector2(p.x - 100.0, _cy - _lane_h * 0.5 - 6.0 - 12.0 * f * _k), Judgement.label_taiko(j as Judgement.Type),
			HORIZONTAL_ALIGNMENT_CENTER, 200.0, fs, Color(col, 1.0 - f))


## Indice dell'effetto vivo più recente (quello che mostra la scritta), -1 se nessuno.
static func label_effect_index(fx_usec: PackedInt64Array, now_usec: int) -> int:
	var best: int = -1
	for i in fx_usec.size():
		var t: int = fx_usec[i]
		if t == 0 or now_usec - t > EFFECT_USEC:
			continue
		if best < 0 or t >= fx_usec[best]:
			best = i
	return best


func _draw_mod_covers() -> void:
	if not ModId.Id.FLASHLIGHT in visual_mods:
		return
	var band: float = (_lane_end - _rx) * lerpf(0.45, 0.3, clampf(combo / 200.0, 0.0, 1.0))
	var x0: float = _rx + band
	var fade: float = 60.0 * _k
	var top: float = _cy - _lane_h * 0.5
	_gradient_h(_top, Rect2(x0 - fade, top, fade, _lane_h), Color(Palette.BG_CANVAS, 0.0), Palette.BG_CANVAS)
	_top.draw_rect(Rect2(x0, top, size.x - x0, _lane_h), Palette.BG_CANVAS)


func _gradient_h(ci: CanvasItem, r: Rect2, c_left: Color, c_right: Color) -> void:
	if r.size.x <= 0.0 or r.size.y <= 0.0:
		return
	_quad[0] = r.position
	_quad[1] = Vector2(r.end.x, r.position.y)
	_quad[2] = r.end
	_quad[3] = Vector2(r.position.x, r.end.y)
	_quad_col[0] = c_left
	_quad_col[1] = c_right
	_quad_col[2] = c_right
	_quad_col[3] = c_left
	ci.draw_polygon(_quad, _quad_col)
