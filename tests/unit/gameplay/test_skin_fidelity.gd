## Fedeltà alle skin importate (v0.5): tempi di tasti, lampi e giudizi, barra della salute,
## combo in modo fedele. I valori attesi sono quelli verificati sul sorgente di riferimento.
extends TestCase


func test_tasto_premuto_resta_80_ms() -> void:
	assert_true(PlayfieldMath.key_down_visible(true, -1.0), "tenuto giù")
	assert_true(PlayfieldMath.key_down_visible(false, 0.0))
	assert_true(PlayfieldMath.key_down_visible(false, 79.0), "79 ms dopo il rilascio: ancora premuto")
	assert_false(PlayfieldMath.key_down_visible(false, 81.0), "81 ms: torna a riposo")
	assert_false(PlayfieldMath.key_down_visible(false, -1.0), "mai premuto")


func test_lampo_lighting_n() -> void:
	assert_almost(PlayfieldMath.lighting_n_alpha(0.0), 0.0)
	assert_almost(PlayfieldMath.lighting_n_alpha(40.0), 0.5)
	assert_almost(PlayfieldMath.lighting_n_alpha(80.0), 1.0, 0.001, "picco a 80 ms")
	assert_almost(PlayfieldMath.lighting_n_alpha(140.0), 0.5)
	assert_almost(PlayfieldMath.lighting_n_alpha(200.0), 0.0, 0.001, "sparito dopo 80 + 120 ms")


func test_giudizio_legacy() -> void:
	assert_almost(PlayfieldMath.legacy_judgement_alpha(10.0), 0.75, 0.001)
	assert_almost(PlayfieldMath.legacy_judgement_alpha(100.0), 1.0)
	assert_almost(PlayfieldMath.legacy_judgement_alpha(220.0), 0.0, 0.001, "220 ms in tutto")
	assert_almost(PlayfieldMath.legacy_judgement_scale(0.0, false), 0.8)
	assert_almost(PlayfieldMath.legacy_judgement_scale(39.9, false), 1.0, 0.01)
	assert_almost(PlayfieldMath.legacy_judgement_scale(40.0, false), 0.85)
	assert_almost(PlayfieldMath.legacy_judgement_scale(120.0, false), 0.7)
	assert_almost(PlayfieldMath.legacy_judgement_scale(220.0, false), 0.4)
	assert_almost(PlayfieldMath.legacy_judgement_scale(0.0, true), 1.2)
	assert_almost(PlayfieldMath.legacy_judgement_scale(150.0, true), 1.0)
	var r: float = PlayfieldMath.legacy_miss_rotation(100.0, 12345)
	assert_true(absf(r) <= PlayfieldMath.LEGACY_MISS_TILT_DEG + 0.001)
	assert_almost(r, PlayfieldMath.legacy_miss_rotation(100.0, 12345), 0.0001, "riproducibile")


func test_barra_salute_soglie_e_rincorsa() -> void:
	assert_eq(ManiaHealthBar.ki_level(0.9), 0)
	assert_eq(ManiaHealthBar.ki_level(0.49), 1, "sotto il 50%: kidanger")
	assert_eq(ManiaHealthBar.ki_level(0.19), 2, "sotto il 20%: kidanger2")
	assert_eq(ManiaHealthBar.new_style_colour(0.8), Color.WHITE)
	assert_true(ManiaHealthBar.new_style_colour(0.0).r > 0.99 and ManiaHealthBar.new_style_colour(0.0).g < 0.01, "a zero: rosso")
	var b := ManiaHealthBar.new()
	b.snap(1.0)
	b.advance(0.0, 100.0)
	assert_almost(b.shown(), pow(0.5, 5.0), 0.0001, "out quint: dopo metà tempo resta (1/2)^5")
	b.advance(0.0, 1000.0)
	assert_almost(b.shown(), 0.0, 0.0001, "dopo 200 ms arriva")
	assert_false(b.is_skinned(), "senza skin: barra procedurale")


func test_barra_salute_taglia_la_regione() -> void:
	# riempimento 200×10 con 20 px trasparenti a sinistra (salvati 180 px da x=500)
	var f := SkinFrame.new()
	f.page = 0
	f.source_size = Vector2i(200, 10)
	f.offset = Vector2i(20, 0)
	f.region = Rect2i(500, 0, 180, 10)
	var half: Rect2 = ManiaHealthBar.crop_source(f, 0.5)
	assert_almost(half.size.x, 80.0, 0.001, "metà immagine = 100 px, di cui 80 salvati")
	assert_almost(half.size.y, 10.0)
	assert_almost(ManiaHealthBar.crop_source(f, 0.05).size.x, 0.0, 0.001, "solo margine trasparente")
	assert_almost(ManiaHealthBar.crop_source(f, 1.0).size.x, 180.0)


func test_combo_fedele() -> void:
	var c := ComboText.new()
	c.legacy = true
	c.set_combo(41, 0)       # salto (seek): subito, senza animazioni
	assert_eq(c.legacy_shown_count(0), 41)
	assert_almost(c.legacy_stretch(0), 1.0)
	c.set_combo(42, 1000000)
	assert_almost(c.legacy_stretch(1000000), 1.4, 0.001, "al colpo: allungato in verticale")
	assert_almost(c.legacy_stretch(1300000), 1.0, 0.001, "300 ms dopo: a riposo")
	c.set_combo(0, 2000000)
	assert_eq(c.legacy_shown_count(2000000), 42, "rottura: parte dal vecchio valore")
	assert_eq(c.legacy_shown_count(2000000 + 21 * 20000), 21, "scende di 1 ogni 20 ms")
	assert_eq(c.legacy_shown_count(2000000 + 42 * 20000), 0)
	assert_almost(c.legacy_alpha(2300000), 0.5, 0.001, "sbiadito a metà")
	assert_true(c.is_animating(2100000))
	c.set_combo(1, 3000000)
	assert_almost(c.legacy_alpha(3000000), 0.5, 0.001)
	assert_almost(c.legacy_alpha(3120000), 1.0, 0.001, "ricompare in 120 ms")


func test_combo_integrata_non_fedele() -> void:
	var c := ComboText.new()
	c.use_skin_digits(null)
	assert_false(c.legacy, "skin integrata: animazioni del gioco")
	c.set_combo(5, 0)
	c.set_combo(6, 10000)
	assert_true(c.pop_scale(70000) > 1.0, "pop nostro")


func test_elementi_barra_nel_catalogo() -> void:
	var spec: SkinSpec = SkinSpec.from_text("[General]\nVersion: 2.5\n")
	var keys: Array[String] = []
	for d in spec.element_defs():
		keys.append(d.key)
		if d.key == "scorebar_colour":
			assert_true(d.animatable)
			assert_almost(d.resolve_frame_ms(17, 0), 1000.0 / 17.0, 0.001, "sequenza intera in 1 s")
	for k in ["scorebar_bg", "scorebar_colour", "scorebar_marker", "scorebar_ki", "scorebar_kidanger", "scorebar_kidanger2"]:
		assert_true(keys.has(k), k)
