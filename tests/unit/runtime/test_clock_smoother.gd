## Test del clock ibrido (ClockSmoother) con istanti sintetici in microsecondi.
extends TestCase

const MS := 1000  # microsecondi in un millisecondo


func _running(t_ms: float = 0.0, rate: float = 1.0) -> ClockSmoother:
	var c := ClockSmoother.new()
	c.set_rate(rate, 0)
	c.unfreeze(0)
	c.reset(t_ms, 0)
	return c


func test_parte_fermo_finche_non_si_avvia() -> void:
	var c := ClockSmoother.new()
	assert_true(c.is_frozen(), "appena creato è fermo")
	assert_almost(c.time_at(5_000 * MS), 0.0, 0.001, "fermo: il tempo non avanza")


func test_avanza_col_tempo_di_sistema() -> void:
	var c := _running(1000.0)
	assert_almost(c.time_at(250 * MS), 1250.0, 0.001)


func test_rate_accelera_il_tempo_mappa() -> void:
	var c := _running(0.0, 1.5)
	assert_almost(c.time_at(1000 * MS), 1500.0, 0.001, "a 1,5× un secondo reale = 1500 ms mappa")


func test_cambio_rate_senza_salti() -> void:
	var c := _running(0.0, 1.0)
	c.set_rate(2.0, 1000 * MS)
	assert_almost(c.time_at(1000 * MS), 1000.0, 0.001, "nessun salto al cambio")
	assert_almost(c.time_at(1500 * MS), 2000.0, 0.001, "dopo il cambio avanza al doppio")


func test_correzione_dolce_in_avanti() -> void:
	var c := _running(0.0)
	# a 100 ms l'audio dice 110: scarto +10, corregge del 10% (1 ms)
	assert_true(c.feed_audio(110.0, 100 * MS))
	assert_almost(c.time_at(100 * MS), 101.0, 0.001)


func test_correzione_dolce_all_indietro_e_monotonico() -> void:
	var c := _running(0.0)
	var prima: float = c.time_at(100 * MS)
	# l'audio è 20 ms indietro: correzione del 5% (−1 ms) ma il tempo restituito non scende
	c.feed_audio(80.0, 100 * MS)
	assert_almost(c.predicted_at(100 * MS), 99.0, 0.001, "base corretta all'indietro")
	assert_true(c.time_at(100 * MS) >= prima, "uscita monotonica")
	assert_almost(c.time_at(110 * MS), 109.0, 0.001, "poi riprende ad avanzare normalmente")


func test_campione_vecchio_scartato() -> void:
	var c := _running(0.0)
	assert_true(c.feed_audio(100.0, 100 * MS))
	assert_false(c.feed_audio(95.0, 116 * MS), "campione minore del precedente: scartato")
	assert_almost(c.time_at(116 * MS), 116.0, 0.001, "vince l'avanzamento interpolato")


func test_scarto_grande_riallinea_subito() -> void:
	var c := _running(0.0)
	c.feed_audio(300.0, 100 * MS)
	assert_almost(c.time_at(100 * MS), 300.0, 0.001, "oltre 80 ms si salta alla posizione audio")


func test_soglia_di_salto_scala_col_rate() -> void:
	var c := _running(0.0, 2.0)
	# 100 ms di scarto a rate 2: soglia 160 → correzione dolce, non salto
	c.feed_audio(300.0, 100 * MS)
	assert_almost(c.predicted_at(100 * MS), 210.0, 0.001)


func test_pausa_e_ripresa() -> void:
	var c := _running(0.0)
	c.freeze(500 * MS)
	assert_almost(c.time_at(2000 * MS), 500.0, 0.001, "in pausa resta fermo")
	assert_false(c.feed_audio(900.0, 2000 * MS), "in pausa i campioni audio sono ignorati")
	c.unfreeze(3000 * MS)
	assert_almost(c.time_at(3100 * MS), 600.0, 0.001, "riparte da dove era")


func test_reset_permette_di_tornare_indietro() -> void:
	var c := _running(5000.0)
	assert_almost(c.time_at(0), 5000.0)
	c.reset(1000.0, 10 * MS)
	assert_almost(c.time_at(10 * MS), 1000.0, 0.001, "seek all'indietro: il guardiano si azzera")


func test_latenza_pitch_shift() -> void:
	# FFT 1024 con oversampling 4: 768 campioni → 16 ms a 48 kHz
	assert_almost(SongClock.pitch_shift_latency_s(48000.0), 0.016, 0.00001)
