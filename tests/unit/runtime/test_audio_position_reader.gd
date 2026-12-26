## Lettore della posizione audio: consegna una misura una volta sola e si chiude senza bloccarsi.
extends TestCase


func test_legge_solo_a_mixer_fermo() -> void:
	# Blocchi di Android: due passi da 6 ms ogni 23,2, spesso due blocchi di fila. Sguardi ogni 2 ms.
	var w := AudioPositionReader.IdleWatch.new(AudioPositionReader.IDLE_MOBILE_USEC)
	w.reset(0)
	var reads: int = 0
	for t in range(0, 4_640_000, 2000):
		var turn: int = t % 46_400
		var step: int = mini(turn / 6000, 3)
		if w.look((t / 46_400) * 4 + step, t):
			reads += 1
			assert_true(turn > 24_000 and turn < 40_000, "lettura a %d us dall'inizio del giro" % turn)
	assert_true(reads >= 99, "una lettura per giro: %d" % reads)


func test_mixer_mai_fermo() -> void:
	var w := AudioPositionReader.IdleWatch.new()
	w.reset(0)
	var reads: int = 0
	for t in range(0, 10_000_000, 2000):
		reads += int(w.look(t / 4000, t))
	assert_true(reads >= 4 and reads <= 5, "solo letture forzate: %d" % reads)


func test_segue_e_si_ferma() -> void:
	var r := AudioPositionReader.new()
	var into := PackedFloat64Array([0.0, 0.0])
	assert_eq(r.take(into), -1, "nessuna misura prima di cominciare")
	var stream := AudioStreamGenerator.new()
	r.follow(stream.instantiate_playback())
	var stamp: int = -1
	var deadline: int = Time.get_ticks_msec() + 2000
	while stamp < 0 and Time.get_ticks_msec() < deadline:
		OS.delay_msec(1)
		stamp = r.take(into)
	assert_true(stamp > 0 and stamp <= Time.get_ticks_usec(), "misura con il suo istante")
	r.follow(null)
	assert_eq(r.take(into), -1, "misure buttate alla fine")
	r.close()
	r.close()
	assert_true(r._thread == null, "thread chiuso")
