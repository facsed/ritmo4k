## Campo di gioco 4K, disegnato dentro il proprio rettangolo (Control).
## Usato sia in partita sia, in sola lettura, nell'anteprima del Song Select (preview_mode).
## Interfaccia pubblica CONGELATA (beatmap, skin, set_beatmap, set_time, preview_mode, states,
## pressed, on_judged, columns_override, ...): le aggiunte sono tutte compatibili.
##
## DUE MODI DI DISEGNO
## 1. Skin importata (skin.spec e skin.manifest presenti): geometria da ManiaLayout (colonne, quote,
##    stage, luci, hint, tasti, giudizi), immagini disegnate con draw_texture_rect_region
##    direttamente sulle PAGINE dell'atlas (niente AtlasTexture per frame), fotogrammi animati
##    dagli SkinElement. Gli elementi che la skin non fornisce si disegnano in modo procedurale.
## 2. Skin integrata (procedurale, grafica originale): note, corpi e recettori sono forme SDF di
##    uno shader (SdfBatch, una sola draw call per tutte le forme), effetti additivi e scintille.
##
## STRATI (nodi figli creati da codice, disegnati in quest'ordine sopra il Control):
##   questo nodo  sfondo, colonne, barline, stage, tasti, note con texture (normale)
##   _shapes      forme SDF procedurali (MultiMesh, 1 draw call)
##   _fx          luci, lampi, burst, scintille con CanvasItemMaterial ADDITIVO
##   _top         coperture delle mod, giudizio e combo
## Dentro ogni strato le chiamate sono raggruppate per texture (prima i rettangoli pieni, poi le
## immagini della pagina atlas): il renderer 2D di Godot unisce in un'unica draw call i comandi
## consecutivi con la stessa texture e lo stesso materiale.
##
## FINESTRA ATTIVA: le posizioni integrate (ScrollMapper) di teste e code sono precalcolate e
## crescenti; gli oggetti da considerare si trovano con due ricerche binarie
## (PlayfieldMath.visible_range) senza cursori che avanzano: un salto indietro (seek, loop A–B)
## non richiede di "riposizionare" niente.
## Nessuna allocazione nei percorsi del frame: geometria e chiavi si preparano quando cambiano
## skin, dimensione o colonne.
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
## Anteprima con effetti (autoplay del Song Select): recettori, lampi, combo e giudizi visibili
## anche in preview_mode. I comandi restano in sola lettura.
var preview_effects: bool = false
## Autoplay dell'anteprima: se presente, gli stati degli oggetti si leggono da lui.
var autoplay: PreviewAutoplayController = null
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
## Scintille sui colpi nella skin integrata.
var particles_enabled: bool = true
## Salute della partita (0..1) e se disegnare la barra (della skin o procedurale) accanto allo stage.
var health: float = 1.0
var show_health: bool = false

const KEYS := 4
const FADE_LEN := 0.08            # sfumatura delle coperture, frazione dell'altezza
const FLASH_USEC := 160000        # durata del lampo procedurale
const POPUP_USEC := 450000        # durata del popup di giudizio
const BURST_MAX_USEC := 600000    # limite per le animazioni "una volta" (lightingN)
const NOTE_ALPHA_MISSED := 0.35

# --- mappa precalcolata ---
var _mapper: ScrollMapper
var _mapper_constant: bool = false
var _head_pos := PackedFloat64Array()
var _tail_pos := PackedFloat64Array()
var _tail_max := PackedFloat64Array()   # massimo progressivo delle code (finestra attiva)
var _bar_pos := PackedFloat64Array()
var _last_cut: float = -1.0

# --- geometria (ricalcolata solo quando cambia qualcosa) ---
var _geom_skin: SkinConfig = null
var _geom_size := Vector2.ZERO
var _geom_override := PackedFloat32Array()
var _geom_preview: bool = false
var _skinned: bool = false
var _L: ManiaLayout = null
var _pages: Array[Texture2D] = []
var _dx: float = 0.0                    # spostamento del layout della skin verso le colonne imposte
var _col_x := PackedFloat32Array([0, 0, 0, 0])
var _col_w := PackedFloat32Array([0, 0, 0, 0])
var _stage_x: float = 0.0
var _stage_w: float = 0.0
var _line_y: float = 0.0                # quota della linea di giudizio (già specchiata se capovolto)
var _travel: float = 1.0                # pixel percorsi da una nota nel tempo a schermo
var _upscroll: bool = false
var _note_h: float = 10.0               # altezza nota procedurale
var _window: float = 500.0
var _pos_now: float = 0.0
var _combo_y: float = 0.0
var _score_y: float = 0.0
var _colours: Array[Color] = [Color.WHITE, Color.WHITE, Color.WHITE, Color.WHITE]

# elementi della skin per colonna (null = procedurale)
var _el_note: Array[SkinElement] = [null, null, null, null]
var _el_head: Array[SkinElement] = [null, null, null, null]
var _el_body: Array[SkinElement] = [null, null, null, null]
var _el_tail: Array[SkinElement] = [null, null, null, null]
var _el_key: Array[SkinElement] = [null, null, null, null]
var _el_keyd: Array[SkinElement] = [null, null, null, null]
var _skin_note_h := PackedFloat32Array([0, 0, 0, 0])
var _skin_head_h := PackedFloat32Array([0, 0, 0, 0])
var _skin_tail_h := PackedFloat32Array([0, 0, 0, 0])
var _max_tail_h: float = 0.0
var _combo_digit_h: float = 0.0          # altezza (px SD) delle cifre combo della skin
# distanza quota -> centro di testa e coda (il corpo va da un centro all'altro)
var _head_off := PackedFloat32Array([0, 0, 0, 0])
var _tail_off := PackedFloat32Array([0, 0, 0, 0])
var _embedded_tip := PackedByteArray([0, 0, 0, 0])
var _body_style := PackedInt32Array([0, 0, 0, 0])
var _flip_note := PackedByteArray([0, 0, 0, 0])
var _flip_head := PackedByteArray([0, 0, 0, 0])
var _flip_body := PackedByteArray([0, 0, 0, 0])
var _key_rect: Array[Rect2] = [Rect2(), Rect2(), Rect2(), Rect2()]
var _keyd_rect: Array[Rect2] = [Rect2(), Rect2(), Rect2(), Rect2()]
var _key_flip := PackedByteArray([0, 0, 0, 0])
var _keyd_flip := PackedByteArray([0, 0, 0, 0])
# elementi statici del layout divisi per passata (indici in _L.items)
var _items_rect := PackedInt32Array()      # rettangoli pieni sotto tutto (sfondi e linee)
var _items_tex := PackedInt32Array()       # immagini sotto le note (stage, hint, luci)
var _items_line := PackedInt32Array()      # linea di giudizio procedurale
var _item_el: Array[SkinElement] = []
var _lighting_n: Array[int] = [-1, -1, -1, -1]
var _lighting_l: Array[int] = [-1, -1, -1, -1]
var _judge_item: Dictionary = {}           # Judgement.Type -> indice in _L.items
var _el_lighting_n: SkinElement
var _el_lighting_l: SkinElement
var _el_stage_light: SkinElement
var _barline_colour := Color.WHITE
var _barline_h: float = 1.0
var _keys_under: bool = false

# --- effetti (pool fissi, niente allocazioni) ---
var _flash_usec := PackedInt64Array([0, 0, 0, 0])
var _flash_long := PackedByteArray([0, 0, 0, 0])
var _hold_usec := PackedInt64Array([0, 0, 0, 0])
var _press_usec := PackedInt64Array([0, 0, 0, 0])
var _was_pressed := PackedByteArray([0, 0, 0, 0])
var _release_usec := PackedInt64Array([0, 0, 0, 0])
var _hp_bar := ManiaHealthBar.new()
var _hp_usec: int = 0
var _popup_j: int = -1
var _popup_usec: int = 0
var _combo_fx := ComboText.new()
var _particles := ParticlePool.new(160, 777)
var _last_usec: int = 0
var _warm_frames: int = 0

# buffer riusati
var _quad := PackedVector2Array([Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO])
var _quad_col := PackedColorArray([Color.WHITE, Color.WHITE, Color.WHITE, Color.WHITE])
var _tiles := PackedFloat32Array()
var _band := PackedFloat32Array([0, 0])

# strati
var _shapes: SdfBatch
var _fx: Node2D
var _top: Node2D

static var _soft_dot: Texture2D = null


func _ready() -> void:
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	# le pagine atlas hanno le mipmap: con il filtro "con mipmap" le skin ad alta risoluzione
	# rimpicciolite restano nitide e senza sfarfallio
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_ensure_layers()


func _ensure_layers() -> void:
	if _shapes != null:
		return
	_shapes = SdfBatch.new(384)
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


## Sola lettura senza effetti (anteprima statica).
func _quiet() -> bool:
	return preview_mode and not preview_effects


## Da chiamare per ogni giudizio (bagliore sulla colonna e popup). Ignorato in anteprima.
func on_judged(e: HitEvent) -> void:
	if _quiet() or not Judgement.is_basic(e.judgement):
		return
	var now: int = Time.get_ticks_usec()
	_popup_j = e.judgement
	_popup_usec = now
	if e.judgement != Judgement.Type.MISS and e.lane >= 0 and e.lane < KEYS:
		_flash_usec[e.lane] = now
		var o: HitObjectData = beatmap.hit_objects[e.object_index] if beatmap != null and e.object_index >= 0 and e.object_index < beatmap.hit_objects.size() else null
		var long_head: bool = o != null and o.kind == HitObjectData.Kind.HOLD and not e.is_tail
		_flash_long[e.lane] = 1 if long_head else 0
		if long_head:
			_hold_usec[e.lane] = now
		if particles_enabled and not _skinned:
			_emit_sparks(e.lane, e.judgement)


## Ricomincia (pratica, riprova): azzera gli effetti. Le finestre attive non hanno stato.
func reset_effects() -> void:
	_flash_usec.fill(0)
	_flash_long.fill(0)
	_popup_j = -1
	_particles.clear()
	_combo_fx.reset()
	_was_pressed.fill(0)
	_release_usec.fill(0)
	_hp_bar.snap(health)


## Prepara shader e materiali prima della partita: per qualche frame disegna (invisibili) una
## forma di ogni tipo e un effetto additivo, così la compilazione delle pipeline non capita al
## primo colpo. Con il renderer Mobile di Godot 4.8 le "ubershader" riducono già il problema;
## il riscaldamento elimina anche il primo caricamento delle texture degli effetti.
func warm_up() -> void:
	_warm_frames = 3
	queue_redraw()


# ------------------------------------------------------------------ preparazione

func _skin() -> SkinConfig:
	if skin == null:
		skin = SkinLoader.builtin()
	return skin


## Precalcola le posizioni integrate di teste, code e barline (una volta per mappa).
func _rebuild() -> void:
	_head_pos.resize(0)
	_tail_pos.resize(0)
	_tail_max.resize(0)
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
	_tail_max = PlayfieldMath.prefix_max(_tail_pos)
	var bars: PackedFloat64Array = ScrollMapper.barline_times(beatmap, beatmap.last_object_end_ms() + 2000.0)
	_bar_pos.resize(bars.size())
	for i in bars.size():
		_bar_pos[i] = _mapper.position_at(bars[i])


## True se skin, dimensione, colonne imposte o modalità sono cambiate dall'ultima geometria.
func _geometry_changed(s: SkinConfig) -> bool:
	if s != _geom_skin or size != _geom_size or preview_mode != _geom_preview:
		return true
	if columns_override.size() * 2 != _geom_override.size():
		return true
	for c in columns_override.size():
		if columns_override[c].position.x != _geom_override[c * 2] or columns_override[c].size.x != _geom_override[c * 2 + 1]:
			return true
	return false


func _update_geometry(s: SkinConfig) -> void:
	_geom_skin = s
	_geom_size = size
	_geom_preview = preview_mode
	_geom_override.resize(columns_override.size() * 2)
	for c in columns_override.size():
		_geom_override[c * 2] = columns_override[c].position.x
		_geom_override[c * 2 + 1] = columns_override[c].size.x
	_skinned = s.spec != null and s.manifest != null and not s.pages.is_empty()
	if _skinned:
		_layout_skin(s)
	else:
		_layout_builtin(s)
	_stage_x = _col_x[0]
	_stage_w = _col_x[KEYS - 1] + _col_w[KEYS - 1] - _stage_x


## Colonne imposte dal chiamante o, in anteprima, colonne che riempiono il rettangolo. false = nessuna.
## Solo dimensioni visive. Le zone di input non determinano mai la geometria.
func layout_visual(safe: Rect2) -> void:
	position = safe.position
	size = safe.size
	columns_override = []
	if skin == null or skin.is_builtin() or skin.spec == null:
		var w := minf(size.x / KEYS, size.y * 0.17) if size.x >= size.y else size.x / KEYS
		for i in KEYS:
			columns_override.append(Rect2((size.x - w * KEYS) * 0.5 + i * w, 0, w, size.y))
	queue_redraw()


func stage_bounds() -> Rect2:
	_update_geometry(_skin())
	return Rect2(_stage_x, 0, _stage_w, size.y)


func _forced_columns() -> bool:
	if columns_override.size() >= KEYS:
		for c in KEYS:
			_col_x[c] = columns_override[c].position.x
			_col_w[c] = columns_override[c].size.x
		return true

	return false


func _layout_builtin(s: SkinConfig) -> void:
	_combo_fx.use_skin_digits(null)
	_hp_bar.setup(null)
	_max_tail_h = 0.0
	_L = null
	_pages = []  # non clear(): potrebbe essere l'array delle pagine della skin precedente
	var k: float = size.y / 480.0
	if not _forced_columns():
		var total: float = 0.0
		for c in KEYS:
			_col_w[c] = s.column_width[c] * k * 1.5
			total += _col_w[c] + (s.column_spacing[c] * k if c < KEYS - 1 else 0.0)
		var x: float = (size.x - total) * 0.5
		for c in KEYS:
			_col_x[c] = x
			x += _col_w[c] + (s.column_spacing[c] * k if c < KEYS - 1 else 0.0)
	_upscroll = s.upside_down
	_travel = size.y * clampf(s.hit_position, 240.0, 480.0) / 480.0
	_line_y = size.y - _travel if _upscroll else _travel
	_note_h = clampf(_col_w[0] * 0.3, 6.0, 42.0)
	_combo_y = s.combo_position * k
	_score_y = s.score_position * k
	for c in KEYS:
		_colours[c] = s.column_colours[c] if c < s.column_colours.size() else Palette.ACCENT_MANIA
	_keys_under = true


func _layout_skin(s: SkinConfig) -> void:
	_combo_fx.use_skin_digits(s)
	_hp_bar.setup(s)
	var d0: SkinElement = s.element("combo_d0") if _combo_fx.has_skin_digits() else null
	_combo_digit_h = PlayfieldMath.full_size(d0.first_frame()).y if d0 != null else 0.0
	var m: ManiaSkinSpec = s.spec.mania
	_pages = s.pages
	var sizes: Dictionary = _full_sizes(s)
	var forced: bool = _forced_columns()
	var width_scale: float = 1.0
	if forced:
		# stesse quote verticali della skin, colonne larghe quanto quelle imposte (touch)
		var skin_total: float = 0.0
		for c in KEYS:
			skin_total += m.column_width[c] + (m.column_spacing[c] if c < KEYS - 1 else 0.0)
		var forced_total: float = _col_x[KEYS - 1] + _col_w[KEYS - 1] - _col_x[0]
		width_scale = forced_total / maxf(1.0, skin_total * size.y / ManiaLayout.REFERENCE_HEIGHT)
	_L = ManiaLayout.compute(s.spec, size, sizes, true, width_scale)
	_dx = 0.0
	if forced:
		_dx = _col_x[0] - _L.col_x[0]
	else:
		for c in KEYS:
			_col_x[c] = _L.col_x[c]
			_col_w[c] = _L.col_w[c]
	_upscroll = _L.upscroll
	_line_y = _L.hit_y
	_travel = m.hit_position * _L.px_per_unit
	_combo_y = _L.combo_y
	_score_y = _L.score_y
	_note_h = clampf(_col_w[0] * 0.3, 6.0, 42.0)
	_keys_under = m.keys_under_notes
	_barline_colour = m.colour_barline
	# BarlineHeight: 0 = nessuna barline (le skin la usano per nasconderle)
	_barline_h = maxf(1.0, m.barline_height * _L.px_per_unit) if m.barline_height > 0.0 else 0.0
	for c in KEYS:
		_colours[c] = s.column_colours[c] if c < s.column_colours.size() else Palette.ACCENT_MANIA
		_el_note[c] = s.element("note%d" % c)
		var head_key: String = _L.resolve(["noteH%d" % c, "note%d" % c])
		var tail_key: String = _L.resolve(["noteT%d" % c, "noteH%d" % c, "note%d" % c])
		_el_head[c] = s.element(head_key) if head_key != "" else null
		_el_tail[c] = s.element(tail_key) if tail_key != "" else null
		_el_body[c] = s.element("noteL%d" % c)
		_skin_note_h[c] = _L.note_height(c, "note%d" % c)
		_skin_head_h[c] = _L.note_height(c, head_key) if head_key != "" else 0.0
		_skin_tail_h[c] = _L.note_height(c, tail_key) if tail_key != "" else 0.0
		_max_tail_h = _skin_tail_h[c] if c == 0 else maxf(_max_tail_h, _skin_tail_h[c])
		# testa con immagine: appoggiata sulla quota, centro a metà altezza; testa procedurale: già
		# centrata. Coda vuota (PNG trasparente) o assente: il corpo arriva fino alla quota.
		_head_off[c] = _skin_head_h[c] * 0.5 if _el_head[c] != null else 0.0
		var tf: SkinFrame = _el_tail[c].first_frame() if _el_tail[c] != null else null
		_tail_off[c] = _skin_tail_h[c] * 0.5 if tf != null and not tf.empty else 0.0
		var bf: SkinFrame = _el_body[c].first_frame() if _el_body[c] != null else null
		_embedded_tip[c] = int(tf != null and tf.empty and bf != null and PlayfieldMath.has_body_cap(bf))
		if tf != null and not tf.empty and bf != null and PlayfieldMath.has_body_cap(bf):
			# Sovrapponi l'attacco trasparente del corpo alla coda separata.
			_tail_off[c] = _skin_tail_h[c]
		if _embedded_tip[c]:
			# Il recettore conserva l'altezza nativa anche quando il riquadro
			# restringe le colonne. Mantieni i centri sulla stessa quota.
			_head_off[c] *= _L.px_per_unit / _L.px_per_unit_x
			_tail_off[c] = _head_off[c]
			_max_tail_h = maxf(_max_tail_h, _tail_off[c])
		_body_style[c] = _L.body_style(c)

		_flip_note[c] = 1 if _upscroll and m.note_flip_column[c] else 0
		_flip_head[c] = 1 if _upscroll and m.note_flip_head[c] else 0
		_flip_body[c] = 1 if _upscroll and m.note_flip_body[c] else 0
		var ki: SkinDrawItem = _L.key_item(c, false)
		var kd: SkinDrawItem = _L.key_item(c, true)
		_el_key[c] = s.element(ki.key) if ki.key != "" else null
		_el_keyd[c] = s.element(kd.key) if kd.key != "" else null
		_key_rect[c] = _shift(ki.rect)
		_keyd_rect[c] = _shift(kd.rect)
		_key_flip[c] = 1 if ki.flip_v else 0
		_keyd_flip[c] = 1 if kd.flip_v else 0
	_el_lighting_n = s.element("lighting_n")
	_el_lighting_l = s.element("lighting_l")
	if m.light_disabled("LightingN"):
		_el_lighting_n = null
	if m.light_disabled("LightingL"):
		_el_lighting_l = null
	_el_stage_light = s.element("stage_light")
	# passate degli elementi statici
	_items_rect.resize(0)
	_items_tex.resize(0)
	_items_line.resize(0)
	_item_el.resize(_L.items.size())
	_judge_item.clear()
	for c in KEYS:
		_lighting_n[c] = -1
		_lighting_l[c] = -1
	for i in _L.items.size():
		var it: SkinDrawItem = _L.items[i]
		_item_el[i] = s.element(it.key) if it.key != "" else null
		match it.id:
			"column_bg", "column_line":
				_items_rect.append(i)
			"stage_left", "stage_right", "stage_bottom", "stage_hint", "stage_light":
				if it.id != "stage_light" or not m.light_disabled("StageLight"):
					_items_tex.append(i)
			"judgement_line":
				_items_line.append(i)
			"lighting_n":
				if not m.light_disabled("LightingN"):
					_lighting_n[it.column] = i
			"lighting_l":
				_lighting_l[it.column] = i
			"judgement":
				# senza immagine (key "") il giudizio si scrive come testo alla stessa quota
				if it.key != "":
					_judge_item[_judgement_for_key(it.key)] = i


## Dimensioni SD degli elementi per il layout: per i corpi Percy si usa l'immagine INTERA
## (con la fascia trasparente tolta), così altezze e ripetizioni sono quelle della skin originale.
func _full_sizes(s: SkinConfig) -> Dictionary:
	var out: Dictionary = s.manifest.sd_sizes()
	for k in s.manifest.elements:
		var e: SkinElement = s.manifest.elements[k]
		var f: SkinFrame = e.first_frame()
		if f != null and not f.percy.is_empty():
			out[k] = PlayfieldMath.full_size(f)
	return out


func _judgement_for_key(key: String) -> int:
	match key:
		"hit300g": return Judgement.Type.PERFECT
		"hit300": return Judgement.Type.GREAT
		"hit200": return Judgement.Type.GOOD
		"hit100": return Judgement.Type.OK
		"hit50": return Judgement.Type.MEH
		"hit0": return Judgement.Type.MISS
	return -1


func _shift(r: Rect2) -> Rect2:
	return Rect2(r.position.x + _dx, r.position.y, r.size.x, r.size.y)


## y sullo schermo per una posizione integrata p.
func _y(p: float) -> float:
	var dist: float = (p - _pos_now) / _window * _travel
	return _line_y + dist if _upscroll else _line_y - dist


# ------------------------------------------------------------------ disegno

func _update_scroll(hp: float) -> void:
	_window = ScrollMapper.mania_time_on_screen(scroll_speed, hp) * maxf(0.05, rate)
	_pos_now = _mapper.position_at(time_ms) if _mapper != null else time_ms


func _draw() -> void:
	if size.x < 4.0 or size.y < 4.0:
		return
	_ensure_layers()
	var s: SkinConfig = _skin()
	if beatmap != null and (_mapper == null or _mapper_constant != (ModId.Id.CONSTANT_SPEED in visual_mods) or _last_cut != s.ln_visual_cut_ms):
		_rebuild()
	if _geometry_changed(s):
		_update_geometry(s)
	var hp: float = s.spec.mania.hit_position if _skinned else s.hit_position
	_update_scroll(hp)
	var now_usec: int = Time.get_ticks_usec()
	var dt_ms: float = clampf((now_usec - _last_usec) / 1000.0, 0.0, 100.0) if _last_usec > 0 else 0.0
	_last_usec = now_usec
	_track_presses(now_usec)
	_shapes.begin()
	_shapes.set_anim_time(time_ms / 1000.0)
	if _skinned:
		_draw_skinned(s, now_usec)
	else:
		_draw_builtin(s, now_usec)
	if _warm_frames > 0:
		_warm_frames -= 1
		for shape in [SdfBatch.Shape.NOTE, SdfBatch.Shape.BODY, SdfBatch.Shape.RECEPTOR]:
			_shapes.add(shape, Vector2(4, 4), Vector2(2, 2), Color(1, 1, 1, 0.0), 0.0)
	_shapes.commit()
	if not _quiet() and _particles.alive_count() > 0:
		_particles.update(dt_ms)
	_fx.queue_redraw()
	_top.queue_redraw()


func _track_presses(now_usec: int) -> void:
	for c in KEYS:
		var down: bool = not _quiet() and c < pressed.size() and pressed[c]
		if down and _was_pressed[c] == 0:
			_press_usec[c] = now_usec
		elif not down and _was_pressed[c] == 1:
			_release_usec[c] = now_usec
		_was_pressed[c] = 1 if down else 0


func _is_down(c: int) -> bool:
	return _was_pressed[c] == 1


func _state(i: int) -> int:
	if autoplay != null:
		# anteprima: lo stato lo tiene l'autoplay (letto, mai copiato: niente allocazioni)
		return autoplay.states[i] if i < autoplay.states.size() else Ruleset.ObjectState.PENDING
	return states[i] if i < states.size() else Ruleset.ObjectState.PENDING


## Posizioni (integrate) visibili: sopra la cima e sotto la linea fino al bordo opposto.
func _visible_window() -> Vector2:
	# le code sporgono oltre la loro quota: margine almeno pari alla coda più alta
	var margin_px: float = maxf(maxf(_note_h, 64.0), _max_tail_h)
	var ahead: float = (_travel + margin_px) / maxf(1.0, _travel) * _window
	var behind: float = (size.y - _travel + margin_px) / maxf(1.0, _travel) * _window
	return Vector2(_pos_now - behind, _pos_now + ahead)


# ------------------------------------------------------------------ skin integrata

func _draw_builtin(s: SkinConfig, now_usec: int) -> void:
	# 1) rettangoli pieni (una draw call): sfondo, colonne, zona tasti, barline, linea
	draw_rect(Rect2(_stage_x, 0, _stage_w, size.y), Color(Palette.BG_CANVAS, 0.9))
	for c in KEYS:
		draw_rect(Rect2(_col_x[c], 0, _col_w[c], size.y), Color(_colours[c], 0.035 + 0.03 * float(c % 2)))
	var k: float = size.y / 480.0
	for i in KEYS + 1:
		var lw: float = s.column_line_width[i] * k * 0.5 if i < s.column_line_width.size() else 0.0
		if lw <= 0.0:
			continue
		var x: float = _col_x[i] if i < KEYS else _col_x[KEYS - 1] + _col_w[KEYS - 1]
		draw_rect(Rect2(x - lw * 0.5, 0, maxf(1.0, lw), size.y), Color(s.colour_column_line, s.colour_column_line.a * 0.6))
	_draw_barlines_rect(Color(Palette.TEXT_MUTED, 0.30), 1.0)
	var key_area := Rect2(_stage_x, _line_y, _stage_w, size.y - _line_y)
	if _upscroll:
		key_area = Rect2(_stage_x, 0, _stage_w, _line_y)
	draw_rect(key_area, Color(Palette.SURFACE_CARD, 0.92))
	if s.judgement_line:
		draw_rect(Rect2(_stage_x, _line_y - 1.0, _stage_w, 2.0), Color(Palette.TEXT_PRIMARY, 0.55))
	# 2) forme SDF: recettori, poi corpi, poi note (in quest'ordine dentro il MultiMesh)
	for c in KEYS:
		var glow: float = 0.0
		if not _quiet():
			if _is_down(c):
				glow = 0.8
			var age: int = now_usec - _flash_usec[c]
			if _flash_usec[c] > 0 and age < FLASH_USEC:
				glow = maxf(glow, 1.0 - float(age) / FLASH_USEC)
		var rec := Rect2(_col_x[c] + 4.0, _line_y - _note_h * 0.5, _col_w[c] - 8.0, _note_h)
		_shapes.add_rect(SdfBatch.Shape.RECEPTOR, rec, _colours[c], glow)
	if beatmap == null or _mapper == null:
		return
	var win: Vector2 = _visible_window()
	var r: Vector2i = PlayfieldMath.visible_range(_head_pos, _tail_max, win.x, win.y)
	var objs: Array[HitObjectData] = beatmap.hit_objects
	# corpi prima delle teste, così una testa non viene mai coperta dal corpo della nota seguente
	for i in range(r.x, r.y):
		var o: HitObjectData = objs[i]
		if o.kind != HitObjectData.Kind.HOLD or _tail_pos[i] < win.x:
			continue
		var st: int = _state(i)
		if st == Ruleset.ObjectState.HIT:
			continue
		var c: int = clampi(o.column, 0, KEYS - 1)
		var tint: Color = PlayfieldMath.ln_body_tint(st)
		var head_p: float = maxf(_head_pos[i], _pos_now) if st == Ruleset.ObjectState.HOLDING else _head_pos[i]
		var y_head: float = _y(head_p)
		var y_tail: float = _y(_tail_pos[i])
		# capsula larga 0,6 volte la testa, da centro testa a centro coda (le forme sono centrate)
		var bw: float = (_col_w[c] - 6.0) * PlayfieldMath.BUILTIN_BODY_RATIO
		var top: float = minf(y_head, y_tail)
		var body := Rect2(_col_x[c] + (_col_w[c] - bw) * 0.5, top, bw, absf(y_head - y_tail))
		_shapes.add_rect(SdfBatch.Shape.BODY, body, _colours[c] * tint, 1.0 if st == Ruleset.ObjectState.HOLDING else 0.0)
		# coda: barretta sottile poco più larga del corpo
		var tw: float = bw * 1.25
		var tail := Rect2(_col_x[c] + (_col_w[c] - tw) * 0.5, y_tail - _note_h * 0.18, tw, _note_h * 0.36)
		_shapes.add_rect(SdfBatch.Shape.NOTE, tail, Color(_colours[c] * tint, tint.a * 0.9), 0.0)
	for i in range(r.x, r.y):
		var o2: HitObjectData = objs[i]
		var st2: int = _state(i)
		if st2 == Ruleset.ObjectState.HIT:
			continue
		var head_p2: float = _head_pos[i]
		if o2.kind == HitObjectData.Kind.HOLD:
			if _tail_pos[i] < win.x:
				continue
			if st2 == Ruleset.ObjectState.HOLDING:
				head_p2 = maxf(head_p2, _pos_now)
		elif head_p2 < win.x:
			continue
		var c2: int = clampi(o2.column, 0, KEYS - 1)
		var a2: float = NOTE_ALPHA_MISSED if st2 == Ruleset.ObjectState.MISSED else 1.0
		var y: float = _y(head_p2)
		var nr := Rect2(_col_x[c2] + 3.0, y - _note_h * 0.5, _col_w[c2] - 6.0, _note_h)
		_shapes.add_rect(SdfBatch.Shape.NOTE, nr, Color(_colours[c2], a2), 0.15 if st2 == Ruleset.ObjectState.HOLDING else 0.0)


func _draw_barlines_rect(c: Color, h: float) -> void:
	if _bar_pos.is_empty():
		return
	var win: Vector2 = _visible_window()
	var i0: int = _bar_pos.bsearch(win.x, true)
	var i1: int = _bar_pos.bsearch(win.y, false)
	for i in range(i0, i1):
		var y: float = _y(_bar_pos[i])
		draw_rect(Rect2(_stage_x, y - h * 0.5, _stage_w, h), c)


func _emit_sparks(lane: int, j: int) -> void:
	var n: int = 14 if j == Judgement.Type.PERFECT else (10 if j == Judgement.Type.GREAT else 6)
	var origin := Vector2(_col_x[lane] + _col_w[lane] * 0.5, _line_y)
	var dir: float = PI * 0.5 if _upscroll else -PI * 0.5
	var col: Color = _colours[lane].lerp(Color.WHITE, 0.35)
	if j == Judgement.Type.PERFECT or j == Judgement.Type.GREAT:
		col = Palette.judgement_color(j as Judgement.Type)
	_particles.emit(n, origin, dir, 1.7, size.y * 0.9, 420.0, maxf(4.0, _col_w[lane] * 0.09), col)


# ------------------------------------------------------------------ skin importata

func _draw_skinned(s: SkinConfig, now_usec: int) -> void:
	var items: Array[SkinDrawItem] = _L.items
	# 1) rettangoli pieni (sfondi e linee delle colonne) e barline: stessa texture bianca
	for idx in _items_rect:
		var it: SkinDrawItem = items[idx]
		draw_rect(_shift(it.rect), it.colour)
	if _barline_h > 0.0:
		_draw_barlines_rect(_barline_colour, _barline_h)
	# 2) immagini sotto le note (stage, luci delle colonne, hint): pagina atlas
	for idx in _items_tex:
		var it2: SkinDrawItem = items[idx]
		if it2.id == "stage_light":
			if not _is_down(it2.column):
				continue
			if _item_el[idx] == null:
				# Solo se la skin non disattiva esplicitamente la luce.
				_band_from_line(self, it2.column, size.y * 0.42, Color(it2.colour, 0.38))
				continue
			var elapsed: float = (now_usec - _press_usec[it2.column]) / 1000.0
			_blit(self, _item_el[idx], PlayfieldMath.frame_at(_item_el[idx], elapsed), _shift(it2.rect), false, it2.flip_v, it2.colour)
			continue
		if _item_el[idx] != null:
			_blit(self, _item_el[idx], PlayfieldMath.frame_at(_item_el[idx], time_ms), _shift(it2.rect), it2.flip_h, it2.flip_v, it2.colour)
	for idx in _items_line:
		draw_rect(_shift(items[idx].rect), items[idx].colour)
	# 3) tasti sotto le note, note, tasti sopra le note
	if _keys_under:
		_draw_skin_keys(now_usec)
	_draw_skin_notes()
	if not _keys_under:
		_draw_skin_keys(now_usec)


func _draw_skin_keys(now_usec: int) -> void:
	for c in KEYS:
		# il tasto premuto resta disegnato 80 ms dopo il rilascio (LegacyKeyArea.cs)
		var since_release: float = (now_usec - _release_usec[c]) / 1000.0 if _release_usec[c] > 0 else -1.0
		var down: bool = PlayfieldMath.key_down_visible(_is_down(c), since_release)
		var e: SkinElement = _el_keyd[c] if down and _el_keyd[c] != null else _el_key[c]
		var r: Rect2 = _keyd_rect[c] if down and _el_keyd[c] != null else _key_rect[c]
		var flip: bool = (_keyd_flip[c] if down and _el_keyd[c] != null else _key_flip[c]) == 1
		# il layout misura il tasto sulla larghezza della colonna della skin: lo allineiamo alla colonna vera
		r = Rect2(_col_x[c], r.position.y, _col_w[c], r.size.y)
		if e != null:
			var elapsed: float = (now_usec - _press_usec[c]) / 1000.0 if down else time_ms
			_blit(self, e, PlayfieldMath.frame_at(e, elapsed), r, false, flip, Color.WHITE)
		else:
			var area := Rect2(_col_x[c], _line_y, _col_w[c], size.y - _line_y)
			if _upscroll:
				area = Rect2(_col_x[c], 0, _col_w[c], _line_y)
			draw_rect(area, Color(Palette.SURFACE_CARD, 0.95))
			var rec := Rect2(_col_x[c] + 4.0, _line_y - _note_h * 0.5, _col_w[c] - 8.0, _note_h)
			_shapes.add_rect(SdfBatch.Shape.RECEPTOR, rec, _colours[c], 0.8 if down else 0.0)


func _draw_skin_notes() -> void:
	if beatmap == null or _mapper == null:
		return
	var win: Vector2 = _visible_window()
	var r: Vector2i = PlayfieldMath.visible_range(_head_pos, _tail_max, win.x, win.y)
	var objs: Array[HitObjectData] = beatmap.hit_objects
	# corpi e code prima di tutte le teste (z 60/65 < 70 del layout)
	for i in range(r.x, r.y):
		var o: HitObjectData = objs[i]
		if o.kind != HitObjectData.Kind.HOLD or _tail_pos[i] < win.x:
			continue
		var st: int = _state(i)
		if st == Ruleset.ObjectState.HIT:
			continue
		var c: int = clampi(o.column, 0, KEYS - 1)
		var tint: Color = PlayfieldMath.ln_body_tint_legacy(st)
		var head_p: float = maxf(_head_pos[i], _pos_now) if st == Ruleset.ObjectState.HOLDING else _head_pos[i]
		var y_head: float = _y(head_p)
		var y_tail: float = _y(_tail_pos[i])
		var holding_ms: float = (Time.get_ticks_usec() - _hold_usec[c]) / 1000.0 if st == Ruleset.ObjectState.HOLDING else 0.0
		# il corpo va dal centro della testa al centro della coda (estremità coperte dai dischi)
		var span: Vector2 = PlayfieldMath.ln_body_span(y_head, _head_off[c], y_tail, _tail_off[c], _upscroll)
		if PlayfieldMath.ln_body_visible(span, _upscroll):
			_draw_skin_body(c, span.x, span.y, tint, holding_ms)
		_draw_skin_tail(c, y_tail, tint)
	for i in range(r.x, r.y):
		var o2: HitObjectData = objs[i]
		var st2: int = _state(i)
		if st2 == Ruleset.ObjectState.HIT:
			continue
		var p: float = _head_pos[i]
		var is_hold: bool = o2.kind == HitObjectData.Kind.HOLD
		if is_hold:
			if _tail_pos[i] < win.x:
				continue
			if st2 == Ruleset.ObjectState.HOLDING:
				p = maxf(p, _pos_now)
		elif p < win.x:
			continue
		var c2: int = clampi(o2.column, 0, KEYS - 1)
		var tint2 := Color(1, 1, 1, NOTE_ALPHA_MISSED if st2 == Ruleset.ObjectState.MISSED else 1.0)
		_draw_skin_note(c2, _y(p), is_hold, tint2)


## Nota o testa: larga quanto la colonna, bordo inferiore sulla quota (superiore se capovolto).
func _draw_skin_note(c: int, y: float, head: bool, tint: Color) -> void:
	var e: SkinElement = _el_head[c] if head else _el_note[c]
	var h: float = _skin_head_h[c] if head else _skin_note_h[c]
	if e == null or h <= 0.0:
		var nr := Rect2(_col_x[c] + 3.0, y - _note_h * 0.5, _col_w[c] - 6.0, _note_h)
		_shapes.add_rect(SdfBatch.Shape.NOTE, nr, Color(_colours[c], tint.a), 0.0)
		return
	var top: float = y if _upscroll else y - h
	if _embedded_tip[c]:
		top = y + (_head_off[c] if _upscroll else -_head_off[c]) - h * 0.5
	var flip: bool = (_flip_head[c] if head else _flip_note[c]) == 1
	_blit(self, e, PlayfieldMath.frame_at(e, time_ms), Rect2(_col_x[c], top, _col_w[c], h), false, flip, tint)


## Coda: parte dalla quota del rilascio e si estende OLTRE, lontano dalla testa; ribaltata con lo
## scorrimento verso il basso (LegacyHoldNoteTailPiece.cs inverte la direzione della nota).
## Una coda vuota (PNG trasparente, tecnica "Percy") non disegna niente.
func _draw_skin_tail(c: int, y: float, tint: Color) -> void:
	var e: SkinElement = _el_tail[c]
	var h: float = _skin_tail_h[c]
	if e == null or h <= 0.0 or e.first_frame().empty:
		return
	_blit(self, e, PlayfieldMath.frame_at(e, time_ms), PlayfieldMath.ln_tail_rect(_col_x[c], _col_w[c], y, h, _upscroll), false, not _upscroll, tint)


## Corpo LN: NoteBodyStyle 0 = stirato, 1 = ripetuto dalla coda, 2 = ripetuto dalla testa.
func _draw_skin_body(c: int, y_head: float, y_tail: float, tint: Color, holding_ms: float) -> void:
	var top: float = minf(y_head, y_tail)
	var bottom: float = maxf(y_head, y_tail)
	if bottom - top < 0.5:
		return
	var e: SkinElement = _el_body[c]
	if e == null or e.frames.is_empty():
		var bw: float = (_col_w[c] - 6.0) * PlayfieldMath.BUILTIN_BODY_RATIO
		var col: Color = _colours[c] * tint
		_shapes.add_rect(SdfBatch.Shape.BODY, Rect2(_col_x[c] + (_col_w[c] - bw) * 0.5, top, bw, bottom - top), col, 0.0)
		return
	var f: SkinFrame = e.frames[clampi(PlayfieldMath.frame_at(e, holding_ms), 0, e.frames.size() - 1)]
	if f.page < 0 or f.page >= _pages.size():
		return
	var tex: Texture2D = _pages[f.page]
	var flip: bool = _flip_body[c] == 1
	var w: float = _col_w[c]
	if PlayfieldMath.has_body_cap(f):
		var src := Rect2(f.region)
		var pad := float(f.percy.get("tip", 0)) / maxf(1.0, float(f.percy.y_scale)) if _embedded_tip[c] else 0.0
		var cap := minf(bottom - top, w * maxf(1.0, src.size.y * 0.5 - pad) / src.size.x)
		var height := bottom - top - cap
		if height > 0.0:
			# Campiona all'interno della fascia uniforme, lontano dai bordi dell'atlante.
			var strip := Rect2(src.position.x, src.position.y + src.size.y * 0.75, src.size.x, minf(src.size.y * 0.125, height * src.size.x / w))
			draw_texture_rect_region(tex, Rect2(_col_x[c], top if flip else top + cap, w, height), strip, tint)
		src.position.y += pad
		src.size.y = cap * src.size.x / w
		draw_texture_rect_region(tex, Rect2(_col_x[c], bottom - cap if flip else top, w, -cap if flip else cap), src, tint)
		return
	if _body_style[c] == ManiaSkinSpec.BodyStyle.STRETCH:
		var d: Rect2 = PlayfieldMath.content_dest(f, Rect2(_col_x[c], top, w, bottom - top), false, flip)
		draw_texture_rect_region(tex, PlayfieldMath.flipped(d, false, flip), Rect2(f.region), tint)
		return
	var full: Vector2 = PlayfieldMath.full_size(f)
	var tile_h: float = full.y * w / maxf(0.01, full.x)

	var anchor_top: bool = PlayfieldMath.body_anchor_top(_body_style[c], _upscroll)
	# solo i pezzi visibili, con la ripetizione sempre ancorata allo stesso estremo
	var n: int = PlayfieldMath.tile_segments(top, bottom, tile_h, anchor_top, _tiles, 256, -tile_h, size.y + tile_h)
	var cf: Rect2 = PlayfieldMath.content_frac(f)
	var x: float = _col_x[c] + cf.position.x * w
	var cw: float = cf.size.x * w
	for k in n:
		var y0: float = _tiles[k * 4]
		var y1: float = _tiles[k * 4 + 1]
		var v0: float = _tiles[k * 4 + 2]
		var v1: float = _tiles[k * 4 + 3]
		var seg_h: float = y1 - y0
		if flip:
			# immagine ribaltata dentro il pezzo: la riga v del file va a 1 - v
			var src: Rect2 = PlayfieldMath.band_source(f, 1.0 - v1, 1.0 - v0, _band)
			if src.size.y <= 0.0:
				continue
			var dy0: float = y1 - _band[1] * seg_h
			var dy1: float = y1 - _band[0] * seg_h
			draw_texture_rect_region(tex, Rect2(x, dy0, cw, -(dy1 - dy0)), src, tint)
		else:
			var src2: Rect2 = PlayfieldMath.band_source(f, v0, v1, _band)
			if src2.size.y <= 0.0:
				continue
			draw_texture_rect_region(tex, Rect2(x, y0 + _band[0] * seg_h, cw, (_band[1] - _band[0]) * seg_h), src2, tint)


## Disegna un fotogramma dell'atlas nel rettangolo dell'immagine INTERA dst (bordi rifilati
## rimessi al loro posto, ribaltamenti con dimensioni negative). ci = strato su cui disegnare.
func _blit(ci: CanvasItem, e: SkinElement, frame_i: int, dst: Rect2, flip_h: bool, flip_v: bool, col: Color) -> void:
	if e == null or e.frames.is_empty():
		return
	var f: SkinFrame = e.frames[clampi(frame_i, 0, e.frames.size() - 1)]
	if f.page < 0 or f.page >= _pages.size():
		return
	var d: Rect2 = PlayfieldMath.content_dest(f, dst, flip_h, flip_v)
	ci.draw_texture_rect_region(_pages[f.page], PlayfieldMath.flipped(d, flip_h, flip_v), Rect2(f.region), col)


# ------------------------------------------------------------------ effetti additivi

func _draw_fx() -> void:
	if size.x < 4.0 or _quiet():
		return
	var now_usec: int = Time.get_ticks_usec()
	if _warm_frames > 0:
		_fx.draw_texture_rect(_dot(), Rect2(0, 0, 4, 4), false, Color(0, 0, 0, 0))
	if _skinned:
		_draw_fx_skinned(now_usec)
	else:
		_draw_fx_builtin(now_usec)
	# scintille (una texture morbida condivisa: un solo batch)
	if _particles.alive_count() > 0:
		var tex: Texture2D = _dot()
		for i in _particles.capacity:
			if not _particles.is_alive(i):
				continue
			var k: float = _particles.strength(i)
			var sz: float = _particles.size[i] * (0.5 + 0.5 * k)
			_fx.draw_texture_rect(tex, Rect2(_particles.px[i] - sz, _particles.py[i] - sz, sz * 2.0, sz * 2.0), false,
					Color(_particles.colour[i], k))


func _draw_fx_builtin(now_usec: int) -> void:
	# prima tutte le sfumature (poligoni senza texture), poi tutti i bagliori (texture morbida):
	# due batch invece di due per colonna
	for pass_i in 2:
		for c in KEYS:
			var col: Color = _colours[c]
			if pass_i == 0 and _is_down(c):
				_band_from_line(_fx, c, size.y * 0.42, Color(col, 0.20))
			var age: int = now_usec - _flash_usec[c]
			var holding: bool = _flash_long[c] == 1 and _is_down(c)
			if _flash_usec[c] == 0 or (age > FLASH_USEC and not holding):
				continue
			var f: float = 1.0 if holding else 1.0 - float(age) / FLASH_USEC
			if holding:
				f = 0.75 + 0.25 * sin(now_usec / 60000.0)
			if pass_i == 0:
				_band_from_line(_fx, c, size.y * 0.16, Color(col, 0.5 * f))
			else:
				var glow_h: float = _note_h * 2.2
				_fx.draw_texture_rect(_dot(), Rect2(_col_x[c] - _col_w[c] * 0.1, _line_y - glow_h * 0.5, _col_w[c] * 1.2, glow_h), false, Color(col.lerp(Color.WHITE, 0.4), 0.65 * f))


func _draw_fx_skinned(now_usec: int) -> void:
	var items: Array[SkinDrawItem] = _L.items
	for c in KEYS:
		var holding: bool = _flash_long[c] == 1 and _is_down(c)
		if holding and _lighting_l[c] >= 0 and _el_lighting_l != null:
			# LightingL: in loop finché si tiene la nota lunga
			var it: SkinDrawItem = items[_lighting_l[c]]
			var elapsed: float = (now_usec - _hold_usec[c]) / 1000.0
			_blit(_fx, _el_lighting_l, PlayfieldMath.frame_at(_el_lighting_l, elapsed), _lighting_rect(it, c), false, false, Color.WHITE)
			continue
		# niente LightingN sulla testa di una nota lunga: lì c'è LightingL finché la si tiene
		if _flash_usec[c] == 0 or _lighting_n[c] < 0 or _flash_long[c] == 1:
			continue
		var age_ms: float = (now_usec - _flash_usec[c]) / 1000.0
		if _el_lighting_n != null:
			# LightingN (LegacyHitExplosion.cs): riparte dal fotogramma 0, compare in 80 ms, sparisce in 120
			var a: float = PlayfieldMath.lighting_n_alpha(age_ms)
			if a <= 0.0 and age_ms > PlayfieldMath.LIGHTING_FADE_IN_MS:
				continue
			_blit(_fx, _el_lighting_n, PlayfieldMath.frame_at(_el_lighting_n, age_ms), _lighting_rect(items[_lighting_n[c]], c), false, false, Color(1, 1, 1, a))
		elif age_ms < FLASH_USEC / 1000.0:
			var f: float = 1.0 - age_ms * 1000.0 / FLASH_USEC
			_band_from_line(_fx, c, size.y * 0.16, Color(_colours[c], 0.45 * f))


## Rettangolo del lampo centrato sulla colonna vera (il layout lo centra su quella della skin).
func _lighting_rect(it: SkinDrawItem, c: int) -> Rect2:
	var sc: float = _col_w[c] / maxf(1.0, _L.col_w[c])
	var w: float = it.rect.size.x * sc
	var h: float = it.rect.size.y * sc
	return Rect2(_col_x[c] + _col_w[c] * 0.5 - w * 0.5, _line_y - h * 0.5, w, h)


## Texture morbida (cerchio sfumato) condivisa da scintille e bagliori.
static func _dot() -> Texture2D:
	if _soft_dot == null:
		var g := Gradient.new()
		g.set_color(0, Color(1, 1, 1, 1))
		g.set_color(1, Color(1, 1, 1, 0))
		g.add_point(0.35, Color(1, 1, 1, 0.55))
		var t := GradientTexture2D.new()
		t.gradient = g
		t.fill = GradientTexture2D.FILL_RADIAL
		t.fill_from = Vector2(0.5, 0.5)
		t.fill_to = Vector2(1.0, 0.5)
		t.width = 64
		t.height = 64
		_soft_dot = t
	return _soft_dot


# ------------------------------------------------------------------ strato superiore

func _draw_top() -> void:
	if size.x < 4.0:
		return
	_draw_mod_covers()
	if _quiet():
		return
	var now_usec: int = Time.get_ticks_usec()
	if show_health:
		_draw_health(now_usec)
	_draw_combo()
	_draw_popup(now_usec)


## Barra della salute accanto allo stage (della skin o procedurale), sotto combo e giudizi.
func _draw_health(now_usec: int) -> void:
	var dt_ms: float = (now_usec - _hp_usec) / 1000.0 if _hp_usec > 0 else 1000.0
	_hp_usec = now_usec
	_hp_bar.advance(health, dt_ms)
	var px_per_sd: float = _L.px_per_sd if _skinned and _L != null else size.y / 768.0
	_hp_bar.draw(_top, _stage_x + _stage_w, size.y, px_per_sd, time_ms)


## Coperture delle mod visive (sopra le note, sotto giudizio e combo).
func _draw_mod_covers() -> void:
	if visual_mods.is_empty():
		return
	var progress: float = clampf(combo / 500.0, 0.0, 1.0)
	var cover_c := Palette.BG_CANVAS
	var fade: float = size.y * FADE_LEN
	var line: float = _travel  # distanza dal bordo di partenza alla linea (in coordinate "verso il basso")
	if ModId.Id.FADE_IN in visual_mods:
		# copertura dal lato da cui arrivano le note: dal 20% al 70% della corsia a 500 di combo
		var h: float = line * lerpf(0.2, 0.7, progress)
		_cover_band(0.0, maxf(0.0, h - fade), cover_c)
		_cover_fade(h - fade, fade, Color(cover_c, 0.0), cover_c)
	if ModId.Id.HIDDEN in visual_mods:
		# copertura vicino alla linea: le note spariscono prima di arrivare
		var h2: float = line * lerpf(0.2, 0.55, progress)
		var y0: float = line - h2
		# La copertura si ferma al bordo superiore dei recettori: la linea di giudizio resta
		# visibile per intero invece di essere tagliata a metà.
		var cover_end: float = line - _note_h * 0.5
		_cover_fade(y0, fade, cover_c, Color(cover_c, 0.0))
		_cover_band(y0 + fade, maxf(0.0, cover_end - y0 - fade), cover_c)
	if ModId.Id.FLASHLIGHT in visual_mods:
		var band: float = line * lerpf(0.42, 0.28, clampf(combo / 200.0, 0.0, 1.0))
		var y1: float = line - band
		_cover_band(0.0, maxf(0.0, y1 - fade), cover_c)
		_cover_fade(y1 - fade, fade, Color(cover_c, 0.0), cover_c)


## Fascia piena da y (misurata dal lato da cui arrivano le note) per h pixel.
func _cover_band(y: float, h: float, c: Color) -> void:
	if h <= 0.0:
		return
	var yy: float = size.y - y - h if _upscroll else y
	_top.draw_rect(Rect2(_stage_x, yy, _stage_w, h), c)


func _cover_fade(y: float, h: float, c_from: Color, c_to: Color) -> void:
	var yy: float = size.y - y - h if _upscroll else y
	_gradient_rect(_top, Rect2(_stage_x, yy, _stage_w, h), c_from if not _upscroll else c_to, c_to if not _upscroll else c_from, false)


func _draw_combo() -> void:
	if not show_combo:
		return
	var now_usec: int = Time.get_ticks_usec()
	_combo_fx.set_combo(combo, now_usec)
	if _combo_fx.legacy and _L != null:
		# modo fedele: cifre alla loro misura (1 px dell'immagine = altezza/768), opache, a ComboPosition
		var gh: int = maxi(8, roundi(_combo_digit_h * _L.px_per_sd)) if _combo_digit_h > 0.0 else int(clampf(_stage_w * 0.16, 18.0, 72.0))
		_combo_fx.draw(_top, Vector2(_stage_x + _stage_w * 0.5, _combo_y), gh, now_usec, 1.0)
		return
	var fs: int = int(clampf(_stage_w * 0.16, 18.0, 72.0))
	# combo al centro dello stage: un po' trasparente per non coprire le note che passano
	_combo_fx.draw(_top, Vector2(_stage_x + _stage_w * 0.5, _combo_y), fs, now_usec, 0.9 if _skinned else 0.75)


func _draw_popup(now_usec: int) -> void:
	if _popup_j < 0:
		return
	var age: int = now_usec - _popup_usec
	if _skinned and _judge_item.has(_popup_j):
		var it: SkinDrawItem = _L.items[int(_judge_item[_popup_j])]
		var e: SkinElement = _item_el[int(_judge_item[_popup_j])]
		if e != null:
			# giudizio della skin: tempi e scale di LegacyManiaJudgementPiece.cs (220 ms in tutto)
			var age_ms: float = age / 1000.0
			var a: float = PlayfieldMath.legacy_judgement_alpha(age_ms)
			if a <= 0.0 or e.first_frame().empty:
				return
			var miss: bool = _popup_j == Judgement.Type.MISS
			var k: float = PlayfieldMath.legacy_judgement_scale(age_ms, miss)
			var r: Rect2 = _shift(it.rect)
			var c: Vector2 = Vector2(_stage_x + _stage_w * 0.5, r.get_center().y)
			var rot: float = deg_to_rad(PlayfieldMath.legacy_miss_rotation(age_ms, _popup_usec)) if miss else 0.0
			_top.draw_set_transform(c, rot, Vector2(k, k))
			_blit(_top, e, PlayfieldMath.frame_at(e, age_ms), Rect2(-r.size * 0.5, r.size), false, false, Color(1, 1, 1, a))
			_top.draw_set_transform_matrix(Transform2D.IDENTITY)
			return
	if age > POPUP_USEC:
		return
	var f: float = 1.0 - float(age) / POPUP_USEC
	# giudizio testuale con il font della combo: pop 100 ms, poi sfuma; contorno per leggerlo
	# sopra le note. Scala con draw_set_transform: nessuna nuova dimensione di glifi da generare.
	var font: Font = GameTypography.get_combo_font()
	var age_ms2: float = age / 1000.0
	var grow: float = 1.0 + 0.18 * sin(PI * clampf(age_ms2 / 100.0, 0.0, 1.0))
	var fs2: int = int(clampf(_stage_w * 0.11, 16.0, 52.0))
	var a2: float = minf(1.0, f * 2.0)
	var label: String = Judgement.label(_popup_j as Judgement.Type)
	_top.draw_set_transform(Vector2(_stage_x + _stage_w * 0.5, _score_y), 0.0, Vector2(grow, grow))
	var bx: float = -_stage_w * 0.5
	_top.draw_string_outline(font, Vector2(bx, fs2 * 0.36), label, HORIZONTAL_ALIGNMENT_CENTER, _stage_w, fs2, 6, Color(GameTypography.OUTLINE_COLOUR, 0.85 * a2))
	_top.draw_string(font, Vector2(bx, fs2 * 0.36), label, HORIZONTAL_ALIGNMENT_CENTER, _stage_w, fs2, Color(Palette.judgement_color(_popup_j as Judgement.Type), a2))
	_top.draw_set_transform_matrix(Transform2D.IDENTITY)


## Fascia sfumata che parte dalla linea di giudizio (colore pieno lì) e si estende per h pixel
## verso il lato da cui arrivano le note, diventando trasparente.
func _band_from_line(ci: CanvasItem, c: int, h: float, col: Color) -> void:
	var clear := Color(col, 0.0)
	if _upscroll:
		_gradient_rect(ci, Rect2(_col_x[c], _line_y, _col_w[c], h), col, clear, false)
	else:
		_gradient_rect(ci, Rect2(_col_x[c], _line_y - h, _col_w[c], h), clear, col, false)


## Rettangolo con sfumatura verticale (colore in alto -> colore in basso), con buffer riusati.
## flip: scambia i colori e specchia il rettangolo in verticale (stage capovolto).
func _gradient_rect(ci: CanvasItem, r: Rect2, c_top: Color, c_bottom: Color, flip: bool) -> void:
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
	ci.draw_polygon(_quad, _quad_col)
