## SongClock: formule degli offset a 3 livelli, cambio di dispositivo, input non accumulato.
## Il clock viene avviato e subito messo in pausa: il tempo resta fermo e i conti sono esatti.
extends TestCase


func _paused_clock(at_ms: float, rate: float = 1.0) -> SongClock:
	var c := SongClock.new()
	c.set_rate(rate)
	c.start(at_ms, false)
	c.pause()
	return c


func _free_clock(c: SongClock) -> void:
	c._player.free()  # fuori dall'albero il player non è ancora figlio del clock
	c.free()


func test_giudizio_e_visivo_a_rate_1() -> void:
	var c := _paused_clock(1000.0)
	c.configure_offsets(30.0, 20.0, 5.0, 25.0)
	assert_almost(c.raw_time_ms(), 1000.0, 2.0, "audio filtrato senza offset")
	assert_almost(c.judge_time_ms(), 1000.0 - 30.0 - 5.0, 2.0, "dispositivo + mappa (mp3 no: non è un mp3)")
	assert_almost(c.time_ms(), c.judge_time_ms(), 0.001, "time_ms è l'alias del tempo di giudizio")
	assert_almost(c.visual_time_ms(), c.judge_time_ms() - 20.0, 0.001)
	assert_almost(c.visual_time_at(500.0), 480.0, 0.001)
	_free_clock(c)


func test_rate_scala_solo_gli_offset_reali() -> void:
	var c := _paused_clock(1000.0, 1.5)
	c.configure_offsets(20.0, -10.0, 8.0, 0.0)
	# dispositivo 20 ms reali = 30 ms di brano; mappa 8 ms di brano restano 8
	assert_almost(c.judge_offset_ms(), 38.0, 0.001)
	assert_almost(c.judge_time_ms(), 1000.0 - 38.0, 3.0)
	# visivo −10 ms reali = note 15 ms di brano prima
	assert_almost(c.visual_time_at(1000.0), 1015.0, 0.001)
	_free_clock(c)


func test_offset_mp3_solo_per_i_file_mp3() -> void:
	var c := _paused_clock(1000.0)
	c.configure_offsets(0.0, 0.0, 0.0, 25.0)
	assert_almost(c.judge_offset_ms(), 0.0, 0.001, "nessuno stream mp3: offset mp3 ignorato")
	c.is_mp3 = true
	assert_almost(c.judge_offset_ms(), 25.0, 0.001)
	c.load_stream(AudioStreamMP3.new())
	assert_true(c.is_mp3, "riconosciuto dal tipo di stream")
	c.load_stream(AudioStreamWAV.new())
	assert_false(c.is_mp3)
	_free_clock(c)


func test_regola_cambio_dispositivo() -> void:
	assert_false(SongClock.device_change_detected("Default", 15.0, "Default", 22.0), "7 ms: rumore")
	assert_true(SongClock.device_change_detected("Default", 15.0, "Default", 160.0), "Bluetooth: +145 ms")
	assert_true(SongClock.device_change_detected("Casse", 15.0, "Cuffie", 15.0), "nome cambiato")


func test_input_non_accumulato_solo_in_partita() -> void:
	var before: bool = Input.use_accumulated_input
	Input.use_accumulated_input = true
	# (TouchInputRouter legge Settings e qui non ci sono autoload: si prova l'oggetto che usa.)
	var m := ImmediateInputMode.new()
	m.engage()
	m.engage()  # due volte: deve ricordare comunque il valore originale
	assert_false(Input.use_accumulated_input, "in partita: eventi uno per uno")
	m.release()
	assert_true(Input.use_accumulated_input, "all'uscita: ripristinato")
	Input.use_accumulated_input = false
	m.engage()
	m.release()
	assert_false(Input.use_accumulated_input, "ripristina il valore che c'era, non sempre true")
	Input.use_accumulated_input = before
