## Campo di gioco del Tamburo: corsia orizzontale, le note arrivano da destra verso il recettore
## a sinistra, accanto al tamburo vettoriale. Interfaccia CONGELATA, proprietario: Agent B.
##
## Spazio di riferimento 800×600 (come la specifica): il recettore sta a 165 unità dal bordo
## sinistro e ogni oggetto ha la propria velocità fissa = 175 × SliderMultiplier × SV / beat
## (ScrollMapper.taiko_velocity) × moltiplicatore utente. "aspect_lock" decide quante unità
## stanno nella larghezza: "4:3" = 800, "16:9" ≈ 1067 (corsia lunga 635 o 901 unità), "full" =
## la scala viene dall'altezza e la corsia si allunga sugli schermi larghi (lettura più lunga).
## Tutto in _draw(), nessun nodo per nota, buffer riusati.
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

# --- campi aggiuntivi (non nel contratto) ---
## Corsie premute (TaikoRuleset.Lane: bordo sx, centro sx, centro dx, bordo dx) per il tamburo.
var pressed: Array[bool] = [false, false, false, false]
## true: gli effetti di colpo restano centrati sul recettore (lettura pulita negli stream);
## false: compaiono dove si trovava davvero la nota al momento del colpo.
var snap_hit_effects: bool = true
var combo: int = 0

const RECEPTOR_X := 165.0     # unità dal bordo sinistro
const LANE_H := 130.0         # altezza della corsia in unità
const AREA_H := 200.0         # altezza di riferimento del controllo in modalità "full"
const SMALL_R := 0.29         # raggio nota piccola / LANE_H
const BIG_R := 0.43
const EFFECTS := 6            # effetti di colpo contemporanei (pool circolare)
const EFFECT_USEC := 260000
const LANE_FLASH_USEC := 120000

var _vel := PackedFloat32Array()        # velocità di ogni oggetto (unità/ms, senza moltiplicatore)
var _bar_t := PackedFloat64Array()
var _bar_v := PackedFloat32Array()
var _kiai := PackedFloat64Array()       # coppie [inizio, fine] dei tratti Kiai
var _red_t := PackedFloat64Array()      # punti rossi: tempo e durata del beat (per il pulsare del Kiai)
var _red_len := PackedFloat64Array()
var _v_min: float = 0.2
var _constant: bool = false
var _first: int = 0
var _last_time: float = -INF

# geometria del frame
var _k: float = 1.0
var _rx: float = 0.0
var _cy: float = 0.0
var _lane_h: float = 0.0
var _lane_end: float = 0.0
var _r_small: float = 20.0
var _r_big: float = 30.0

# tamburo: poligoni precalcolati quando cambia la dimensione
var _drum_size := Vector2.ZERO
var _drum_center := Vector2.ZERO
var _drum_r: float = 0.0
var _half_disc: Array[PackedVector2Array] = []   # [sinistra, destra]
var _half_ring: Array[PackedVector2Array] = []

# effetti
var _fx_usec := PackedInt64Array()
var _fx_j := PackedInt32Array()
var _fx_big := PackedByteArray()
var _fx_x := PackedFloat32Array()   # scostamento dal recettore in unità (0 se snap)
var _fx_next: int = 0
var _lane_flash := PackedInt64Array([0, 0, 0, 0])
var _swell_idx: int = -1
var _swell_hits: int = 0
var _swell_text: String = ""
var _swell_shown: int = -1
var _font: Font
var _quad := PackedVector2Array([Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO])
var _quad_col := PackedColorArray([Color.WHITE, Color.WHITE, Color.WHITE, Color.WHITE])


func _ready() -> void:
	_font = get_theme_default_font()
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fx_usec.resize(EFFECTS)
	_fx_j.resize(EFFECTS)
	_fx_big.resize(EFFECTS)
	_fx_x.resize(EFFECTS)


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
	if preview_mode or beatmap == null:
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
			# dove si trovava la nota: in anticipo era ancora a destra del recettore
			dx = -e.offset_ms * _vel[e.object_index] * scroll_multiplier
	_fx_big[i] = 1 if big else 0
	_fx_x[i] = dx


func reset_effects() -> void:
	_fx_usec.fill(0)
	_lane_flash.fill(0)
	_swell_idx = -1
	_first = 0
	_last_time = -INF


# ------------------------------------------------------------------ preparazione

func _skin() -> SkinConfig:
	if skin == null:
		skin = SkinLoader.builtin()
	return skin


func _rebuild() -> void:
	_first = 0
	_last_time = -INF
	_vel.resize(0)
	_bar_t.resize(0)
	_bar_v.resize(0)
	_kiai.resize(0)
	_red_t.resize(0)
	_red_len.resize(0)
	if beatmap == null:
		return
	_constant = ModId.Id.CONSTANT_SPEED in visual_mods
	var n: int = beatmap.hit_objects.size()
	_vel.resize(n)
	_v_min = INF
	for i in n:
		_vel[i] = ScrollMapper.taiko_velocity(beatmap, beatmap.hit_objects[i].time_ms, 1.0, _constant)
		_v_min = minf(_v_min, _vel[i])
	_bar_t = ScrollMapper.barline_times(beatmap, beatmap.last_object_end_ms() + 2000.0)
	_bar_v.resize(_bar_t.size())
	for i in _bar_t.size():
		_bar_v[i] = ScrollMapper.taiko_velocity(beatmap, _bar_t[i], 1.0, _constant)
		_v_min = minf(_v_min, _bar_v[i])
	_v_min = clampf(_v_min, 0.02, 100.0)
	# tratti Kiai e punti rossi precalcolati (niente scansioni dei timing point a ogni frame)
	var in_kiai: bool = false
	for tp in beatmap.timing_points:
		if tp.uninherited:
			_red_t.append(tp.time_ms)
			_red_len.append(tp.beat_length)
		if tp.kiai != in_kiai:
			_kiai.append(tp.time_ms)
			in_kiai = tp.kiai
	if in_kiai:
		_kiai.append(INF)


func _layout() -> void:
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
	_rx = RECEPTOR_X * _k
	_cy = size.y * 0.5
	_r_small = LANE_H * SMALL_R * _k
	_r_big = LANE_H * BIG_R * _k
	_lane_end = size.x
	if r > 0.0:
		_lane_end = minf(size.x, (600.0 * r) * _k)
	if _drum_size != size:
		_build_drum()


func _build_drum() -> void:
	_drum_size = size
	_drum_r = _lane_h * 0.40
	_drum_center = Vector2(_rx - _r_big - _drum_r - 8.0 * _k, _cy)
	if _drum_center.x - _drum_r < 4.0:
		_drum_center.x = _drum_r + 4.0
	var inner: float = _drum_r * 0.62
	_half_disc = [_arc_polygon(inner, 0.0, true), _arc_polygon(inner, 0.0, false)]
	_half_ring = [_arc_polygon(_drum_r, inner, true), _arc_polygon(_drum_r, inner, false)]


## Mezzo disco (r_in = 0) o mezza corona, lato sinistro o destro, attorno all'origine.
func _arc_polygon(r_out: float, r_in: float, left: bool) -> PackedVector2Array:
	var pts := PackedVector2Array()
	var steps: int = 24
	var a0: float = PI * 0.5 if left else -PI * 0.5
	for i in steps + 1:
		var a: float = a0 + PI * i / steps
		pts.append(Vector2(cos(a), sin(a)) * r_out)
	if r_in <= 0.0:
		pts.append(Vector2.ZERO)
	else:
		for i in range(steps, -1, -1):
			var a2: float = a0 + PI * i / steps
			pts.append(Vector2(cos(a2), sin(a2)) * r_in)
	return pts


# ------------------------------------------------------------------ disegno

func _draw() -> void:
	if size.x < 4.0 or size.y < 4.0:
		return
	var s: SkinConfig = _skin()
	if beatmap != null and _constant != (ModId.Id.CONSTANT_SPEED in visual_mods):
		_rebuild()
	_layout()
	if time_ms < _last_time - 1.0:
		_first = 0
	_last_time = time_ms
	var now_usec: int = Time.get_ticks_usec()

	_draw_lane(s)
	_draw_barlines(s)
	_draw_receptor(s)
	_draw_objects(s)
	_draw_mod_covers()
	_draw_drum(s, now_usec)
	if not preview_mode:
		_draw_effects(now_usec)


func _draw_lane(s: SkinConfig) -> void:
	var lane := Rect2(0, _cy - _lane_h * 0.5, size.x, _lane_h)
	if s.has_texture("taiko_bar_right"):
		draw_texture_rect(s.texture("taiko_bar_right"), lane, false)
	else:
		draw_rect(lane, Color(Palette.SURFACE_CARD, 0.95))
		draw_rect(Rect2(0, lane.position.y, size.x, 2.0), Palette.BORDER)
		draw_rect(Rect2(0, lane.end.y - 2.0, size.x, 2.0), Palette.BORDER)
	if _lane_end < size.x:
		# oltre il limite del rapporto d'aspetto la corsia è "spenta"
		draw_rect(Rect2(_lane_end, lane.position.y, size.x - _lane_end, _lane_h), Color(Palette.BG_CANVAS, 0.6))
	if _in_kiai(time_ms):
		var pulse: float = 1.0 - _beat_fraction(time_ms)
		if s.has_texture("taiko_bar_right_glow"):
			draw_texture_rect(s.texture("taiko_bar_right_glow"), lane, false, Color(1, 1, 1, 0.5 + 0.5 * pulse))
		else:
			var gold := Palette.ACCENT_GOLD
			_gradient_h(Rect2(_rx, lane.position.y, size.x - _rx, _lane_h), Color(gold, 0.18 + 0.14 * pulse), Color(gold, 0.0))
			draw_rect(Rect2(0, lane.position.y, size.x, 2.0), Color(gold, 0.5 + 0.4 * pulse))
			draw_rect(Rect2(0, lane.end.y - 2.0, size.x, 2.0), Color(gold, 0.5 + 0.4 * pulse))
	# pannello sinistro del tamburo
	var panel := Rect2(0, lane.position.y, _rx - _r_big - 2.0 * _k, _lane_h)
	if s.has_texture("taiko_bar_left"):
		draw_texture_rect(s.texture("taiko_bar_left"), panel, false)
	else:
		draw_rect(panel, Palette.SURFACE_ELEVATED)


func _draw_barlines(s: SkinConfig) -> void:
	var top: float = _cy - _lane_h * 0.5
	var c := Color(Palette.TEXT_MUTED, 0.45)
	var horizon: float = (_lane_end - _rx) / (_v_min * maxf(0.05, scroll_multiplier) * _k)
	var bar_tex: Texture2D = s.texture("taiko_barline")
	var i0: int = maxi(0, _bar_t.bsearch(time_ms - 2000.0))
	for i in range(i0, _bar_t.size()):
		var dt: float = _bar_t[i] - time_ms
		if dt > horizon:
			break
		var x: float = _rx + dt * _bar_v[i] * scroll_multiplier * _k
		if x < _rx or x > _lane_end:
			continue
		if bar_tex != null:
			draw_texture_rect(bar_tex, Rect2(x - 1.0, top, maxf(2.0, bar_tex.get_width() * _k * 0.5), _lane_h), false)
		else:
			draw_line(Vector2(x, top), Vector2(x, top + _lane_h), c, 1.5)


func _draw_receptor(_s: SkinConfig) -> void:
	var p := Vector2(_rx, _cy)
	draw_circle(p, _r_big, Color(Palette.BG_CANVAS, 0.55))
	draw_arc(p, _r_big, 0.0, TAU, 48, Color(Palette.TEXT_MUTED, 0.35), 2.0)
	draw_arc(p, _r_small, 0.0, TAU, 40, Color(Palette.TEXT_PRIMARY, 0.6), 3.0)


func _draw_objects(s: SkinConfig) -> void:
	if beatmap == null:
		return
	var objs: Array[HitObjectData] = beatmap.hit_objects
	var n: int = objs.size()
	var mult: float = maxf(0.05, scroll_multiplier)
	# avanza _first oltre gli oggetti usciti a sinistra
	while _first < n:
		var o0: HitObjectData = objs[_first]
		var end_t: float = float(maxi(o0.time_ms, o0.end_time_ms))
		var x_end: float = _rx + (end_t - time_ms) * _vel[_first] * mult * _k
		if x_end > -_r_big * 2.0:
			break
		_first += 1
	# ultimo oggetto da considerare (orizzonte calcolato con la velocità minima della mappa)
	var horizon: float = (_lane_end - _rx + _r_big) / (_v_min * mult * _k)
	var last: int = _first
	while last < n and objs[last].time_ms - time_ms <= horizon:
		last += 1
	# dal più lontano al più vicino: le note in arrivo prima restano disegnate sopra
	for i in range(last - 1, _first - 1, -1):
		var o: HitObjectData = objs[i]
		var st: int = _state(i)
		var v: float = _vel[i] * mult * _k
		var x: float = _rx + (o.time_ms - time_ms) * v
		match o.kind:
			HitObjectData.Kind.TAIKO_HIT:
				if st == Ruleset.ObjectState.HIT or x > _lane_end + _r_big:
					continue
				_draw_hit(s, x, o.is_kat, o.is_big, 0.4 if st == Ruleset.ObjectState.MISSED else _hidden_alpha(x))
			HitObjectData.Kind.DRUMROLL:
				var x_end: float = _rx + (o.end_time_ms - time_ms) * v
				_draw_roll(s, o, x, x_end, v)
			HitObjectData.Kind.SWELL:
				_draw_swell(s, i, o, x)


func _state(i: int) -> int:
	return states[i] if i < states.size() else Ruleset.ObjectState.PENDING


func _hidden_alpha(x: float) -> float:
	if not ModId.Id.HIDDEN in visual_mods:
		return 1.0
	var f: float = (x - _rx) / maxf(1.0, _lane_end - _rx)
	return clampf((f - 0.3) / 0.25, 0.0, 1.0)


func _draw_hit(s: SkinConfig, x: float, kat: bool, big: bool, alpha: float) -> void:
	if alpha <= 0.0:
		return
	var r: float = _r_big if big else _r_small
	var col: Color = Palette.ACCENT_KAT if kat else Palette.ACCENT_DON
	var tex: Texture2D = s.texture("taiko_bigcircle" if big else "taiko_hitcircle")
	if tex != null:
		# tintura moltiplicativa solo sulla base, mai sull'overlay
		var rect := Rect2(x - r, _cy - r, r * 2.0, r * 2.0)
		draw_texture_rect(tex, rect, false, Color(col, alpha))
		var ov: Texture2D = s.texture("taiko_bigcircle_overlay" if big else "taiko_hitcircle_overlay")
		if ov != null:
			draw_texture_rect(ov, rect, false, Color(1, 1, 1, alpha))
		return
	var p := Vector2(x, _cy)
	draw_circle(p, r, Color(Palette.TEXT_PRIMARY, alpha))
	draw_circle(p, r * 0.86, Color(col, alpha))
	draw_circle(p, r * 0.52, Color(col.darkened(0.25), alpha))
	draw_arc(p, r * 0.52, PI * 1.1, PI * 1.6, 10, Color(1, 1, 1, 0.45 * alpha), maxf(1.5, r * 0.08))


func _draw_roll(s: SkinConfig, o: HitObjectData, x: float, x_end: float, v: float) -> void:
	if x > _lane_end + _r_big or x_end < -_r_big:
		return
	var r: float = _r_big if o.is_big else _r_small
	var a: float = _hidden_alpha(maxf(x, _rx))
	var gold := Palette.ACCENT_GOLD
	var x0: float = maxf(x, _rx) if time_ms >= o.time_ms else x
	var body := Rect2(x0, _cy - r * 0.8, maxf(0.0, x_end - x0), r * 1.6)
	if s.has_texture("taiko_roll_middle"):
		draw_texture_rect(s.texture("taiko_roll_middle"), body, false, Color(gold, a))
		if s.has_texture("taiko_roll_end"):
			var t_end: Texture2D = s.texture("taiko_roll_end")
			var w_end: float = t_end.get_width() * body.size.y / maxf(1.0, t_end.get_height())
			draw_texture_rect(t_end, Rect2(x_end, body.position.y, w_end, body.size.y), false, Color(gold, a))
	else:
		draw_rect(body, Color(gold.darkened(0.15), 0.85 * a))
		draw_circle(Vector2(x_end, _cy), r * 0.8, Color(gold.darkened(0.15), 0.85 * a))
		draw_line(Vector2(x0, body.position.y), Vector2(x_end, body.position.y), Color(1, 1, 1, 0.5 * a), 2.0)
	# tick ancora da colpire
	var tick_tex: Texture2D = s.texture("slider_score_point")
	for t in o.ticks_ms:
		var tx: float = _rx + (t - time_ms) * v
		if tx < _rx - 2.0 or tx > _lane_end:
			continue
		if tick_tex != null:
			var ts: float = r * 0.5
			draw_texture_rect(tick_tex, Rect2(tx - ts * 0.5, _cy - ts * 0.5, ts, ts), false)
		else:
			draw_circle(Vector2(tx, _cy), maxf(2.0, r * 0.14), Color(1, 1, 1, 0.9 * a))
	if time_ms < o.time_ms:
		_draw_hit(s, x, false, o.is_big, a)  # testa del rullo
		draw_circle(Vector2(x, _cy), r * 0.86, Color(gold, a))


func _draw_swell(s: SkinConfig, i: int, o: HitObjectData, x: float) -> void:
	var active: bool = time_ms >= o.time_ms and time_ms <= o.end_time_ms and _state(i) != Ruleset.ObjectState.HIT
	var px: float = _rx if active else x
	if not active and (time_ms > o.end_time_ms or x > _lane_end + _r_big):
		return
	var r: float = _r_big
	var teal := Color("#2DD4BF")
	draw_circle(Vector2(px, _cy), r, Color(Palette.TEXT_PRIMARY, 0.95))
	draw_circle(Vector2(px, _cy), r * 0.86, teal)
	# spirale stilizzata ("girandola")
	for a in 3:
		var ang: float = TAU * a / 3.0 + time_ms * 0.004
		draw_arc(Vector2(px, _cy), r * 0.55, ang, ang + 1.4, 10, Color(1, 1, 1, 0.8), maxf(2.0, r * 0.1))
	if active and _font != null:
		var left: int = o.required_hits - (_swell_hits if _swell_idx == i else 0)
		left = maxi(0, left)
		if left != _swell_shown:
			_swell_shown = left
			_swell_text = str(left)
		# colpi che mancano, al centro della girandola
		var fs: int = int(maxf(14.0, r * 0.8))
		draw_circle(Vector2(px, _cy), r * 0.42, Color(Palette.BG_CANVAS, 0.85))
		draw_string(_font, Vector2(px - r * 2.0, _cy + fs * 0.35), _swell_text, HORIZONTAL_ALIGNMENT_CENTER, r * 4.0, fs, Palette.TEXT_PRIMARY)


## Tamburo vettoriale: due metà, centro (rosso) e bordo (blu) che si accendono quando premuti.
func _draw_drum(s: SkinConfig, now_usec: int) -> void:
	if _half_disc.size() < 2:
		return
	var c: Vector2 = _drum_center
	draw_set_transform(c)
	var inner_tex: Texture2D = s.texture("taiko_drum_inner")
	var outer_tex: Texture2D = s.texture("taiko_drum_outer")
	for side in 2:
		var lane_rim: int = 0 if side == 0 else 3
		var lane_center: int = 1 if side == 0 else 2
		var rim_on: float = _lane_glow(lane_rim, now_usec)
		var center_on: float = _lane_glow(lane_center, now_usec)
		draw_colored_polygon(_half_ring[side], Palette.SURFACE_CARD.lerp(Palette.ACCENT_KAT, 0.25 + 0.75 * rim_on))
		draw_colored_polygon(_half_disc[side], Palette.SURFACE_ELEVATED.lerp(Palette.ACCENT_DON, 0.2 + 0.8 * center_on))
	draw_arc(Vector2.ZERO, _drum_r, 0.0, TAU, 48, Palette.TEXT_PRIMARY, 2.0)
	draw_arc(Vector2.ZERO, _drum_r * 0.62, 0.0, TAU, 40, Color(Palette.TEXT_PRIMARY, 0.7), 1.5)
	draw_line(Vector2(0, -_drum_r), Vector2(0, _drum_r), Color(Palette.TEXT_PRIMARY, 0.7), 1.5)
	draw_set_transform(Vector2.ZERO)
	# eventuali immagini della skin sopra il tamburo vettoriale (specchiate a destra)
	if inner_tex != null or outer_tex != null:
		for side in 2:
			var lane_rim2: int = 0 if side == 0 else 3
			var lane_center2: int = 1 if side == 0 else 2
			var sx: float = -1.0 if side == 1 else 1.0
			draw_set_transform(c, 0.0, Vector2(sx, 1.0))
			if outer_tex != null and _lane_glow(lane_rim2, now_usec) > 0.0:
				draw_texture_rect(outer_tex, Rect2(-_drum_r, -_drum_r, _drum_r, _drum_r * 2.0), false, Color(1, 1, 1, _lane_glow(lane_rim2, now_usec)))
			if inner_tex != null and _lane_glow(lane_center2, now_usec) > 0.0:
				draw_texture_rect(inner_tex, Rect2(-_drum_r, -_drum_r, _drum_r, _drum_r * 2.0), false, Color(1, 1, 1, _lane_glow(lane_center2, now_usec)))
		draw_set_transform(Vector2.ZERO)


func _lane_glow(lane: int, now_usec: int) -> float:
	if preview_mode:
		return 0.0
	var v: float = 0.0
	if lane < pressed.size() and pressed[lane]:
		v = 0.6
	if _lane_flash[lane] > 0:
		var age: int = now_usec - _lane_flash[lane]
		if age < LANE_FLASH_USEC:
			v = maxf(v, 1.0 - float(age) / LANE_FLASH_USEC)
	return v


func _draw_effects(now_usec: int) -> void:
	# Anelli per tutti gli effetti vivi, ma la scritta del giudizio solo per il più recente:
	# con note ravvicinate le scritte (stessa posizione con lo snap al recettore) si
	# sovrapponevano e "OTTIMO" sembrava disegnato due volte.
	var newest: int = label_effect_index(_fx_usec, now_usec)
	for i in EFFECTS:
		if _fx_usec[i] == 0:
			continue
		var age: int = now_usec - _fx_usec[i]
		if age > EFFECT_USEC:
			continue
		var f: float = float(age) / EFFECT_USEC
		var j: int = _fx_j[i]
		var p := Vector2(_rx + _fx_x[i] * _k, _cy)
		var r: float = (_r_big if _fx_big[i] == 1 else _r_small) * (1.0 + 0.6 * f)
		var col: Color = Palette.ACCENT_DON if j == Judgement.Type.MISS else (Palette.ACCENT_GOLD if j == Judgement.Type.GREAT else Palette.TEXT_PRIMARY)
		if j != Judgement.Type.MISS:
			draw_arc(p, r, 0.0, TAU, 40, Color(col, 1.0 - f), maxf(2.0, 5.0 * _k))
		if _font != null and i == newest:
			var fs: int = int(maxf(14.0, 22.0 * _k))
			draw_string(_font, Vector2(p.x - 100.0, _cy - _lane_h * 0.5 - 6.0 - 12.0 * f * _k), Judgement.label_taiko(j as Judgement.Type),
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
	_gradient_h(Rect2(x0 - fade, top, fade, _lane_h), Color(Palette.BG_CANVAS, 0.0), Palette.BG_CANVAS)
	draw_rect(Rect2(x0, top, size.x - x0, _lane_h), Palette.BG_CANVAS)


func _in_kiai(t: float) -> bool:
	if _kiai.is_empty():
		return false
	# numero di cambi <= t: dispari = dentro un tratto Kiai
	return _kiai.bsearch(t, false) % 2 == 1


## Frazione (0..1) del beat corrente, per far pulsare il Kiai a tempo.
func _beat_fraction(t: float) -> float:
	if _red_t.is_empty():
		return 0.0
	var i: int = clampi(_red_t.bsearch(t, false) - 1, 0, _red_t.size() - 1)
	var bl: float = maxf(1.0, _red_len[i])
	return fposmod(t - _red_t[i], bl) / bl


func _gradient_h(r: Rect2, c_left: Color, c_right: Color) -> void:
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
	draw_polygon(_quad, _quad_col)
