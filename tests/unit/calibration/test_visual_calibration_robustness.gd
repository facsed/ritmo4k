## Regressione v0.6 (piano 3.6): crash nel wizard, fase 2 "tocca a vista senza audio".
## La prova a vista ora usa VisualCalibrationSession (griglia di battiti infinita) e
## CalibrationStats ha guardie contro NAN/INF: qui i casi limite che prima erano scoperti.
extends TestCase


func _no_nan(e: CalibrationStats.Estimate, label: String) -> void:
	assert_true(is_finite(e.offset_ms), label + ": offset finito")
	assert_true(is_finite(e.median_ms), label + ": mediana finita")
	assert_true(is_finite(e.mad_sigma_ms), label + ": dispersione finita")


func test_tocchi_a_raffica() -> void:
	var s := VisualCalibrationSession.new()
	s.start(120.0, 1000.0, 4)
	# 200 tocchi in 1 secondo, dal battito 4 in poi (3000..4000 ms): al massimo 1 per battito.
	for i in 200:
		s.add_tap(3000.0 + i * 5.0)
	assert_true(s.sample_count() <= 3, "al massimo un campione per battito (%d)" % s.sample_count())
	assert_eq(s.taps_total(), 200)
	var e: CalibrationStats.Estimate = CalibrationStats.compute(s.deltas())
	_no_nan(e, "raffica")


func test_nessun_tocco_per_120_secondi() -> void:
	var s := VisualCalibrationSession.new()
	s.start(120.0, 1000.0, 4)
	var t: float = 0.0
	var st: int = VisualCalibrationSession.State.RUNNING
	while t <= 120000.0:
		st = s.update(t)
		t += 16.7
	assert_eq(st, VisualCalibrationSession.State.INSUFFICIENT, "timeout pulito: campioni insufficienti")
	assert_eq(s.sample_count(), 0)


func test_griglia_infinita_oltre_la_traccia() -> void:
	var s := VisualCalibrationSession.new()
	s.start(120.0, 1000.0, 4, 200, 10_000_000.0)
	# tocchi ben oltre i 60 s della traccia: nessun indice fuori limite, battiti nuovi validi
	for k in range(500, 540):
		assert_true(s.add_tap(1000.0 + k * 500.0 + 12.0), "battito %d" % k)
	assert_eq(s.sample_count(), 40)
	assert_almost(CalibrationStats.median(s.deltas()), 12.0, 0.001)


func test_completa_a_16_campioni_e_tetto() -> void:
	var s := VisualCalibrationSession.new()
	s.start(120.0, 1000.0, 4)
	for k in range(4, 4 + VisualCalibrationSession.TARGET_SAMPLES):
		s.add_tap(1000.0 + k * 500.0 + 20.0)
	assert_eq(s.update(1000.0 + 30 * 500.0), VisualCalibrationSession.State.COMPLETE)
	var big := VisualCalibrationSession.new()
	big.start(120.0, 0.0, 0, VisualCalibrationSession.MAX_SAMPLES, 1e9)
	for k in 500:
		big.add_tap(k * 500.0)
	assert_eq(big.sample_count(), VisualCalibrationSession.MAX_SAMPLES, "tetto di memoria")


func test_bpm_non_valido() -> void:
	var s := VisualCalibrationSession.new()
	s.start(0.0)
	assert_almost(s.period_ms, 500.0, 0.001, "bpm 0 → 120 BPM")
	s.start(NAN)
	assert_almost(s.period_ms, 500.0, 0.001)
	assert_false(s.add_tap(NAN), "tocco non finito ignorato")


func test_statistiche_degeneri() -> void:
	var cases: Array[PackedFloat64Array] = [
		PackedFloat64Array([]),
		PackedFloat64Array([12.0]),
		PackedFloat64Array([5.0, 5.0, 5.0, 5.0, 5.0, 5.0]),
		PackedFloat64Array([-9999.0, 10.0, 10.5, 11.0]),
		PackedFloat64Array([INF, NAN, -INF]),
	]
	for c in cases:
		var a: CalibrationStats.Estimate = CalibrationStats.compute(c)
		var b: CalibrationStats.Estimate = CalibrationStats.compute(c)
		_no_nan(a, str(c))
		assert_eq(a.offset_ms, b.offset_ms, "deterministico " + str(c))
		assert_false(a.is_reliable, "troppo pochi campioni: mai affidabile " + str(c))
	var one: CalibrationStats.Estimate = CalibrationStats.compute(PackedFloat64Array([12.0]))
	assert_almost(one.mad_sigma_ms, 0.0, 0.0001, "un campione: dispersione 0")
	assert_almost(one.offset_ms, 12.0, 0.0001)
	var same: CalibrationStats.Estimate = CalibrationStats.compute(PackedFloat64Array([5.0, 5.0, 5.0, 5.0, 5.0, 5.0]))
	assert_eq(same.inlier_count, 6, "MAD = 0: nessun campione scartato")
	var out: CalibrationStats.Estimate = CalibrationStats.compute(PackedFloat64Array([-9999.0, 10.0, 10.5, 11.0]))
	assert_eq(out.outlier_count, 1, "l'outlier estremo è scartato")
	assert_almost(out.offset_ms, 10.5, 0.01)


func test_rientro_multiplo_nella_prova_a_vista() -> void:
	var flow := CalibrationFlow.new(BeatmapData.Mode.MANIA, OffsetConfig.PROFILE_WIRED, 0.0, 0.0)
	flow.start_align()
	for cycle in 10:
		flow.start_align_tap()
		assert_eq(flow.step, CalibrationFlow.Step.ALIGN_TAP)
		assert_eq(flow.add_align_tap(3000.0 + cycle), 1, "ciclo %d: si riparte da zero campioni" % cycle)
		flow.cancel_align_tap()
		assert_eq(flow.step, CalibrationFlow.Step.ALIGN)
		assert_eq(flow.add_align_tap(3500.0), 0, "dopo Annulla i tocchi non contano")
	assert_almost(flow.visual_offset_ms, 0.0, 0.001, "Annulla non cambia l'offset visivo")


func test_fine_prova_con_pochi_tocchi() -> void:
	var flow := CalibrationFlow.new(BeatmapData.Mode.MANIA, OffsetConfig.PROFILE_WIRED, 0.0, 7.0)
	flow.start_align()
	flow.start_align_tap()
	flow.add_align_tap(3010.0)
	flow.add_align_tap(3510.0)
	# la traccia finisce: la prova si chiude da sola e non cambia l'offset
	assert_true(flow.align_tap_should_end(CalibrationChart.DURATION_MS))
	var e: CalibrationStats.Estimate = flow.finish_align_tap()
	assert_false(e.is_reliable)
	assert_almost(flow.visual_offset_ms, 7.0, 0.001)
	assert_eq(flow.step, CalibrationFlow.Step.ALIGN)
