## Cadenza regolare del disegno: passi uguali anche se i fotogrammi partono in anticipo o in ritardo.
extends TestCase

const PERIOD := 1.0e6 / 120.0


func test_passi_regolari_con_partenze_irregolari() -> void:
	var p := FramePacer.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var before: float = 0.0
	var raw_before: float = 0.0
	var worst: float = 0.0
	var raw_worst: float = 0.0
	for i in 600:
		var now: int = int(1.0e6 + i * PERIOD + rng.randf_range(-2500.0, 2500.0))
		var drawn: float = now + p.shift_usec(now, PERIOD)
		if i > 60:
			worst = maxf(worst, absf(drawn - before - PERIOD))
			raw_worst = maxf(raw_worst, absf(now - raw_before - PERIOD))
		before = drawn
		raw_before = now
	assert_true(raw_worst > 3000.0, "senza regolazione: %.0f us" % raw_worst)
	assert_true(worst < 600.0, "con la regolazione: %.0f us" % worst)


func test_partenza_tardiva_assorbita_dalla_coda() -> void:
	# Come sul telefono: un avvio 8 ms in ritardo e il successivo di nuovo puntuale.
	var p := FramePacer.new()
	var before: float = 0.0
	for i in 600:
		var now: int = int(1.0e6 + i * PERIOD + (8000.0 if i % 10 == 9 else 0.0))
		var drawn: float = now + p.shift_usec(now, PERIOD)
		if i > 60:
			assert_true(absf(drawn - before - PERIOD) < 600.0, "passo di %.0f us al fotogramma %d" % [drawn - before, i])
		before = drawn


func test_ritardo_vero_recuperato_senza_salti() -> void:
	var p := FramePacer.new()
	var before: float = 0.0
	var shift: float = 0.0
	for i in 400:
		var now: int = int(1.0e6 + (i + (1 if i >= 200 else 0)) * PERIOD)
		shift = p.shift_usec(now, PERIOD)
		if i > 0:
			assert_true(absf(now + shift - before - PERIOD) < 600.0, "nessun salto al fotogramma %d" % i)
		before = now + shift
	assert_almost(shift, 0.0, 50.0, "riallineato")


func test_sessanta_fps_su_schermo_a_120() -> void:
	var p := FramePacer.new()
	var before: float = 0.0
	for i in 400:
		var now: int = int(1.0e6 + i * PERIOD * 2.0)
		var drawn: float = now + p.shift_usec(now, PERIOD)
		if i > 100:
			assert_almost(drawn - before, PERIOD * 2.0, 100.0, "due periodi per fotogramma")
		before = drawn


func test_resta_vicino_al_tempo_vero() -> void:
	# Frequenza dichiarata sbagliata: 60 invece di 120.
	var p := FramePacer.new()
	for i in 500:
		var now: int = int(1.0e6 + i * PERIOD)
		assert_true(absf(p.shift_usec(now, PERIOD * 2.0)) <= PERIOD * 2.0 * FramePacer.MAX_PERIODS, "scarto limitato")
	assert_almost(p.shift_usec(90_000_000, PERIOD), 0.0, 0.001, "dopo un blocco riparte dal tempo vero")
	assert_almost(p.shift_usec(90_000_100, 0.0), 0.0, 0.001, "frequenza ignota: nessuna regolazione")
