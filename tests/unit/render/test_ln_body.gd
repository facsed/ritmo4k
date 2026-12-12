## Corpo delle note lunghe (v0.4): estremi da centro testa a centro coda, stati visivi,
## code vuote registrate nel manifest.
extends TestCase


func test_span_downscroll_da_centro_a_centro() -> void:
	# testa appoggiata a y=300 alta 40 (centro 280); coda a y=100 alta 40 che sporge OLTRE la
	# quota (100-40..100, centro 80), come DrawableHoldNote.cs
	var s: Vector2 = PlayfieldMath.ln_body_span(300.0, 20.0, 100.0, 20.0, false)
	assert_almost(s.x, 280.0)
	assert_almost(s.y, 80.0)
	assert_true(PlayfieldMath.ln_body_visible(s, false))
	var t: Rect2 = PlayfieldMath.ln_tail_rect(10.0, 50.0, 100.0, 40.0, false)
	assert_true(t.is_equal_approx(Rect2(10, 60, 50, 40)), "coda sopra la quota del rilascio: %s" % t)
	assert_almost(t.get_center().y, s.y, 0.001, "il corpo finisce al centro della coda")


func test_span_upscroll() -> void:
	var s: Vector2 = PlayfieldMath.ln_body_span(60.0, 20.0, 260.0, 20.0, true)
	assert_almost(s.x, 80.0)
	assert_almost(s.y, 280.0)
	assert_true(PlayfieldMath.ln_body_visible(s, true))
	var t: Rect2 = PlayfieldMath.ln_tail_rect(0.0, 50.0, 260.0, 40.0, true)
	assert_almost(t.position.y, 260.0, 0.001, "capovolto: la coda scende sotto la quota")


func test_span_ln_durata_zero_non_disegnata() -> void:
	# LN di durata zero (mappe reali): testa e coda alla stessa quota, nessun corpo, nessun crash
	var s: Vector2 = PlayfieldMath.ln_body_span(300.0, 20.0, 300.0, 20.0, false)
	assert_false(PlayfieldMath.ln_body_visible(s, false))
	var u: Vector2 = PlayfieldMath.ln_body_span(100.0, 20.0, 100.0, 20.0, true)
	assert_false(PlayfieldMath.ln_body_visible(u, true))
	var out := PackedFloat32Array()
	assert_eq(PlayfieldMath.tile_segments(300.0, 300.0, 25.0, true, out), 0)
	assert_eq(PlayfieldMath.tile_segments(0.0, 300.0, 0.0, true, out), 0, "ripetizione alta zero")


func test_corpo_lunghissimo_tagliato_allo_schermo() -> void:
	# LN di 7000 px con pezzi da 25 px: senza taglio servirebbero 280 pezzi (oltre il limite di
	# 256) e il corpo finirebbe "mozzato" prima della testa.
	var out := PackedFloat32Array()
	var top: float = -6300.0
	var bottom: float = 700.0
	var n: int = PlayfieldMath.tile_segments(top, bottom, 25.0, true, out, 256, -25.0, 745.0)
	assert_true(n > 0 and n <= 32, "solo i pezzi visibili: %d" % n)
	assert_almost(out[(n - 1) * 4 + 1], 700.0, 0.001, "l'ultimo pezzo arriva fino alla testa")
	assert_true(out[0] <= 0.0, "il primo pezzo copre il bordo alto")
	# fase ancorata alla coda: ogni pezzo inizia a top + k·25
	var k: float = (out[0] - top) / 25.0
	assert_almost(k, roundf(k), 0.001, "ripetizione ancorata alla coda")
	# ancorato in basso: fase solidale alla testa
	n = PlayfieldMath.tile_segments(-6300.0, 700.0, 25.0, false, out, 256, -25.0, 745.0)
	assert_almost(out[1], 700.0, 0.001)
	assert_true(out[(n - 1) * 4] <= 0.0)


func test_coda_vuota_corpo_fino_alla_quota() -> void:
	var s: Vector2 = PlayfieldMath.ln_body_span(300.0, 20.0, 100.0, 0.0, false)
	assert_almost(s.y, 100.0)


func test_tinta_per_stato() -> void:
	assert_eq(PlayfieldMath.ln_body_tint(Ruleset.ObjectState.PENDING), PlayfieldMath.BODY_TINT_PENDING)
	var h: Color = PlayfieldMath.ln_body_tint(Ruleset.ObjectState.HOLDING)
	assert_true(h.r > 1.0, "tenuto: più chiaro")
	var m: Color = PlayfieldMath.ln_body_tint(Ruleset.ObjectState.MISSED)
	assert_true(m.r < 0.6 and m.a < 1.0, "mancato/rilasciato: scurito")


func test_trim_segnala_immagine_vuota() -> void:
	var img := Image.create_empty(1, 1, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	assert_true(bool(SkinImageOps.trim(img)["empty"]))
	var full := Image.create_empty(8, 8, false, Image.FORMAT_RGBA8)
	full.fill(Color(0, 0, 0, 0))
	full.fill_rect(Rect2i(2, 0, 4, 8), Color.WHITE)
	var t: Dictionary = SkinImageOps.trim(full)
	assert_false(bool(t["empty"]))
	assert_eq(t["offset"], Vector2i(2, 0))


func test_frame_empty_nel_dizionario() -> void:
	var f := SkinFrame.new()
	f.empty = true
	f.source_size = Vector2i(128, 128)
	var g: SkinFrame = SkinFrame.from_dict(f.to_dict())
	assert_true(g.empty)
	assert_eq(g.source_size, Vector2i(128, 128))
	assert_false(SkinFrame.from_dict({}).empty, "cache vecchie: non vuoto")
