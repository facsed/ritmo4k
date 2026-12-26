## Lettore della posizione audio: consegna una misura una volta sola e si chiude senza bloccarsi.
extends TestCase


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
