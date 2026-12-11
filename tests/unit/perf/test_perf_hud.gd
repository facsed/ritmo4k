## HUD e barra degli errori: niente lavoro quando i valori visibili non cambiano.
## (I nodi qui non sono nella scena: si controllano i testi e i flag, poi si liberano.)
extends TestCase


func test_hud_aggiorna_solo_se_visibile() -> void:
	var hud := GameHud.new()
	hud.set_values(1.0, 0, 1.0, 0.0, 0)
	var acc_before: String = hud.get("_acc_text")
	hud.set_values(1.0, 0, 0.99996, 0.0, 0)  # 99,996% si mostra ancora 100,00%
	assert_eq(String(hud.get("_acc_text")), acc_before, "accuratezza invariata a due decimali: testo non rifatto")
	hud.set_values(1.0, 0, 0.9871, 0.0, 0)
	assert_eq(String(hud.get("_acc_text")), "98,71%")
	hud.set_values(1.0, 123, 0.9871, 0.0, 7)
	assert_eq(String(hud.get("_score_text")), "00000123")
	assert_eq(String(hud.get("_combo_text")), "7×")
	# Benchmark: 100.000 chiamate con valori che cambiano in modo invisibile (salute che risale
	# di poco tenendo una nota lunga, avanzamento sotto lo 0,2%).
	var t0: int = Time.get_ticks_usec()
	for i in 100000:
		hud.set_values(0.5 + i * 1e-9, 123, 0.9871, 0.3 + i * 1e-9, 7)
	var us: float = (Time.get_ticks_usec() - t0) / 100000.0
	print("    [bench] GameHud.set_values senza cambi visibili: %.2f us a chiamata" % us)
	assert_true(us < 20.0)
	hud.free()


func test_barra_errori_si_ferma() -> void:
	var bar := HitErrorBar.new()
	assert_false(bar.is_processing(), "senza tacche non ridisegna")
	bar.add(5.0, Judgement.Type.GREAT)
	assert_true(bar.is_processing(), "una tacca nuova: ridisegna mentre sfuma")
	bar.clear()
	assert_false(bar.is_processing(), "azzerata: si ferma")
	bar.free()
