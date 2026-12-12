## Tipografia dei numeri di gioco: cifre tabulari, regole MSDF, colori a soglie, combo animata
## senza allocazioni, cifre bitmap della skin da [Fonts].
extends TestCase


func test_cifre_tabulari() -> void:
	for f in [GameTypography.get_combo_font(), GameTypography.get_hud_numeric_font()]:
		var font: Font = f
		var w1: float = font.get_string_size("1111", HORIZONTAL_ALIGNMENT_LEFT, -1, 64).x
		var w8: float = font.get_string_size("8888", HORIZONTAL_ALIGNMENT_LEFT, -1, 64).x
		assert_true(absf(w1 - w8) <= 0.5, "tnum attivo: 1111 = %.1f px, 8888 = %.1f px" % [w1, w8])


func test_regole_msdf() -> void:
	var combo: Font = GameTypography.get_combo_font()
	var hud: Font = GameTypography.get_hud_numeric_font()
	assert_true(combo is FontVariation and hud is FontVariation)
	assert_almost((combo as FontVariation).variation_embolden, 0.0)
	assert_almost((hud as FontVariation).variation_embolden, 0.0)
	assert_true(GameTypography.msdf_pixel_range_of(combo) >= GameTypography.COMBO_OUTLINE * 2)
	assert_true(GameTypography.msdf_pixel_range_of(hud) >= GameTypography.HUD_OUTLINE * 2)
	var b: Font = (combo as FontVariation).base_font
	var msdf: bool = (b as FontFile).multichannel_signed_distance_field if b is FontFile else (b as SystemFont).multichannel_signed_distance_field
	assert_true(msdf, "combo in MSDF")
	assert_true(GameTypography.combo_from_file, "Rubik da assets/fonts")
	assert_true(GameTypography.hud_from_file, "Barlow Condensed da assets/fonts")


func test_colore_a_soglie() -> void:
	assert_eq(GameTypography.combo_color_for(0), Color("#F5F7FA"))
	assert_eq(GameTypography.combo_color_for(49), Color("#F5F7FA"))
	assert_eq(GameTypography.combo_color_for(50), Color("#67E8F9"))
	assert_eq(GameTypography.combo_color_for(188), Color("#FCD34D"))
	assert_eq(GameTypography.combo_color_for(250), Color("#FB923C"))
	assert_eq(GameTypography.combo_color_for(512), Color("#F472B6"))


func test_pop_e_rottura() -> void:
	var c := ComboText.new()
	c.set_combo(12, 1000)
	assert_almost(c.pop_scale(1000), 1.0)
	assert_true(c.pop_scale(1000 + ComboText.POP_USEC / 2) > 1.2, "a metà del pop è più grande")
	assert_almost(c.pop_scale(1000 + ComboText.POP_USEC), 1.0, 0.001, "torna a 1 senza rimbalzo")
	c.set_combo(0, 500000)
	assert_true(c.is_animating(500000 + ComboText.BREAK_USEC / 2), "rottura di una combo >= 10")
	assert_false(c.is_animating(500000 + ComboText.BREAK_USEC + 1))
	c.reset()
	assert_eq(c.get_combo(), 0)


func test_combo_senza_allocazioni_se_non_cambia() -> void:
	var c := ComboText.new()
	c.set_combo(5, 0)
	var before: float = Performance.get_monitor(Performance.OBJECT_COUNT)
	for i in 500:
		c.set_combo(5, i * 1000)
		c.pop_scale(i * 1000)
	assert_eq(Performance.get_monitor(Performance.OBJECT_COUNT), before)


func test_cifre_skin_da_fonts() -> void:
	var s: SkinSpec = SkinSpec.from_text("[General]\nVersion: 2.7\n[Fonts]\nComboPrefix: numeri\\combo\nComboOverlap: 3\n")
	assert_eq(s.combo_prefix, "numeri/combo")
	assert_almost(s.combo_overlap, 3.0)
	assert_eq(s.score_prefix, "score", "predefinito")
	var keys: PackedStringArray = []
	for d in s.digit_element_defs():
		keys.append(d.key)
	assert_true(keys.has("combo_d0") and keys.has("combo_d9") and keys.has("score_d5"))
