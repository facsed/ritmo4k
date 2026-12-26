## Ora vera dei tocchi: accoppiamento con quelli consegnati da Godot e tempo di giudizio.
extends TestCase


func test_eta_del_tocco() -> void:
	var t := TouchTimes.new()
	t.record(0, true, 1_000_000)
	assert_eq(t.take(0, true, 1_030_000), 30_000, "età")
	assert_eq(t.take(0, true, 1_030_000), 0, "ritirato una volta sola")


func test_dita_e_rilasci_separati() -> void:
	var t := TouchTimes.new()
	t.record(0, true, 1_000_000)
	t.record(1, true, 1_005_000)
	t.record(0, false, 1_010_000)
	assert_eq(t.take(1, true, 1_020_000), 15_000, "secondo dito")
	assert_eq(t.take(0, false, 1_020_000), 10_000, "rilascio")
	assert_eq(t.take(0, true, 1_020_000), 20_000, "primo dito")


func test_ordine_dello_stesso_dito() -> void:
	var t := TouchTimes.new()
	t.record(0, true, 1_000_000)
	t.record(0, true, 1_050_000)
	assert_eq(t.take(0, true, 1_060_000), 60_000, "il primo")
	assert_eq(t.take(0, true, 1_060_000), 10_000, "poi il secondo")


func test_tocchi_vecchi_o_assenti() -> void:
	var t := TouchTimes.new()
	assert_eq(t.take(0, true, 5_000_000), 0, "nessuna registrazione")
	t.record(0, true, 1_000_000)
	assert_eq(t.take(0, true, 1_000_000 + TouchTimes.MAX_AGE_USEC + 1), 0, "troppo vecchio")
	t.record(0, true, 2_000_010)
	assert_eq(t.take(0, true, 2_000_000), 0, "mai nel futuro")


func test_tasti_separati_dalle_dita() -> void:
	assert_eq(TouchTimes.godot_key(32), int(KEY_D))
	assert_eq(TouchTimes.godot_key(39), int(KEY_K))
	assert_eq(TouchTimes.godot_key(16), int(KEY_9))
	assert_eq(TouchTimes.godot_key(4), 0, "Indietro non è un tasto di gioco")
	var t := TouchTimes.new()
	t.record(0, true, 1_000_000)
	t.record(TouchTimes.KEY_INDEX + int(KEY_D), true, 1_004_000)
	assert_eq(t.take(TouchTimes.KEY_INDEX + int(KEY_K), true, 1_010_000), 0, "altro tasto")
	assert_eq(t.take(TouchTimes.KEY_INDEX + int(KEY_D), true, 1_010_000), 6_000)


func test_fuori_da_android_non_si_aggancia() -> void:
	assert_false(TouchTimes.new().attach(), "solo su Android")


class FixedClock extends SongClock:
	func raw_time_ms() -> float:
		return 1000.0


func test_tempo_di_giudizio_al_rate() -> void:
	var c := FixedClock.new()
	c.set_rate(1.5)
	assert_almost(c.time_ms_ago(20_000), 1000.0, 0.001, "da fermo il tempo non scorre")
	c._running = true
	assert_almost(c.time_ms_ago(20_000), 970.0, 0.001, "20 ms reali = 30 ms di brano a 1,5x")
	c.free()


func test_eta_precisa_solo_se_credibile() -> void:
	assert_eq(TouchTimes.refine_age(7_640, 8), 7_640, "nanosecondi: niente arrotondamento")
	assert_eq(TouchTimes.refine_age(90_000, 8), 8_000, "orologi diversi: vale quella in ms")
	assert_eq(TouchTimes.refine_age(-500, 0), 0, "mai nel futuro")
