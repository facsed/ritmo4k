## Test delle funzioni di layout 4K e Tamburo (logica pura, dimensioni in pixel SD).
extends TestCase

const SIZE := Vector2(1280, 720)


func _item(L: Variant, id: String, column: int = -1) -> SkinDrawItem:
	for it in L.items:
		var item: SkinDrawItem = it
		if item.id == id and (column < 0 or item.column == column):
			return item
	return null


func test_colonne_e_quote_default() -> void:
	var spec: SkinSpec = SkinSpec.from_text("[General]\nVersion: 2.7\n")
	var L: ManiaLayout = ManiaLayout.compute(spec, SIZE, {})
	var k: float = 720.0 / 480.0
	assert_almost(L.col_w[0], 30.0 * k)
	assert_almost(L.stage_rect.size.x, 120.0 * k)
	assert_almost(L.stage_rect.get_center().x, 640.0, 0.01, "stage centrato")
	assert_almost(L.hit_y, 402.0 * k)
	assert_almost(L.light_y, 413.0 * k)
	assert_almost(L.score_y, 300.0 * k)
	assert_almost(L.combo_y, 111.0 * k)
	assert_almost(L.px_per_sd, 720.0 / 768.0, 0.0001, "1 pixel SD = 1/1,6 unità 480")
	var L2: ManiaLayout = ManiaLayout.compute(spec, SIZE, {}, false)
	assert_almost(L2.col_x[0], 136.0 * k, 0.01, "non centrato: parte da ColumnStart")


func test_column_spacing_e_linee() -> void:
	var spec: SkinSpec = SkinSpec.from_text("[General]\nVersion: 2.7\n[Mania]\nKeys: 4\nColumnSpacing: 10,0,0\nColumnLineWidth: 2,2,2,2,2\nColour1: 255,0,0,128\n")
	var L: ManiaLayout = ManiaLayout.compute(spec, Vector2(960, 480), {})
	assert_almost(L.col_x[1] - (L.col_x[0] + L.col_w[0]), 10.0, 0.01, "spazio tra colonna 0 e 1")
	var lines: int = 0
	for it in L.items:
		if (it as SkinDrawItem).id == "column_line":
			lines += 1
	# 4 linee sinistre + destra della colonna 0 (spaziata, Version >= 2.4) + destra dell'ultima
	assert_eq(lines, 6)
	var bg: SkinDrawItem = _item(L, "column_bg", 0)
	assert_almost(bg.colour.a, 1.0 - pow(1.0 - 128.0 / 255.0, 2.0), 0.001, "alfa raddoppiata")
	var old: SkinSpec = SkinSpec.from_text("[General]\nVersion: 2.0\n[Mania]\nKeys: 4\nColumnSpacing: 10,0,0\n")
	var L3: ManiaLayout = ManiaLayout.compute(old, Vector2(960, 480), {})
	var lines_old: int = 0
	for it in L3.items:
		if (it as SkinDrawItem).id == "column_line":
			lines_old += 1
	assert_eq(lines_old, 5, "prima della 2.4 niente linea destra sulle colonne spaziate")


func test_note_altezza_da_larghezza() -> void:
	# (a) @2x e SD con la stessa dimensione logica: stessa altezza
	var spec: SkinSpec = SkinSpec.from_text("[General]\nVersion: 2.7\n[Mania]\nKeys: 4\nColumnWidth: 40,40,40,40\n")
	var sizes: Dictionary = {"note0": Vector2(50, 25), "note1": Vector2(50, 25)}
	var L: ManiaLayout = ManiaLayout.compute(spec, Vector2(960, 480), sizes)
	var it: SkinDrawItem = L.note_item(0, 300.0)
	assert_almost(it.rect.size.x, 40.0)
	assert_almost(it.rect.size.y, 20.0, 0.001, "25 × 40 / 50")
	assert_almost(it.rect.end.y, 300.0, 0.001, "bordo inferiore sulla quota della nota")
	assert_false(it.flip_v)
	assert_almost(L.note_item(1, 300.0).rect.size.y, 20.0)


func test_width_for_note_height_scale() -> void:
	# (b) colonne 30/50: l'altezza delle note usa 20, uguale per tutte le colonne
	var spec: SkinSpec = SkinSpec.from_text("[General]\nVersion: 2.5\n[Mania]\nKeys: 4\nColumnWidth: 30,50,50,30\nWidthForNoteHeightScale: 20\n")
	var sizes: Dictionary = {"note0": Vector2(50, 25), "note1": Vector2(50, 25)}
	var L: ManiaLayout = ManiaLayout.compute(spec, Vector2(960, 480), sizes)
	assert_almost(L.note_item(0, 200.0).rect.size.y, 10.0, 0.001, "25 × 20 / 50")
	assert_almost(L.note_item(1, 200.0).rect.size.y, 10.0)
	assert_almost(L.note_item(1, 200.0).rect.size.x, 50.0, 0.001, "larghezza = colonna")
	var spec2: SkinSpec = SkinSpec.from_text("[General]\nVersion: 2.5\n[Mania]\nKeys: 4\nColumnWidth: 30,50,50,30\n")
	var L2: ManiaLayout = ManiaLayout.compute(spec2, Vector2(960, 480), sizes)
	assert_almost(L2.note_item(1, 200.0).rect.size.y, 15.0, 0.001, "senza: colonna più stretta (30)")


func test_capovolta_tasti_sotto_e_stili_corpo() -> void:
	# (c) UpsideDown + KeysUnderNotes + NoteBodyStyle 1 e 2
	var spec: SkinSpec = SkinSpec.from_text("[General]\nVersion: 2.7\n[Mania]\nKeys: 4\nUpsideDown: 1\nKeysUnderNotes: 1\nNoteBodyStyle: 1\nNoteBodyStyle1: 2\nNoteFlipWhenUpsideDown2: 0\n")
	var sizes: Dictionary = {"note0": Vector2(50, 25), "note2": Vector2(50, 25), "noteL0": Vector2(50, 100), "key0": Vector2(50, 100)}
	var L: ManiaLayout = ManiaLayout.compute(spec, Vector2(960, 480), sizes)
	assert_true(L.upscroll)
	assert_almost(L.hit_y, 480.0 - 402.0, 0.001, "linea di giudizio specchiata")
	var n: SkinDrawItem = L.note_item(0, 100.0)
	assert_almost(n.rect.position.y, 100.0, 0.001, "upscroll: bordo superiore sulla quota")
	assert_true(n.flip_v, "NoteFlipWhenUpsideDown predefinito")
	assert_true(n.scale.y < 0.0)
	assert_false(L.note_item(2, 100.0).flip_v, "NoteFlipWhenUpsideDown2: 0")
	var key: SkinDrawItem = _item(L, "key", 0)
	assert_eq(key.z, 50, "KeysUnderNotes: tasti sotto le note (z 50 < 70)")
	assert_almost(key.rect.position.y, 0.0, 0.001, "tasti in alto se capovolto")
	assert_eq(L.body_style(0), ManiaSkinSpec.BodyStyle.REPEAT_TOP)
	assert_eq(L.body_style(1), ManiaSkinSpec.BodyStyle.REPEAT_BOTTOM)
	assert_almost(L.body_tile_height(0), 100.0 * L.col_w[0] / 50.0)
	var b: SkinDrawItem = L.body_item(0, 300.0, 120.0)
	assert_almost(b.rect.position.y, 120.0)
	assert_almost(b.rect.size.y, 180.0)
	var spec_down: SkinSpec = SkinSpec.from_text("[General]\nVersion: 2.7\n[Mania]\nKeys: 4\n")
	var Ld: ManiaLayout = ManiaLayout.compute(spec_down, Vector2(960, 480), sizes)
	assert_eq(_item(Ld, "key", 0).z, 80, "senza KeysUnderNotes i tasti stanno sopra")
	var forced: ManiaLayout = ManiaLayout.compute(spec_down, Vector2(960, 480), sizes, true, 1.0, 1)
	assert_true(forced.upscroll, "scorrimento verso l'alto imposto dal gioco")


func test_coda_ripiega_e_si_ribalta() -> void:
	var spec: SkinSpec = SkinSpec.from_text("[General]\nVersion: 2.7\n")
	var L: ManiaLayout = ManiaLayout.compute(spec, Vector2(960, 480), {"noteH0": Vector2(50, 20), "note0": Vector2(50, 25)})
	var t: SkinDrawItem = L.tail_item(0, 100.0)
	assert_eq(t.key, "noteH0", "coda mancante: testa")
	assert_true(t.flip_v, "verso il basso la coda è ribaltata")
	assert_almost(t.rect.end.y, 100.0, 0.001, "e sporge OLTRE la quota, lontano dalla testa")
	assert_true(t.rect.position.y < 100.0)
	var L2: ManiaLayout = ManiaLayout.compute(spec, Vector2(960, 480), {})
	assert_eq(L2.tail_item(0, 100.0).key, "", "niente immagini: procedurale")
	assert_eq(L2.note_item(0, 100.0).key, "")


func test_elementi_statici_ordine_e_regole() -> void:
	var spec: SkinSpec = SkinSpec.from_text("[General]\nVersion: 2.7\n[Mania]\nKeys: 4\nLightingNWidth: 60,30,30,30\nColourLight1: 10,20,30,0\n")
	var sizes: Dictionary = {"stage_left": Vector2(20, 480), "stage_hint": Vector2(200, 10), "lighting_n": Vector2(100, 100), "stage_light": Vector2(30, 200), "hit300": Vector2(80, 40)}
	var L: ManiaLayout = ManiaLayout.compute(spec, Vector2(768, 768), sizes)
	var prev: int = -1
	for it in L.items:
		assert_true((it as SkinDrawItem).z >= prev, "ordinati per z")
		prev = (it as SkinDrawItem).z
	var left: SkinDrawItem = _item(L, "stage_left")
	assert_almost(left.rect.end.x, L.stage_rect.position.x, 0.001, "a sinistra dello stage")
	assert_almost(left.rect.size.y, 768.0, 0.001, "alto quanto il playfield")
	assert_almost(left.rect.size.x, 20.0, 0.001, "largo quanto l'immagine (px_per_sd = 1 a 768)")
	var hint: SkinDrawItem = _item(L, "stage_hint")
	assert_almost(hint.rect.get_center().y, L.hit_y, 0.001)
	assert_almost(hint.rect.size.y, 10.0 * 0.9 * 1.6025, 0.001)
	var ln0: SkinDrawItem = _item(L, "lighting_n", 0)
	assert_almost(ln0.rect.size.x, 100.0 * 60.0 / 30.0, 0.001, "scala LightingNWidth / 30")
	assert_eq(ln0.blend, SkinDrawItem.Blend.ADD)
	assert_almost(ln0.rect.get_center().y, L.hit_y, 0.001)
	var light: SkinDrawItem = _item(L, "stage_light", 0)
	assert_almost(light.rect.end.y, L.light_y, 0.001, "bordo inferiore a LightPosition")
	assert_almost(light.colour.a, 1.0, 0.001, "alfa 0 nella skin diventa opaca")
	var j: SkinDrawItem = null
	for it in L.items:
		if (it as SkinDrawItem).key == "hit300":
			j = it
	assert_not_null(j)
	assert_almost(j.rect.get_center().y, L.score_y, 0.001)
	assert_almost(j.rect.get_center().x, L.stage_rect.get_center().x, 0.001)


func test_taiko_layout() -> void:
	var spec: SkinSpec = SkinSpec.from_text("[General]\nVersion: 2.7\n")
	var sizes: Dictionary = {
		"taiko_bar_left": Vector2(181, 200), "taiko_bar_right": Vector2(900, 200),
		"taiko_drum_inner": Vector2(90, 200), "taiko_drum_outer": Vector2(90, 200),
		"taiko_hitcircle": Vector2(118, 118), "taiko_hitcircle_overlay": Vector2(118, 118),
		"taiko_roll_middle": Vector2(1, 128), "taiko_roll_end": Vector2(64, 128),
		"taiko_barline": Vector2(4, 175), "taiko_glow": Vector2(200, 200), "approachcircle": Vector2(126, 126),
	}
	var lane := Rect2(0, 100, 1280, 200)
	var L: TaikoLayout = TaikoLayout.compute(spec, lane, sizes)
	assert_almost(L.px_per_sd, 1.0)
	assert_almost(L.hit_target.x, 256.0)
	assert_almost(L.hit_target.y, 200.0)
	assert_almost(L.note_diameter, 95.0)
	assert_almost(L.big_note_diameter, 95.0 / 0.65)
	var note: Array[SkinDrawItem] = L.note_items(500.0, false, false)
	assert_eq(note.size(), 2)
	assert_eq(note[0].colour, spec.taiko.colour_don, "la base è tinta")
	assert_eq(note[1].colour, Color.WHITE, "l'overlay no")
	assert_almost(note[0].rect.size.x, 118.0 * 95.0 / 128.0, 0.001, "sprite pensato per 128")
	var kat: Array[SkinDrawItem] = L.note_items(500.0, true, true)
	assert_eq(kat[0].key, "taiko_hitcircle", "nota grande senza taikobigcircle: ripiego")
	assert_eq(kat[0].colour, spec.taiko.colour_kat)
	var roll: Array[SkinDrawItem] = L.roll_items(400.0, 900.0, false, 1.0)
	assert_almost(roll[0].rect.size.x, 500.0)
	assert_eq(roll[0].colour, spec.taiko.colour_roll_end)
	assert_almost(roll[1].rect.position.x, 900.0, 0.001, "coda attaccata a destra del corpo")
	assert_almost(roll[1].rect.size.x, 64.0 * 95.0 / 128.0, 0.001, "coda 'fit' in altezza")
	var flips: Dictionary = {}
	for it in L.items:
		var item: SkinDrawItem = it
		if item.id.begins_with("drum_"):
			flips[item.id] = item.flip_h
	assert_false(flips["drum_inner_left"])
	assert_true(flips["drum_inner_right"], "metà destra del centro specchiata")
	assert_true(flips["drum_outer_left"], "metà sinistra del bordo specchiata")
	assert_false(flips["drum_outer_right"])
	assert_almost(L.barline_item(700.0).rect.size.y, 200.0 * 0.88)
	var br: SkinDrawItem = _item(L, "bar_right")
	assert_almost(br.rect.position.x, 180.0, 0.001, "la barra destra parte dal bordo del tamburo")


func test_overlay_a_tempo() -> void:
	assert_eq(TaikoLayout.overlay_frame(10, 100.0, 500.0), 0, "sotto 50 di combo fermo")
	assert_eq(TaikoLayout.overlay_frame(60, 100.0, 500.0), 1)
	assert_eq(TaikoLayout.overlay_frame(60, 600.0, 500.0), 0, "alterna ogni battuta")
	assert_eq(TaikoLayout.overlay_frame(200, 300.0, 500.0), 0, "da 150 ogni mezza battuta")
