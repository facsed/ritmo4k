## Conversione battito -> tempo (.sm/.ssc) contro risultati calcolati a mano, tolleranza 0,05 ms,
## e funzione pura dell'offset.
extends TestCase

const TOL := 0.05


func _p(a: Array) -> Array:
	var out: Array = []
	for e in a:
		out.append(PackedFloat64Array(e))
	return out


func _ms(t: SmTiming, beat: float) -> float:
	return t.beat_to_ms(beat)


func test_bpm_costante() -> void:
	var t: SmTiming = SmTiming.build(_p([[0, 120]]), [], [], [])
	assert_almost(_ms(t, 0.0), 0.0, TOL)
	assert_almost(_ms(t, 4.0), 2000.0, TOL)
	assert_almost(_ms(t, 4.0 / 3.0), 666.6667, TOL)
	assert_almost(_ms(t, -1.0), -500.0, TOL, "prima del battito 0")


func test_cambi_di_bpm() -> void:
	# 0..8 a 120 (4 s), poi 240 (0,25 s a battito)
	var t: SmTiming = SmTiming.build(_p([[0, 120], [8, 240]]), [], [], [])
	assert_almost(_ms(t, 8.0), 4000.0, TOL)
	assert_almost(_ms(t, 12.0), 5000.0, TOL)
	var t2: SmTiming = SmTiming.build(_p([[0, 120], [4, 60]]), [], [], [])
	assert_almost(_ms(t2, 6.0), 4000.0, TOL)


func test_stop_dopo_la_nota() -> void:
	var t: SmTiming = SmTiming.build(_p([[0, 120]]), _p([[4, 0.5]]), [], [])
	assert_almost(_ms(t, 4.0), 2000.0, TOL, "la nota sullo stop si giudica prima")
	assert_almost(_ms(t, 5.0), 3000.0, TOL, "2,0 + stop 0,5 + 0,5")


func test_delay_prima_della_nota() -> void:
	var t: SmTiming = SmTiming.build(_p([[0, 120]]), [], _p([[4, 0.25]]), [])
	assert_almost(_ms(t, 4.0), 2250.0, TOL)
	assert_almost(_ms(t, 5.0), 2750.0, TOL)
	var t2: SmTiming = SmTiming.build(_p([[0, 120]]), _p([[4, 0.5]]), _p([[4, 0.25]]), [])
	assert_almost(_ms(t2, 4.0), 2250.0, TOL, "delay prima, stop dopo")
	assert_almost(_ms(t2, 5.0), 3250.0, TOL)


func test_warp() -> void:
	var t: SmTiming = SmTiming.build(_p([[0, 120]]), [], [], _p([[8, 2]]))
	assert_true(t.is_warped(8.0))
	assert_true(t.is_warped(9.5))
	assert_false(t.is_warped(10.0))
	assert_false(t.is_warped(7.99))
	assert_almost(_ms(t, 10.0), 4000.0, TOL, "il warp non consuma tempo")
	assert_almost(_ms(t, 12.0), 5000.0, TOL)


func test_stop_e_warp_sulla_stessa_riga() -> void:
	var t: SmTiming = SmTiming.build(_p([[0, 120]]), _p([[8, 0.5]]), [], _p([[8, 2]]))
	assert_true(t.is_warped(8.0), "la nota sulla riga del warp non è giudicabile")
	assert_almost(_ms(t, 10.0), 4500.0, TOL, "4,0 + stop 0,5")
	assert_almost(_ms(t, 12.0), 5500.0, TOL)


func test_stop_negativo_diventa_warp() -> void:
	# -0,5 s a 120 BPM = 1 battito saltato
	var t: SmTiming = SmTiming.build(_p([[0, 120]]), _p([[8, -0.5]]), [], [])
	assert_true(t.is_warped(8.5))
	assert_false(t.is_warped(9.0))
	assert_almost(_ms(t, 9.0), 4000.0, TOL, "8 battiti (4 s), -0,5 s, +0,5 s")
	assert_almost(_ms(t, 10.0), 4500.0, TOL)
	# stop positivo e negativo sulla stessa riga si sommano: 0,25 - 0,75 = -0,5
	var t2: SmTiming = SmTiming.build(_p([[0, 120]]), _p([[8, 0.25], [8, -0.75]]), [], [])
	assert_almost(_ms(t2, 9.0), 4000.0, TOL)
	assert_almost(_ms(t2, 10.0), 4500.0, TOL)


func test_bpm_negativo_diventa_warp() -> void:
	# 120 -> -120 a battito 8 -> 120 a battito 12. Il tempo torna indietro di 2 s e si
	# recupera al battito 16 (12 + 2 s a 120 BPM = 4 battiti).
	var t: SmTiming = SmTiming.build(_p([[0, 120], [8, -120], [12, 120]]), [], [], [])
	assert_true(t.is_warped(8.0))
	assert_true(t.is_warped(15.5))
	assert_false(t.is_warped(16.0))
	assert_almost(_ms(t, 16.0), 4000.0, TOL)
	assert_almost(_ms(t, 17.0), 4500.0, TOL)
	assert_eq(t.bpm_changes.size(), 2, "il BPM negativo non resta tra i BPM")


func test_offset_funzione_pura() -> void:
	assert_almost(SmOffset.file_offset_ms(0.009), -9.0, 0.0001)
	assert_almost(SmOffset.file_offset_ms(-1.25), 1250.0, 0.0001)
	assert_almost(SmOffset.compensation_ms(0.0, {}, "X"), 0.0, 0.0001)
	assert_almost(SmOffset.compensation_ms(9.0, {"Pack A": 2.5}, "Pack A"), 11.5, 0.0001)
	assert_almost(SmOffset.compensation_ms(9.0, {"Pack A": 2.5}, "Altro"), 9.0, 0.0001)
	assert_almost(SmOffset.compensation_ms(9.0, {"": 7.0}, ""), 9.0, 0.0001, "senza pack niente voce di pack")
	assert_almost(SmOffset.total_offset_ms(0.009, 9.0, {"P": -4.0}, "P"), -9.0 + 9.0 - 4.0, 0.0001)
