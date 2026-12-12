## Logica pura del rendering: rettangoli dei fotogrammi dell'atlas, Percy, ripetizione dei corpi
## LN (NoteBodyStyle), finestre attive (anche dopo un salto indietro), fotogrammi delle animazioni.
extends TestCase


func _frame(src: Vector2i, offset: Vector2i, region: Rect2i, scale: float = 1.0) -> SkinFrame:
	var f := SkinFrame.new()
	f.page = 0
	f.source_size = src
	f.offset = offset
	f.region = region
	f.texel_scale = scale
	return f


func test_content_frac_rifilatura() -> void:
	# immagine 100×50, 10 px trasparenti a sinistra e in alto, salvata come 80×30
	var f: SkinFrame = _frame(Vector2i(100, 50), Vector2i(10, 10), Rect2i(200, 300, 80, 30))
	var c: Rect2 = PlayfieldMath.content_frac(f)
	assert_almost(c.position.x, 0.1)
	assert_almost(c.position.y, 0.2)
	assert_almost(c.size.x, 0.8)
	assert_almost(c.size.y, 0.6)
	var d: Rect2 = PlayfieldMath.content_dest(f, Rect2(0, 0, 200, 100))
	assert_true(d.is_equal_approx(Rect2(20, 20, 160, 60)), "pixel salvati rimessi al loro posto")


func test_content_dest_ribaltato() -> void:
	var f: SkinFrame = _frame(Vector2i(100, 50), Vector2i(10, 10), Rect2i(0, 0, 80, 30))
	# ribaltando in verticale la fascia vuota (10 px in alto) finisce in basso: 50-10-30 = 10 px sopra
	var d: Rect2 = PlayfieldMath.content_dest(f, Rect2(0, 0, 100, 50), false, true)
	assert_true(d.is_equal_approx(Rect2(10, 10, 80, 30)), str(d))
	var d2: Rect2 = PlayfieldMath.content_dest(_frame(Vector2i(100, 50), Vector2i(0, 0), Rect2i(0, 0, 80, 40)), Rect2(0, 0, 100, 50), true, true)
	assert_true(d2.is_equal_approx(Rect2(20, 10, 80, 40)), "rifilato a destra e in basso: specchiato a sinistra e in alto")
	var fl: Rect2 = PlayfieldMath.flipped(Rect2(5, 6, 10, 20), true, true)
	assert_eq(fl, Rect2(5, 6, -10, -20), "dimensioni negative, stessa posizione")


func test_full_size_hd_e_percy() -> void:
	var hd: SkinFrame = _frame(Vector2i(100, 50), Vector2i.ZERO, Rect2i(0, 0, 100, 50), 0.5)
	assert_eq(PlayfieldMath.full_size(hd), Vector2(50, 25), "@2x: metà dei pixel")
	# corpo 128×40000 con 39500 righe trasparenti tolte, nessun ridimensionamento
	var p: SkinFrame = _frame(Vector2i(128, 500), Vector2i.ZERO, Rect2i(0, 0, 128, 500))
	p.percy = {"cut_px": 39500, "y_scale": 1.0, "orig_w": 128, "orig_h": 40000}
	assert_eq(PlayfieldMath.full_size(p), Vector2(128, 40000), "Percy: altezza del file originale")
	var c: Rect2 = PlayfieldMath.content_frac(p)
	assert_almost(c.position.y, 39500.0 / 40000.0, 0.00001, "i pixel salvati sono in fondo")
	assert_almost(c.end.y, 1.0, 0.00001)
	# Percy ridimensionato: 2000 righe salvate valgono 4000 originali
	var p2: SkinFrame = _frame(Vector2i(64, 2000), Vector2i.ZERO, Rect2i(0, 0, 64, 2000))
	p2.percy = {"cut_px": 1000, "y_scale": 2.0, "orig_w": 64, "orig_h": 5000}
	assert_eq(PlayfieldMath.full_size(p2), Vector2(64, 2500), "y: texel_scale / y_scale per riga originale")
	var c2: Rect2 = PlayfieldMath.content_frac(p2)
	assert_almost(c2.position.y, 0.2)
	assert_almost(c2.size.y, 0.8)


func test_band_source() -> void:
	# pixel salvati: righe 10..40 di un'immagine alta 50 (frazioni 0,2..0,8), regione a y=300
	var f: SkinFrame = _frame(Vector2i(100, 50), Vector2i(10, 10), Rect2i(200, 300, 80, 30))
	var band := PackedFloat32Array()
	var src: Rect2 = PlayfieldMath.band_source(f, 0.0, 0.5, band)
	assert_almost(src.position.y, 300.0)
	assert_almost(src.size.y, 15.0, 0.001, "righe 10..25 del file = 15 righe salvate")
	assert_almost(band[0], 0.4, 0.001, "la fascia vuota occupa il primo 40%")
	assert_almost(band[1], 1.0, 0.001)
	var empty: Rect2 = PlayfieldMath.band_source(f, 0.0, 0.1, band)
	assert_true(empty.size.y <= 0.0, "nessun pixel salvato nella fascia trasparente")


func test_tile_segments_dall_alto_e_dal_basso() -> void:
	var out := PackedFloat32Array()
	var n: int = PlayfieldMath.tile_segments(0.0, 250.0, 100.0, true, out)
	assert_eq(n, 3)
	assert_almost(out[0], 0.0)
	assert_almost(out[1], 100.0)
	assert_almost(out[8], 200.0, 0.001, "terzo pezzo")
	assert_almost(out[9], 250.0)
	assert_almost(out[11], 0.5, 0.001, "l'ultimo pezzo usa la metà alta dell'immagine")
	n = PlayfieldMath.tile_segments(0.0, 250.0, 100.0, false, out)
	assert_eq(n, 3)
	assert_almost(out[0], 150.0, 0.001, "ancorato in basso: il primo pezzo intero finisce in fondo")
	assert_almost(out[1], 250.0)
	assert_almost(out[8], 0.0)
	assert_almost(out[9], 50.0)
	assert_almost(out[10], 0.5, 0.001, "il pezzo tagliato in alto usa la metà BASSA dell'immagine")
	assert_almost(out[11], 1.0)
	assert_eq(PlayfieldMath.tile_segments(10.0, 10.0, 50.0, true, out), 0, "corpo vuoto")
	assert_eq(PlayfieldMath.tile_segments(0.0, 1000000.0, 1.0, true, out, 64), 64, "limite ai pezzi")


func test_body_anchor_top() -> void:
	var R1: int = ManiaSkinSpec.BodyStyle.REPEAT_TOP     # 1 = dalla coda
	var R2: int = ManiaSkinSpec.BodyStyle.REPEAT_BOTTOM  # 2 = dalla testa
	assert_true(PlayfieldMath.body_anchor_top(R1, false), "verso il basso la coda sta in alto")
	assert_false(PlayfieldMath.body_anchor_top(R2, false))
	assert_false(PlayfieldMath.body_anchor_top(R1, true), "capovolto la coda sta in basso")
	assert_true(PlayfieldMath.body_anchor_top(R2, true))


func test_visible_range_e_seek() -> void:
	# 5 note: una lunga 100..900 e brevi a 200, 400, 1000, 2000
	var starts := PackedFloat64Array([100, 200, 400, 1000, 2000])
	var ends := PackedFloat64Array([900, 200, 400, 1000, 2000])
	var em: PackedFloat64Array = PlayfieldMath.prefix_max(ends)
	assert_eq(Array(em), [900.0, 900.0, 900.0, 1000.0, 2000.0])
	var r: Vector2i = PlayfieldMath.visible_range(starts, em, 500.0, 1500.0)
	assert_eq(r, Vector2i(0, 4), "la nota lunga iniziata a 100 è ancora visibile a 500")
	r = PlayfieldMath.visible_range(starts, em, 1500.0, 2500.0)
	assert_eq(r, Vector2i(4, 5))
	# salto indietro (seek, loop A–B): nessuno stato, il risultato è lo stesso del primo calcolo
	r = PlayfieldMath.visible_range(starts, em, 500.0, 1500.0)
	assert_eq(r, Vector2i(0, 4), "dopo un seek all'indietro la finestra si riposiziona")
	r = PlayfieldMath.visible_range(starts, em, -1000.0, 50.0)
	assert_eq(r, Vector2i(0, 0), "prima della mappa: vuota")
	r = PlayfieldMath.visible_range(starts, em, 5000.0, 6000.0)
	assert_eq(r.x, r.y, "dopo la mappa: vuota")


func test_visible_range_coerente_con_ruleset() -> void:
	# la finestra del playfield sui tempi deve includere quella del ruleset
	var b := BeatmapData.new()
	b.mode = BeatmapData.Mode.MANIA
	var tp := TimingPointData.new()
	tp.beat_length = 500.0
	b.timing_points.append(tp)
	for i in 40:
		var o := HitObjectData.new()
		o.time_ms = i * 250
		o.column = i % 4
		if i % 5 == 0:
			o.kind = HitObjectData.Kind.HOLD
			o.end_time_ms = o.time_ms + 1200
		else:
			o.end_time_ms = o.time_ms
		b.hit_objects.append(o)
	b.sort_and_reindex()
	var rs: Ruleset = Ruleset.create(b, PlaySettings.new())
	var starts := PackedFloat64Array()
	var ends := PackedFloat64Array()
	for o in b.hit_objects:
		starts.append(o.time_ms)
		ends.append(maxf(o.time_ms, o.end_time_ms))
	var em: PackedFloat64Array = PlayfieldMath.prefix_max(ends)
	for t in [0.0, 1300.0, 5000.0, 2600.0, 9000.0]:
		var mine: Vector2i = PlayfieldMath.visible_range(starts, em, t, t + 1000.0)
		var theirs: Vector2i = rs.get_visible_range(t, t + 1000.0)
		assert_true(mine.x <= theirs.x and mine.y >= theirs.y, "t=%.0f: %s contiene %s" % [t, mine, theirs])


func test_frame_at_animazioni() -> void:
	var e := SkinElement.new()
	for i in 8:
		e.frames.append(SkinFrame.new())
	e.frame_ms = 1000.0 / 60.0
	e.mode = SkinElementDef.FrameMode.ONCE
	assert_eq(PlayfieldMath.frame_at(e, 0.0), 0, "burst: primo fotogramma al colpo")
	assert_eq(PlayfieldMath.frame_at(e, 55.0), 3)
	assert_eq(PlayfieldMath.frame_at(e, 5000.0), 7, "una volta sola: resta sull'ultimo")
	e.mode = SkinElementDef.FrameMode.HOLD_LOOP
	assert_eq(PlayfieldMath.frame_at(e, 8.0 * 1000.0 / 60.0 + 1.0), 0, "tenuta: ricomincia da capo")
	assert_eq(PlayfieldMath.frame_at(null, 123.0), 0, "elemento assente")
	assert_almost(PlayfieldMath.fade_out(50.0, 100.0, 50.0), 1.0)
	assert_almost(PlayfieldMath.fade_out(75.0, 100.0, 50.0), 0.5)
	assert_almost(PlayfieldMath.fade_out(120.0, 100.0, 50.0), 0.0)
