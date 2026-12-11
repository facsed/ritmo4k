## Campo di gioco 4K, disegnato dentro il proprio rettangolo (Control).
## Usato sia in partita sia, in sola lettura, nell'anteprima del Song Select (preview_mode).
## Interfaccia CONGELATA, proprietario: Agent B.
##
## Come funziona il disegno:
## - tutto in _draw() (batching del renderer 2D), nessun nodo per nota, nessun array creato per frame;
## - posizione verticale = distanza "integrata" con gli SV (ScrollMapper) tra la nota e adesso,
##   divisa per la finestra visibile (tempo a schermo × rate: la velocità resta costante in tempo reale);
## - le note sono ordinate per tempo e la posizione cresce col tempo, quindi si parte da _first
##   (primo oggetto che può essere ancora visibile) e ci si ferma alla prima nota oltre la cima;
## - effetti di colpo e popup di giudizio: piccoli "pool" fissi (array per colonna), niente allocazioni.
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

# --- campi aggiuntivi (non nel contratto) ---
## Rate della canzone: la finestra visibile in ms-mappa è tempo_a_schermo × rate.
var rate: float = 1.0
## Combo attuale (copertura di FADE_IN/HIDDEN/FLASHLIGHT e numero al centro dello stage).
var combo: int = 0
## Colonne imposte dal layout touch (x e larghezza in coordinate locali). Vuoto = dalla skin.
var columns_override: Array[Rect2] = []
## Mostra il numero della combo nello stage.
var show_combo: bool = true

const KEYS := 4
# chiavi delle texture precalcolate (niente stringhe create durante il disegno)
const NOTE_KEY: Array[String] = ["note0", "note1", "note2", "note3"]
const HEAD_KEY: Array[String] = ["noteH0", "noteH1", "noteH2", "noteH3"]
const BODY_KEY: Array[String] = ["noteL0", "noteL1", "noteL2", "noteL3"]
const TAIL_KEY: Array[String] = ["noteT0", "noteT1", "noteT2", "noteT3"]
const KEY_KEY: Array[String] = ["key0", "key1", "key2", "key3"]
const KEYD_KEY: Array[String] = ["keyD0", "keyD1", "keyD2", "keyD3"]
const FADE_LEN := 0.08            # sfumatura delle coperture, frazione dell'altezza
const FLASH_USEC := 160000        # durata del bagliore di colpo
const POPUP_USEC := 450000        # durata del popup di giudizio

var _mapper: ScrollMapper
var _mapper_constant: bool = false
var _head_pos := PackedFloat64Array()
var _tail_pos := PackedFloat64Array()
var _bar_pos := PackedFloat64Array()
var _first: int = 0
var _first_bar: int = 0
var _last_time: float = -INF
var _last_cut: float = -1.0

# geometria del frame (riusata, niente allocazioni)
var _col_x := PackedFloat32Array([0, 0, 0, 0])
var _col_w := PackedFloat32Array([0, 0, 0, 0])
var _stage_x: float = 0.0
var _stage_w: float = 0.0
var _hit_y: float = 0.0
var _note_h: float = 10.0
var _window: float = 500.0
var _pos_now: float = 0.0

# effetti (pool fisso per colonna) e popup del giudizio
var _flash_usec := PackedInt64Array([0, 0, 0, 0])
var _flash_long := PackedByteArray([0, 0, 0, 0])
var _popup_j: int = -1
var _popup_usec: int = 0
var _combo_shown: int = -1
var _combo_text: String = ""

# buffer riusati per i poligoni sfumati
var _quad := PackedVector2Array([Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO])
var _quad_col := PackedColorArray([Color.WHITE, Color.WHITE, Color.WHITE, Color.WHITE])
var _font: Font


func _ready() -> void:
	_font = get_theme_default_font()
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func set_beatmap(b: BeatmapData) -> void:
	beatmap = b
	_rebuild()
	queue_redraw()


func set_time(ms: float) -> void:
	time_ms = ms
	queue_redraw()


## Da chiamare per ogni giudizio (bagliore sulla colonna e popup). Ignorato in anteprima.
func on_judged(e: HitEvent) -> void:
	if preview_mode or not Judgement.is_basic(e.judgement):
		return
	var now: int = Time.get_ticks_usec()
	_popup_j = e.judgement
	_popup_usec = now
	if e.judgement != Judgement.Type.MISS and e.lane >= 0 and e.lane < KEYS:
		_flash_usec[e.lane] = now
		var o: HitObjectData = beatmap.hit_objects[e.object_index] if beatmap != null and e.object_index >= 0 and e.object_index < beatmap.hit_objects.size() else null
		_flash_long[e.lane] = 1 if (o != null and o.kind == HitObjectData.Kind.HOLD and not e.is_tail) else 0


## Ricomincia (practice, riprova): azzera effetti e puntatori.
func reset_effects() -> void:
	_flash_usec.fill(0)
	_popup_j = -1
	_first = 0
	_first_bar = 0
	_last_time = -INF


# ------------------------------------------------------------------ preparazione

func _skin() -> SkinConfig:
	if skin == null:
		skin = SkinLoader.builtin()
	return skin


## Precalcola le posizioni integrate di teste, code e barline (una volta per mappa).
func _rebuild() -> void:
	_first = 0
	_first_bar = 0
	_last_time = -INF
	_head_pos.resize(0)
	_tail_pos.resize(0)
	_bar_pos.resize(0)
	if beatmap == null:
		_mapper = null
		return
	_mapper_constant = ModId.Id.CONSTANT_SPEED in visual_mods
	_last_cut = _skin().ln_visual_cut_ms
	_mapper = ScrollMapper.for_mania(beatmap, _mapper_constant)
	var n: int = beatmap.hit_objects.size()
	_head_pos.resize(n)
	_tail_pos.resize(n)
	for i in n:
		var o: HitObjectData = beatmap.hit_objects[i]
		_head_pos[i] = _mapper.position_at(o.time_ms)
		if o.kind == HitObjectData.Kind.HOLD:
			# taglio visivo della coda (impostazione utente), mai prima della testa
			var end_t: float = maxf(o.time_ms, o.end_time_ms - _last_cut)
			_tail_pos[i] = _mapper.position_at(end_t)
		else:
			_tail_pos[i] = _head_pos[i]
	var bars: PackedFloat64Array = ScrollMapper.barline_times(beatmap, beatmap.last_object_end_ms() + 2000.0)
	_bar_pos.resize(bars.size())
	for i in bars.size():
		_bar_pos[i] = _mapper.position_at(bars[i])


func _layout() -> void:
	var s: SkinConfig = _skin()
	var k: float = size.y / 480.0
	if columns_override.size() >= KEYS:
		for c in KEYS:
			_col_x[c] = columns_override[c].position.x
			_col_w[c] = columns_override[c].size.x
	elif preview_mode:
		# anteprima: lo stage riempie il rettangolo (senza diventare troppo largo)
		var w: float = minf(size.x / KEYS, size.y * 0.22)
		var x0: float = (size.x - w * KEYS) * 0.5
		for c in KEYS:
			_col_x[c] = x0 + c * w
			_col_w[c] = w
	else:
		var total: float = 0.0
		for c in KEYS:
			_col_w[c] = s.column_width[c] * k * 1.5
			total += _col_w[c] + (s.column_spacing[c] * k if c < KEYS - 1 else 0.0)
		var x: float = (size.x - total) * 0.5
		for c in KEYS:
			_col_x[c] = x
			x += _col_w[c] + (s.column_spacing[c] * k if c < KEYS - 1 else 0.0)
	_stage_x = _col_x[0]
	_stage_w = _col_x[KEYS - 1] + _col_w[KEYS - 1] - _stage_x
	var travel: float = clampf(s.hit_position, 240.0, 480.0) / 480.0
	_hit_y = size.y * travel
	_note_h = clampf(_col_w[0] * 0.3, 6.0, 42.0)
	_window = ScrollMapper.mania_time_on_screen(scroll_speed, s.hit_position) * maxf(0.05, rate)


## y sullo schermo per una posizione integrata p (con UpsideDown capovolge).
func _y(p: float) -> float:
	var y: float = _hit_y - (p - _pos_now) / _window * _hit_y
	return size.y - y if _skin().upside_down else y


# ------------------------------------------------------------------ disegno

func _draw() -> void:
	if size.x < 4.0 or size.y < 4.0:
		return
	var s: SkinConfig = _skin()
	if beatmap != null and (_mapper == null or _mapper_constant != (ModId.Id.CONSTANT_SPEED in visual_mods) or _last_cut != s.ln_visual_cut_ms):
		_rebuild()
	_layout()
	_pos_now = _mapper.position_at(time_ms) if _mapper != null else time_ms
	if time_ms < _last_time - 1.0:
		_first = 0  # tempo tornato indietro (seek, loop A–B)
		_first_bar = 0
	_last_time = time_ms
	var now_usec: int = Time.get_ticks_usec()

	_draw_stage(s)
	if not preview_mode:
		_draw_lane_lights(s)
	_draw_barlines()
	if s.keys_under_notes or s.is_builtin():
		_draw_keys(s)
	_draw_notes(s)
	if s.judgement_line:
		var y: float = size.y - _hit_y if s.upside_down else _hit_y
		draw_line(Vector2(_stage_x, y), Vector2(_stage_x + _stage_w, y), Color(Palette.TEXT_PRIMARY, 0.85), 2.0)
	if not s.keys_under_notes and not s.is_builtin():
		_draw_keys(s)
	if not preview_mode:
		_draw_flashes(s, now_usec)
	_draw_mod_covers()
	if not preview_mode:
		_draw_combo_and_popup(s, now_usec)


func _draw_stage(s: SkinConfig) -> void:
	draw_rect(Rect2(_stage_x, 0, _stage_w, size.y), Color(Palette.BG_CANVAS, 0.9))
	if s.has_texture("stage_left"):
		var t: Texture2D = s.texture("stage_left")
		var w: float = t.get_width() * size.y / maxf(1.0, t.get_height())
		draw_texture_rect(t, Rect2(_stage_x - w, 0, w, size.y), false)
	if s.has_texture("stage_right"):
		var t2: Texture2D = s.texture("stage_right")
		var w2: float = t2.get_width() * size.y / maxf(1.0, t2.get_height())
		draw_texture_rect(t2, Rect2(_stage_x + _stage_w, 0, w2, size.y), false)
	# linee tra le colonne (ColumnLineWidth / ColourColumnLine)
	var k: float = size.y / 480.0
	for i in KEYS + 1:
		var lw: float = s.column_line_width[i] * k if i < s.column_line_width.size() else 0.0
		if lw <= 0.0:
			continue
		var x: float = _col_x[i] if i < KEYS else _col_x[KEYS - 1] + _col_w[KEYS - 1]
		draw_rect(Rect2(x - lw * 0.5, 0, maxf(1.0, lw), size.y), s.colour_column_line)


## Illuminazione delle colonne premute: sfumatura dalla linea di giudizio verso l'alto.
func _draw_lane_lights(s: SkinConfig) -> void:
	for c in KEYS:
		if c >= pressed.size() or not pressed[c]:
			continue
		var col: Color = _column_colour(s, c)
		_gradient_rect(Rect2(_col_x[c], _hit_y - size.y * 0.45, _col_w[c], size.y * 0.45),
				Color(col, 0.0), Color(col, 0.22), s.upside_down)


func _draw_barlines() -> void:
	var top_pos: float = _pos_now + _window * 1.05
	var bottom_pos: float = _pos_now - _window * (size.y - _hit_y) / maxf(1.0, _hit_y) - 10.0
	while _first_bar < _bar_pos.size() and _bar_pos[_first_bar] < bottom_pos:
		_first_bar += 1
	var c := Color(Palette.TEXT_MUTED, 0.35)
	for i in range(_first_bar, _bar_pos.size()):
		if _bar_pos[i] > top_pos:
			break
		var y: float = _y(_bar_pos[i])
		draw_line(Vector2(_stage_x, y), Vector2(_stage_x + _stage_w, y), c, 1.0)


func _draw_keys(s: SkinConfig) -> void:
	var down_y: float = _hit_y
	for c in KEYS:
		var is_down: bool = not preview_mode and c < pressed.size() and pressed[c]
		var key_tex: Texture2D = s.texture(KEYD_KEY[c]) if is_down and s.has_texture(KEYD_KEY[c]) else s.texture(KEY_KEY[c])
		if key_tex != null:
			# immagine del tasto: larga come la colonna, dal fondo verso l'alto
			var h: float = key_tex.get_height() * _col_w[c] / maxf(1.0, key_tex.get_width())
			var r := Rect2(_col_x[c], size.y - h, _col_w[c], h)
			if s.upside_down:
				r.position.y = 0
			draw_texture_rect(key_tex, r, false)
			continue
		# tasto procedurale: zona sotto la linea + recettore arrotondato
		var col: Color = _column_colour(s, c)
		var area := Rect2(_col_x[c], down_y, _col_w[c], size.y - down_y)
		if s.upside_down:
			area = Rect2(_col_x[c], 0, _col_w[c], size.y - down_y)
		draw_rect(area, Color(Palette.SURFACE_CARD, 0.95))
		var ry: float = (size.y - down_y) if s.upside_down else down_y
		var rec := Rect2(_col_x[c] + 3, ry - _note_h * 0.5, _col_w[c] - 6, _note_h)
		draw_rect(rec, Color(col, 0.55 if is_down else 0.18))
		draw_rect(rec, Color(col, 0.9 if is_down else 0.55), false, 2.0)


func _draw_notes(s: SkinConfig) -> void:
	if beatmap == null or _mapper == null:
		return
	var objs: Array[HitObjectData] = beatmap.hit_objects
	var n: int = objs.size()
	var top_pos: float = _pos_now + _window * 1.1 + _note_h / maxf(1.0, _hit_y) * _window
	var below: float = _window * (size.y - _hit_y + _note_h) / maxf(1.0, _hit_y)
	# avanza _first oltre gli oggetti ormai sotto lo schermo (o colpiti)
	while _first < n and (_tail_pos[_first] < _pos_now - below or _state(_first) == Ruleset.ObjectState.HIT):
		_first += 1
	for i in range(_first, n):
		if _head_pos[i] > top_pos:
			break
		var st: int = _state(i)
		if st == Ruleset.ObjectState.HIT:
			continue
		var o: HitObjectData = objs[i]
		var c: int = clampi(o.column, 0, KEYS - 1)
		var alpha: float = 0.35 if st == Ruleset.ObjectState.MISSED else 1.0
		if o.kind == HitObjectData.Kind.HOLD:
			var head_p: float = _head_pos[i]
			if st == Ruleset.ObjectState.HOLDING:
				head_p = maxf(head_p, _pos_now)  # la testa resta sulla linea mentre si tiene
			if _tail_pos[i] < _pos_now - below:
				continue
			_draw_hold(s, c, head_p, _tail_pos[i], alpha)
		else:
			if _head_pos[i] < _pos_now - below:
				continue
			_draw_note(s, NOTE_KEY[c], c, _y(_head_pos[i]), alpha)


func _state(i: int) -> int:
	return states[i] if i < states.size() else Ruleset.ObjectState.PENDING


func _draw_note(s: SkinConfig, key: String, c: int, y: float, alpha: float) -> void:
	var tex: Texture2D = s.texture(key)
	if tex == null:
		tex = s.texture(NOTE_KEY[c])  # testa/coda senza immagine propria: si usa la nota
	if tex != null:
		var h: float = tex.get_height() * _col_w[c] / maxf(1.0, tex.get_width())
		draw_texture_rect(tex, Rect2(_col_x[c], y - h * 0.5, _col_w[c], h), false, Color(1, 1, 1, alpha))
		return
	# nota procedurale: barra piena col colore della colonna e riflesso chiaro in alto
	var col: Color = _column_colour(s, c)
	var r := Rect2(_col_x[c] + 2, y - _note_h * 0.5, _col_w[c] - 4, _note_h)
	draw_rect(r, Color(col, alpha))
	draw_rect(Rect2(r.position.x, r.position.y, r.size.x, maxf(2.0, _note_h * 0.18)), Color(1, 1, 1, 0.55 * alpha))


func _draw_hold(s: SkinConfig, c: int, head_p: float, tail_p: float, alpha: float) -> void:
	var y_head: float = _y(head_p)
	var y_tail: float = _y(tail_p)
	var top: float = minf(y_head, y_tail)
	var bottom: float = maxf(y_head, y_tail)
	var body_tex: Texture2D = s.texture(BODY_KEY[c])
	if body_tex != null:
		_draw_hold_body_texture(s, c, body_tex, top, bottom, alpha)
	else:
		var col: Color = _column_colour(s, c)
		var inset: float = _col_w[c] * 0.18
		draw_rect(Rect2(_col_x[c] + inset, top, _col_w[c] - inset * 2.0, bottom - top), Color(col, 0.45 * alpha))
		draw_rect(Rect2(_col_x[c] + inset, top, 2.0, bottom - top), Color(col, 0.9 * alpha))
		draw_rect(Rect2(_col_x[c] + _col_w[c] - inset - 2.0, top, 2.0, bottom - top), Color(col, 0.9 * alpha))
	# coda e testa
	if s.has_texture(TAIL_KEY[c]):
		_draw_note(s, TAIL_KEY[c], c, y_tail, alpha)
	elif not s.has_texture(NOTE_KEY[c]):
		var col2: Color = _column_colour(s, c)
		draw_rect(Rect2(_col_x[c] + _col_w[c] * 0.18, y_tail - 2.0, _col_w[c] * 0.64, 4.0), Color(col2, alpha))
	_draw_note(s, HEAD_KEY[c], c, y_head, alpha)


## Corpo LN da texture: NoteBodyStyle 0 = stirato, 1 = ripetuto dalla coda, 2 = ripetuto dalla testa.
## Se lo scaler sicuro ha ritagliato una fascia trasparente (Percy LN), il corpo viene accorciato
## dal lato della coda della stessa quantità, così l'aspetto resta quello della skin originale.
func _draw_hold_body_texture(s: SkinConfig, c: int, tex: Texture2D, top: float, bottom: float, alpha: float) -> void:
	var key: String = BODY_KEY[c]
	var meta: Dictionary = (s.raw.get("_ln_meta", {}) as Dictionary).get(key, {})
	var w: float = _col_w[c]
	var tint := Color(1, 1, 1, alpha)
	var tail_at_top: bool = not s.upside_down
	if s.note_body_style == 0:
		if not meta.is_empty():
			var frac: float = float(meta["cut_px"]) / maxf(1.0, float(meta["orig_h"]))
			var cut: float = (bottom - top) * frac
			if tail_at_top:
				top += cut
			else:
				bottom -= cut
		if bottom > top:
			draw_texture_rect(tex, Rect2(_col_x[c], top, w, bottom - top), false, tint)
		return
	# ripetuto: altezza di un pezzo = altezza immagine (riportata all'originale) × scala colonna
	var scale: float = w / maxf(1.0, float(meta.get("orig_w", tex.get_width())))
	var tile_h: float = tex.get_height() * float(meta.get("y_scale", 1.0)) * scale
	if not meta.is_empty():
		var cut_px: float = float(meta["cut_px"]) * scale
		if tail_at_top:
			top += cut_px
		else:
			bottom -= cut_px
	if bottom <= top or tile_h < 1.0:
		return
	var from_tail: bool = s.note_body_style == 1
	var y: float = top if (from_tail == tail_at_top) else bottom
	var dir: float = 1.0 if (from_tail == tail_at_top) else -1.0
	var guard: int = 0
	while guard < 256:
		guard += 1
		var seg_top: float = y if dir > 0.0 else y - tile_h
		var seg_bottom: float = seg_top + tile_h
		var clip_top: float = maxf(seg_top, top)
		var clip_bottom: float = minf(seg_bottom, bottom)
		if clip_bottom <= clip_top:
			break
		var th: float = tex.get_height()
		var src := Rect2(0, (clip_top - seg_top) / tile_h * th, tex.get_width(), (clip_bottom - clip_top) / tile_h * th)
		draw_texture_rect_region(tex, Rect2(_col_x[c], clip_top, w, clip_bottom - clip_top), src, tint)
		y += dir * tile_h


func _draw_flashes(s: SkinConfig, now_usec: int) -> void:
	for c in KEYS:
		var age: int = now_usec - _flash_usec[c]
		var holding: bool = _flash_long[c] == 1 and c < pressed.size() and pressed[c]
		if _flash_usec[c] == 0 or (age > FLASH_USEC and not holding):
			continue
		var f: float = 1.0 if holding else 1.0 - float(age) / FLASH_USEC
		var y: float = size.y - _hit_y if s.upside_down else _hit_y
		var tex: Texture2D = s.texture("lighting_l" if holding else "lighting_n")
		if tex != null:
			var sz: float = _col_w[c] * 1.6
			draw_texture_rect(tex, Rect2(_col_x[c] + _col_w[c] * 0.5 - sz * 0.5, y - sz * 0.5, sz, sz), false, Color(1, 1, 1, f))
			continue
		var col: Color = _column_colour(s, c)
		_gradient_rect(Rect2(_col_x[c], y - size.y * 0.18, _col_w[c], size.y * 0.18), Color(col, 0.0), Color(col, 0.55 * f), s.upside_down)
		draw_rect(Rect2(_col_x[c] + 2, y - _note_h * 0.5, _col_w[c] - 4, _note_h), Color(1, 1, 1, 0.5 * f))


## Coperture delle mod visive (sopra le note, sotto HUD e popup).
func _draw_mod_covers() -> void:
	var progress: float = clampf(combo / 500.0, 0.0, 1.0)
	var cover_c := Palette.BG_CANVAS
	var fade: float = size.y * FADE_LEN
	var top_y: float = 0.0
	if ModId.Id.FADE_IN in visual_mods:
		# copertura dall'alto: dal 20% al 70% della corsia raggiunti 500 di combo
		var h: float = _hit_y * lerpf(0.2, 0.7, progress)
		draw_rect(Rect2(_stage_x, top_y, _stage_w, maxf(0.0, h - fade)), cover_c)
		_gradient_rect(Rect2(_stage_x, h - fade, _stage_w, fade), Color(cover_c, 0.0), cover_c, false)
	if ModId.Id.HIDDEN in visual_mods:
		# copertura dal basso: le note spariscono prima della linea
		var h2: float = _hit_y * lerpf(0.2, 0.55, progress)
		var y0: float = _hit_y - h2
		_gradient_rect(Rect2(_stage_x, y0, _stage_w, fade), cover_c, Color(cover_c, 0.0), false)
		draw_rect(Rect2(_stage_x, y0 + fade, _stage_w, maxf(0.0, _hit_y - y0 - fade)), cover_c)
	if ModId.Id.FLASHLIGHT in visual_mods:
		# si vede solo una fascia sopra la linea, più stretta con la combo
		var band: float = _hit_y * lerpf(0.42, 0.28, clampf(combo / 200.0, 0.0, 1.0))
		var y1: float = _hit_y - band
		draw_rect(Rect2(_stage_x, 0, _stage_w, maxf(0.0, y1 - fade)), cover_c)
		_gradient_rect(Rect2(_stage_x, y1 - fade, _stage_w, fade), Color(cover_c, 0.0), cover_c, false)


func _draw_combo_and_popup(s: SkinConfig, now_usec: int) -> void:
	if _font == null:
		return
	var k: float = size.y / 480.0
	if show_combo and combo >= 2:
		if combo != _combo_shown:
			_combo_shown = combo
			_combo_text = str(combo)
		var fs: int = int(clampf(_stage_w * 0.16, 18.0, 72.0))
		var cy: float = s.combo_position * k
		draw_string(_font, Vector2(_stage_x, cy), _combo_text, HORIZONTAL_ALIGNMENT_CENTER, _stage_w, fs, Color(Palette.TEXT_PRIMARY, 0.45))
	if _popup_j < 0:
		return
	var age: int = now_usec - _popup_usec
	if age > POPUP_USEC:
		return
	var f: float = 1.0 - float(age) / POPUP_USEC
	var py: float = s.score_position * k
	var hit_key: String = _hit_texture_key(_popup_j)
	if s.has_texture(hit_key):
		var t: Texture2D = s.texture(hit_key)
		var w: float = minf(_stage_w * 0.8, t.get_width() * k)
		var h: float = t.get_height() * w / maxf(1.0, t.get_width())
		draw_texture_rect(t, Rect2(_stage_x + (_stage_w - w) * 0.5, py - h * 0.5, w, h), false, Color(1, 1, 1, f))
		return
	var grow: float = 1.0 + 0.15 * clampf(float(age) / 80000.0, 0.0, 1.0)
	var fs2: int = int(clampf(_stage_w * 0.12, 16.0, 56.0) * grow)
	draw_string(_font, Vector2(_stage_x, py), Judgement.label(_popup_j as Judgement.Type), HORIZONTAL_ALIGNMENT_CENTER,
			_stage_w, fs2, Color(Palette.judgement_color(_popup_j as Judgement.Type), f))


func _hit_texture_key(j: int) -> String:
	match j:
		Judgement.Type.PERFECT: return "hit300g"
		Judgement.Type.GREAT: return "hit300"
		Judgement.Type.GOOD: return "hit200"
		Judgement.Type.OK: return "hit100"
		Judgement.Type.MEH: return "hit50"
	return "hit0"


## Colore della colonna nella skin procedurale (schema 1-2-2-1 della palette).
func _column_colour(s: SkinConfig, c: int) -> Color:
	if c < s.column_colours.size():
		return s.column_colours[c]
	return Palette.ACCENT_MANIA


## Rettangolo con sfumatura verticale (colore in alto -> colore in basso), con buffer riusati.
func _gradient_rect(r: Rect2, c_top: Color, c_bottom: Color, flip: bool) -> void:
	if r.size.y <= 0.0 or r.size.x <= 0.0:
		return
	var rr: Rect2 = r
	var top: Color = c_top
	var bottom: Color = c_bottom
	if flip:
		rr.position.y = size.y - r.end.y
		top = c_bottom
		bottom = c_top
	_quad[0] = rr.position
	_quad[1] = Vector2(rr.end.x, rr.position.y)
	_quad[2] = rr.end
	_quad[3] = Vector2(rr.position.x, rr.end.y)
	_quad_col[0] = top
	_quad_col[1] = top
	_quad_col[2] = bottom
	_quad_col[3] = bottom
	draw_polygon(_quad, _quad_col)
