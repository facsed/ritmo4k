## Geometria dei playfield con skin sintetiche (senza disegnare: il renderer headless è finto).
## Controlla che i playfield usino davvero i valori della skin: colonne, quote capovolte, tasti,
## corpi Percy, Tamburo; e che l'API pubblica usata dagli altri agenti resti invariata.
extends TestCase

const Fixtures := preload("res://tests/unit/render/render_skin_fixtures.gd")
const SkinFixtures := preload("res://tests/unit/skin/skin_fixtures.gd")

static var _complete: SkinConfig = null
static var _upside: SkinConfig = null


func _skin_complete() -> SkinConfig:
	if _complete == null:
		_complete = SkinLoader.load_skin_dir(Fixtures.render_complete())
	return _complete


func _skin_upside() -> SkinConfig:
	if _upside == null:
		_upside = SkinLoader.load_skin_dir(Fixtures.render_upside_down())
	return _upside


func _mania(s: SkinConfig, sz: Vector2 = Vector2(1280, 720)) -> ManiaPlayfield:
	var pf := ManiaPlayfield.new()
	pf.skin = s
	pf.size = sz
	pf._update_geometry(s)
	return pf


func test_skin_sintetica_caricata() -> void:
	var s: SkinConfig = _skin_complete()
	assert_not_null(s.spec)
	assert_false(s.pages.is_empty(), "pagine atlas caricate")
	assert_eq(s.frame_count("lighting_n"), 8, "lightingN animato")
	assert_eq(s.frame_count("lighting_l"), 6)
	assert_eq(s.frame_count("note0"), 2, "note animate")
	assert_eq(s.frame_count("taiko_hitcircle_overlay"), 2, "overlay a due fotogrammi")


func test_mania_colonne_e_quote_dalla_skin() -> void:
	var s: SkinConfig = _skin_upside()
	var pf: ManiaPlayfield = _mania(s)
	assert_true(pf._skinned)
	var k: float = 720.0 / 480.0
	assert_almost(pf._col_w[0], 40.0 * k, 0.01, "ColumnWidth della colonna 0")
	assert_almost(pf._col_w[1], 52.0 * k, 0.01, "colonne di larghezza diversa")
	assert_true(pf._upscroll, "UpsideDown")
	assert_almost(pf._line_y, 720.0 - 400.0 * k, 0.01, "linea di giudizio specchiata")
	assert_true(pf._keys_under, "KeysUnderNotes")
	assert_almost(pf._key_rect[0].position.y, 0.0, 0.01, "tasti appoggiati in alto se capovolto")
	assert_eq(pf._body_style[0], 0, "NoteBodyStyle0: stirato")
	assert_eq(pf._body_style[1], 2, "NoteBodyStyle globale 2")
	assert_eq(pf._flip_head[0], 1, "testa ribaltata quando capovolto (default della skin)")
	# WidthForNoteHeightScale 40: l'altezza delle note è la stessa in tutte le colonne
	assert_almost(pf._skin_note_h[0], pf._skin_note_h[1], 0.01)
	pf.free()


func test_mania_skin_normale() -> void:
	var pf: ManiaPlayfield = _mania(_skin_complete())
	var k: float = 720.0 / 480.0
	assert_false(pf._upscroll)
	assert_almost(pf._line_y, 412.0 * k, 0.01)
	assert_almost(pf._score_y, 280.0 * k, 0.01, "ScorePosition della skin")
	assert_almost(pf._stage_x + pf._stage_w * 0.5, 640.0, 0.01, "stage centrato")
	assert_true(pf._lighting_n[0] >= 0 and pf._lighting_l[3] >= 0, "lampi per colonna")
	assert_true(pf._judge_item.has(Judgement.Type.PERFECT), "giudizio PERFECT dalla skin")
	assert_true(pf._items_tex.size() >= 4, "stage left/right/bottom/hint/light")
	pf.free()


func test_mania_colonne_imposte_touch() -> void:
	var pf := ManiaPlayfield.new()
	pf.skin = _skin_complete()
	pf.size = Vector2(1280, 720)
	var cols: Array[Rect2] = []
	for c in 4:
		cols.append(Rect2(300 + c * 170, 0, 170, 720))
	pf.columns_override = cols
	pf._update_geometry(pf.skin)
	assert_almost(pf._col_x[2], 640.0, 0.01, "le zone touch hanno la precedenza")
	assert_almost(pf._col_w[3], 170.0, 0.01)
	assert_false(pf._geometry_changed(pf.skin), "stessa geometria: niente ricalcolo")
	cols[1] = Rect2(470, 0, 150, 720)
	pf.columns_override = cols
	assert_true(pf._geometry_changed(pf.skin), "colonne cambiate: ricalcolo")
	pf.free()


func test_mania_builtin_e_anteprima() -> void:
	var pf := ManiaPlayfield.new()
	pf.size = Vector2(400, 300)
	pf.preview_mode = true
	pf._update_geometry(pf._skin())
	assert_false(pf._skinned, "skin integrata: disegno procedurale")
	assert_true(pf._stage_w <= 400.0 + 0.01, "in anteprima lo stage sta nel rettangolo")
	pf.free()


func test_percy_corpo_intero() -> void:
	var s: SkinConfig = SkinLoader.load_skin_dir(SkinFixtures.skin_percy())
	var pf: ManiaPlayfield = _mania(s)
	var sizes: Dictionary = pf._full_sizes(s)
	assert_almost((sizes["noteL0"] as Vector2).y, 40000.0, 0.5, "il layout vede l'immagine intera, non il ritaglio")
	pf.free()


func test_finestra_dopo_seek() -> void:
	var b := BeatmapData.new()
	var tp := TimingPointData.new()
	b.timing_points.append(tp)
	for i in 200:
		var o := HitObjectData.new()
		o.time_ms = i * 100
		o.end_time_ms = o.time_ms
		o.column = i % 4
		b.hit_objects.append(o)
	b.sort_and_reindex()
	var pf := ManiaPlayfield.new()
	pf.size = Vector2(1280, 720)
	pf.set_beatmap(b)
	pf._update_geometry(pf._skin())
	pf._window = 1000.0
	pf._pos_now = 15000.0
	var w: Vector2 = pf._visible_window()
	var r: Vector2i = PlayfieldMath.visible_range(pf._head_pos, pf._tail_max, w.x, w.y)
	assert_true(r.x > 100 and r.y > r.x, "a 15 s si vedono le note di metà mappa")
	# salto indietro di 12 secondi: la finestra si riposiziona senza stato da azzerare
	pf._pos_now = 3000.0
	w = pf._visible_window()
	var r2: Vector2i = PlayfieldMath.visible_range(pf._head_pos, pf._tail_max, w.x, w.y)
	assert_true(r2.x <= 30 and r2.y >= 30 and r2.y < 100, "dopo il seek: note attorno a 3 s (%s)" % r2)
	pf.free()


func test_tamburo_geometria_skin() -> void:
	var tp := TaikoPlayfield.new()
	tp.skin = _skin_complete()
	tp.size = Vector2(1280, 240)
	tp._layout(tp.skin)
	assert_true(tp._skinned)
	var lane_h: float = tp._lane_h
	assert_almost(tp._rx, lane_h * TaikoSkinSpec.HIT_TARGET_X / TaikoSkinSpec.BAR_HEIGHT, 0.01, "bersaglio a 256/200 della corsia")
	assert_almost(tp._r_small * 2.0, lane_h * TaikoSkinSpec.NOTE_SIZE, 0.01)
	assert_eq(tp._explosion_el.size(), 6)
	assert_not_null(tp._explosion_el[2], "esplosione 300")
	var lanes: int = 0
	for l in tp._drum_lane:
		if l >= 0:
			lanes += 1
	assert_eq(lanes, 4, "quattro metà del tamburo collegate alle corsie")
	tp.free()


func test_api_pubblica_invariata() -> void:
	# usata dal wizard di calibrazione e dall'anteprima del Song Select
	var m := ManiaPlayfield.new()
	for p in ["beatmap", "skin", "preview_mode", "states", "pressed", "columns_override", "time_ms", "scroll_speed", "visual_mods"]:
		assert_true(p in m, "ManiaPlayfield.%s" % p)
	for f in ["set_beatmap", "set_time", "on_judged", "reset_effects", "warm_up"]:
		assert_true(m.has_method(f), "ManiaPlayfield.%s()" % f)
	var t := TaikoPlayfield.new()
	for p in ["beatmap", "skin", "preview_mode", "states", "pressed", "time_ms", "scroll_multiplier", "visual_mods"]:
		assert_true(p in t, "TaikoPlayfield.%s" % p)
	for f in ["set_beatmap", "set_time", "on_judged", "flash_lane", "reset_effects", "warm_up"]:
		assert_true(t.has_method(f), "TaikoPlayfield.%s()" % f)
	m.free()
	t.free()


func test_intro_and_preview_geometry() -> void:
	for rate: float in [0.75, 1.0, 1.5, 2.0]:
		var target := PlayfieldMath.intro_target(10000, 0, rate)
		assert_eq((10000 - target) / rate, 2200.0)
		assert_eq(PlayfieldMath.intro_target(10000, target, rate), -1.0)
		assert_eq(PlayfieldMath.intro_target(500, 0, rate), -1.0)
	var field := _mania(_skin_complete())
	var original := field.stage_bounds()
	var head := field._skin_head_h.duplicate()
	var tail := field._skin_tail_h.duplicate()
	field.preview_mode = true
	assert_eq(field.stage_bounds(), original)
	assert_eq(field._skin_head_h, head)
	assert_eq(field._skin_tail_h, tail)
	field.free()
