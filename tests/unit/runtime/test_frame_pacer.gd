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


func test_fotogramma_saltato_vale_due_passi() -> void:
	var p := FramePacer.new()
	p.shift_usec(1_000_000, PERIOD)
	assert_almost(p.shift_usec(int(1_000_000 + PERIOD * 2.0), PERIOD), 0.0, 1.0, "nessun rallentamento")


func test_resta_vicino_al_tempo_vero() -> void:
	# Frequenza dichiarata sbagliata: 60 invece di 120.
	var p := FramePacer.new()
	for i in 500:
		var now: int = int(1.0e6 + i * PERIOD)
		assert_true(absf(p.shift_usec(now, PERIOD * 2.0)) <= PERIOD * 2.0, "mai oltre un periodo")
	assert_almost(p.shift_usec(90_000_000, PERIOD), 0.0, 0.001, "dopo un blocco riparte dal tempo vero")
	assert_almost(p.shift_usec(90_000_100, 0.0), 0.0, 0.001, "frequenza ignota: nessuna regolazione")
