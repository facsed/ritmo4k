## Corpo delle note lunghe (v0.4): estremi da centro testa a centro coda, stati visivi,
## code vuote registrate nel manifest.
extends TestCase


func test_span_downscroll_da_centro_a_centro() -> void:
	# testa appoggiata a y=300 alta 40 (centro 280), coda a y=100 alta 40 (centro 120)
	var s: Vector2 = PlayfieldMath.ln_body_span(300.0, 20.0, 100.0, 20.0, false)
	assert_almost(s.x, 280.0)
	assert_almost(s.y, 120.0)
	assert_true(PlayfieldMath.ln_body_visible(s, false))


func test_span_upscroll() -> void:
	var s: Vector2 = PlayfieldMath.ln_body_span(60.0, 20.0, 260.0, 20.0, true)
	assert_almost(s.x, 80.0)
	assert_almost(s.y, 240.0)
	assert_true(PlayfieldMath.ln_body_visible(s, true))


func test_span_ln_cortissima_non_disegnata() -> void:
	# 30 px tra le quote ma teste alte 40: i centri si incrociano, niente rettangolo rovesciato
	var s: Vector2 = PlayfieldMath.ln_body_span(300.0, 20.0, 270.0, 20.0, false)
	assert_false(PlayfieldMath.ln_body_visible(s, false))
	var u: Vector2 = PlayfieldMath.ln_body_span(100.0, 20.0, 130.0, 20.0, true)
	assert_false(PlayfieldMath.ln_body_visible(u, true))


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
