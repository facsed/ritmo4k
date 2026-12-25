## Test del filtro dell'orologio (ClockSmoother) con istanti sintetici in microsecondi.
## Le proprietà statistiche (bias, p99, deriva) sono in test_clock_filter_bias.gd.
extends TestCase

const MS := 1000  # microsecondi in un millisecondo
const FRAME := 16_667  # un frame a 60 Hz in microsecondi


func _running(t_ms: float = 0.0, rate: float = 1.0) -> ClockSmoother:
	var c := ClockSmoother.new()
	c.set_rate(rate, 0)
	c.unfreeze(0)
	c.reset(t_ms, 0)
	return c


## Filtro già agganciato: 3 s di campioni perfetti a 60 Hz. Restituisce l'ultimo istante (usec).
func _locked(c: ClockSmoother, rate: float = 1.0) -> int:
	var now: int = 0
	for i in 180:
		now += FRAME
		c.feed_audio(float(now) / 1000.0 * rate, now)
	return now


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


func test_aggancio_iniziale_media_dei_primi_campioni() -> void:
	# Stima iniziale sbagliata di 20 ms: i primi campioni vengono mediati (peso 1/n), non
	# corretti al 5%: dopo pochi frame la stima è già sull'audio.
	var c := _running(0.0)
	assert_true(c.is_acquiring())
	var now: int = 0
	for i in 10:
		now += FRAME
		c.feed_audio(float(now) / 1000.0 + 20.0, now)
	assert_almost(c.predicted_at(now), float(now) / 1000.0 + 20.0, 0.01, "agganciato in 10 campioni")


func test_correzione_simmetrica() -> void:
	# Stesso scarto in avanti e all'indietro = stessa correzione (niente bias in anticipo).
	var a := _running(0.0)
	var b := _running(0.0)
	var now: int = _locked(a)
	_locked(b)
	now += FRAME
	var expected: float = float(now) / 1000.0
	a.feed_audio(expected + 5.0, now)
	b.feed_audio(expected - 5.0, now)
	var up: float = a.predicted_at(now) - expected
	var down: float = expected - b.predicted_at(now)
	assert_true(up > 0.0, "corregge in avanti")
	assert_almost(up, down, 0.0001, "correzione uguale nei due versi")


func test_campione_decrescente_non_scartato() -> void:
	var c := _running(0.0)
	var now: int = _locked(c)
	now += FRAME
	var expected: float = float(now) / 1000.0
	assert_true(c.feed_audio(expected + 4.0, now))
	var t1: float = c.predicted_at(now)
	now += 1 * MS
	# campione minore del precedente: il vecchio filtro lo buttava via, ora conta
	assert_true(c.feed_audio(expected - 6.0, now), "campione accettato")
	assert_true(c.predicted_at(now) < t1 + 1.0, "la stima scende (rispetto alla sola predizione)")


func test_uscita_monotona_dopo_correzione_indietro() -> void:
	var c := _running(0.0)
	var now: int = _locked(c)
	var prima: float = c.time_at(now)
	c.feed_audio(float(now) / 1000.0 - 8.0, now)  # audio indietro: la stima arretra un po'
	assert_true(c.predicted_at(now) < prima, "la stima interna arretra")
	assert_true(c.time_at(now) >= prima, "l'uscita no")
	assert_true(c.time_at(now + 50 * MS) > prima, "poi riprende ad avanzare")


func test_clipping_dei_picchi() -> void:
	# Agganciato, un picco di +60 ms pesa come uno di +HUBER_DELTA_MS.
	var a := _running(0.0)
	var b := _running(0.0)
	var now: int = _locked(a)
	_locked(b)
	now += FRAME
	var expected: float = float(now) / 1000.0
	a.feed_audio(expected + 60.0, now)
	b.feed_audio(expected + ClockSmoother.HUBER_DELTA_MS, now)
	assert_almost(a.predicted_at(now), b.predicted_at(now), 0.0001, "picco tagliato")
	assert_true(a.predicted_at(now) - expected < 0.2, "il picco sposta l'orologio di pochissimo")


## Campioni spostati di jump_ms per count frame. Restituisce l'ultimo istante.
func _feed_jump(c: ClockSmoother, now: int, jump_ms: float, count: int) -> int:
	for i in count:
		now += FRAME
		c.feed_audio(float(now) / 1000.0 + jump_ms, now)
	return now


func test_resync_oltre_100_ms() -> void:
	var c := _running(0.0)
	var now: int = _locked(c)
	now = _feed_jump(c, now, 300.0, ClockSmoother.RESYNC_CONFIRM)
	assert_almost(c.time_at(now), float(now) / 1000.0 + 300.0, 0.001, "oltre 100 ms si salta alla posizione audio")
	assert_eq(c.resync_count, 1)


func test_un_solo_campione_lontano_non_fa_saltare() -> void:
	# Jitter di 4σ + un picco = un campione a +110 ms: è rumore, non un salto vero.
	var c := _running(0.0)
	var now: int = _locked(c)
	now = _feed_jump(c, now, 110.0, 1)
	now = _feed_jump(c, now, 0.0, 1)
	now = _feed_jump(c, now, -110.0, ClockSmoother.RESYNC_CONFIRM - 1)
	assert_eq(c.resync_count, 0)
	assert_almost(c.predicted_at(now), float(now) / 1000.0, 0.5, "orologio rimasto al suo posto")


func test_resync_all_indietro_azzera_il_guardiano() -> void:
	var c := _running(0.0)
	var now: int = _locked(c)
	c.time_at(now)
	now = _feed_jump(c, now, -500.0, ClockSmoother.RESYNC_CONFIRM)  # seek esterno / dispositivo cambiato
	assert_almost(c.time_at(now), float(now) / 1000.0 - 500.0, 0.001, "l'uscita può tornare indietro dopo un resync")


func test_soglia_di_resync_scala_col_rate() -> void:
	var c := _running(0.0, 2.0)
	var now: int = _locked(c, 2.0)
	# 150 ms di scarto a rate 2: soglia 200 → nessun salto (correzione limitata dal clipping)
	c.feed_audio(float(now) / 1000.0 * 2.0 + 150.0, now)
	assert_eq(c.resync_count, 0)
	assert_true(c.predicted_at(now) - float(now) / 500.0 < 1.0)


func test_correzione_di_frequenza_limitata() -> void:
	# Audio che corre del 5% (assurdo per un quarzo): la correzione si ferma a ±2000 ppm
	# e lo scarto residuo lo gestiscono fase e resync.
	var c := _running(0.0)
	var now: int = 0
	for i in 3000:
		now += FRAME
		c.feed_audio(float(now) / 1000.0 * 1.05, now)
	assert_almost(c.frequency_correction_ppm(), ClockSmoother.MAX_FREQ_CORR * 1.0e6, 0.001)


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
	# Il ritardo misurato è l'intera finestra, non finestra − passo.
	assert_almost(SongClock.pitch_shift_latency_s(48000.0, 1.5), 2048.0 / 48000.0, 0.00001)
	assert_almost(SongClock.pitch_shift_latency_s(48000.0, 0.75), 4096.0 / 48000.0, 0.00001)
	# L'effetto usa davvero la finestra dichiarata alla compensazione, anche tornando indietro.
	var clock := SongClock.new()
	for rate: float in [1.5, 0.75, 1.25]:
		clock.set_rate(rate, true)
		var fx := AudioServer.get_bus_effect(AudioServer.get_bus_index(SongClock.PITCH_BUS), 0) as AudioEffectPitchShift
		assert_eq(256 << int(fx.fft_size), SongClock.pitch_fft_samples(rate), "finestra a %.2f×" % rate)
	clock.free()


## Alla ripresa l'audio può essere spostato di un blocco del mixer: le prime note non devono pagarlo.
func test_riaggancio_rapido_dopo_la_pausa() -> void:
	for shift: float in [-23.0, 23.0]:
		var c := _running(0.0)
		var rng := RandomNumberGenerator.new()
		rng.seed = 7
		var now: int = 0
		for i in 600:
			now += FRAME
			c.feed_audio(now / 1000.0 + rng.randfn(0.0, 8.0), now)
		c.freeze(now)
		var lost: int = 5000 * MS
		now += lost
		c.unfreeze(now)
		var worst: float = 0.0
		for i in 120:
			now += FRAME
			var truth: float = (now - lost) / 1000.0 + shift
			c.feed_audio(truth + rng.randfn(0.0, 8.0), now)
			if i >= 30:
				worst = maxf(worst, absf(c.predicted_at(now) - truth))
		assert_true(worst < 5.0, "scarto massimo da mezzo secondo in poi: %.1f ms (spostamento %+d)" % [worst, int(shift)])
