## Ritardi visibili: contano solo quelli che la coda non recupera.
extends TestCase

const PERIOD := 1.0e6 / 120.0


func test_avvii_irregolari_non_contano() -> void:
	var d := VisibleDelays.new()
	for i in 1000:
		# Periodo vero leggermente diverso da quello dichiarato, un avvio su dieci in ritardo.
		d.push(int(1.0e6 + i * 8303.0 + (8000.0 if i % 10 == 9 else 0.0)), PERIOD)
	assert_eq(d.count, 0)


func test_ritardi_che_restano() -> void:
	var d := VisibleDelays.new()
	for i in 1000:
		var lost: int = (1 if i >= 300 else 0) + (3 if i >= 700 else 0)
		d.push(int(1.0e6 + (i + lost) * PERIOD), PERIOD)
	assert_eq(d.count, 4, "uno da un periodo e uno da tre")


func test_avvii_oscillanti_senza_fotogrammi_persi() -> void:
	# Cinque avvii in ritardo di un periodo, poi il gioco recupera: lo schermo non ha saltato nulla.
	var d := VisibleDelays.new()
	for i in 1000:
		var behind: float = PERIOD if i % 40 >= 20 and i % 40 < 25 else 0.0
		d.push(int(1.0e6 + i * PERIOD + behind), PERIOD)
	assert_eq(d.count, 0)


func test_pausa() -> void:
	var d := VisibleDelays.new()
	d.push(1_000_000, PERIOD)
	d.pause()
	for i in 10:
		d.push(int(9.0e6 + i * PERIOD), PERIOD)
	assert_eq(d.count, 0)
