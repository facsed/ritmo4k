## v0.7: testi del pannello "Precisione e vita". (Le bande dei Risultati con l'OD giocato
## sono nello smoke test: ResultsScreen usa gli autoload.)
extends TestCase


func _s(mods: Array[int] = [], rate: float = 1.0) -> PlaySettings:
	var s := PlaySettings.new()
	s.mods = mods
	s.custom_rate = rate
	return s


func test_finestra_principale_in_ms() -> void:
	assert_eq(OdHpPanel.main_window_text(BeatmapData.Mode.MANIA, 8.5, _s()), "300: ±38,5 ms")
	assert_eq(OdHpPanel.main_window_text(BeatmapData.Mode.TAIKO, 5.0, _s()), "OTTIMO: ±34,5 ms")
	# Duro stringe anche nell'anteprima (floor(38,5 × 5/7) + 0,5 = 27,5).
	assert_eq(OdHpPanel.main_window_text(BeatmapData.Mode.MANIA, 8.5, _s([ModId.Id.HARD])), "300: ±27,5 ms")
	# 4K a rate 1,5: in ms reali la finestra resta quasi uguale (57,5 ms di mappa ÷ 1,5).
	assert_eq(OdHpPanel.main_window_text(BeatmapData.Mode.MANIA, 8.5, _s([], 1.5)), "300: ±38,3 ms")


func test_testo_della_riga() -> void:
	var M := BeatmapData.Mode.MANIA
	assert_eq(OdHpPanel.row_text(7.0, 6.0, -1.0, -1.0, M), "7,0 · 6,0")
	assert_eq(OdHpPanel.row_text(7.0, 6.0, 8.5, -1.0, M), "8,5* · 6,0")
	assert_eq(OdHpPanel.row_text(7.0, 6.0, -1.0, 2.0, M), "7,0 · 2,0*")
	assert_eq(OdHpPanel.row_text(7.0, 6.0, 7.0, -1.0, M), "7,0 · 6,0", "uguale alla mappa: niente asterisco")
	assert_eq(OdHpPanel.row_text(4.0, 6.0, 12.0, -1.0, BeatmapData.Mode.TAIKO), "10,0* · 6,0", "Tamburo fino a 10")


func test_preset_sm_entro_i_limiti() -> void:
	for p in OdHpPanel.SM_PRESETS:
		var od: float = float(p["od"])
		assert_true(od >= 0.0 and od <= DifficultyResolver.OD_MAX_TAIKO)

