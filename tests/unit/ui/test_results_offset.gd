## "Applica lo scarto medio" dei Risultati: segno e unità dell'offset della mappa (ms di brano).
extends TestCase


class FakeClock extends SongClock:
	var now_raw: float = 0.0

	func raw_time_ms() -> float:
		return now_raw


func _events(offsets: Array[float]) -> Array[HitEvent]:
	var out: Array[HitEvent] = []
	for i in offsets.size():
		out.append(HitEvent.make(i, Judgement.Type.GREAT, offsets[i], 1000.0 + i * 500.0, 0))
	return out


func test_scarto_positivo_aumenta_l_offset_della_mappa() -> void:
	var ev: Array[HitEvent] = _events([8.0, 10.0, 12.0])
	assert_almost(CalibrationMath.map_offset_after_results(0.0, ev, 1.0), 10.0, 0.001, "rate 1: stesso valore")
	assert_almost(CalibrationMath.map_offset_after_results(5.0, ev, 1.0), 15.0, 0.001, "si somma all'offset attuale")
	assert_almost(CalibrationMath.map_offset_after_results(0.0, ev, 1.5), 15.0, 0.001, "rate 1,5: ms di brano = reali × 1,5")
	assert_almost(CalibrationMath.map_offset_after_results(0.0, _events([-6.0]), 0.75), -5.0, 0.001,
			"scarto negativo, arrotondato al ms")
	var empty: Array[HitEvent] = []
	assert_almost(CalibrationMath.map_offset_after_results(7.0, empty, 1.0), 7.0, 0.001, "nessun tocco: invariato")


## Catena completa col clock: a rate 1,5 un giocatore in ritardo di 10 ms reali tocca 15 ms di
## brano dopo la nota. Con l'offset della mappa applicato il tocco torna esattamente in tempo.
func test_dopo_l_applicazione_lo_scarto_torna_zero() -> void:
	var rate: float = 1.5
	var note_ms: float = 4000.0
	var late_real_ms: float = 10.0
	var c := FakeClock.new()
	c.set_rate(rate)
	c.configure_offsets(0.0, 0.0, 0.0, 0.0)
	c.now_raw = note_ms + late_real_ms * rate
	# Scarto come lo calcola il ruleset: (tocco − nota) / rate, in ms reali.
	var before: float = (c.time_ms() - note_ms) / rate
	assert_almost(before, late_real_ms, 0.001)
	var new_map: float = CalibrationMath.map_offset_after_results(0.0, _events([before]), rate)
	c.configure_offsets(0.0, 0.0, new_map, 0.0)
	var after: float = (c.time_ms() - note_ms) / rate
	assert_almost(after, 0.0, 0.001, "con l'offset della mappa il tocco è in tempo")
	c._player.free()
	c.free()
