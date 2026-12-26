## Test della statistica robusta della calibrazione (CalibrationStats) e della mappa sintetica.
extends TestCase

## Jitter deterministico (σ ≈ 6 ms) a coppie simmetriche: +a, −a. Con un numero pari di valori
## media e mediana sono esattamente 0.
const PAIRS: Array[float] = [1.0, 2.0, 3.0, 5.0, 6.0, 8.0, 11.0, 4.0, 7.0, 9.0]


func _jitter(i: int) -> float:
	return PAIRS[(i / 2) % PAIRS.size()] * (1.0 if i % 2 == 0 else -1.0)


func _centered(center: float, count: int) -> PackedFloat64Array:
	var out := PackedFloat64Array()
	for i in count:
		out.append(center + _jitter(i))
	return out


func test_caso_del_rapporto_45_ms_con_outlier() -> void:
	# 20 tocchi centrati su +45 ms + 4 outlier a +200 ms → 45 ± 1, affidabile.
	var x: PackedFloat64Array = _centered(45.0, 20)
	for i in 4:
		x.append(200.0)
	var e: CalibrationStats.Estimate = CalibrationStats.compute(x)
	assert_almost(e.offset_ms, 45.0, 1.0, "media troncata degli inlier")
	assert_eq(e.outlier_count, 4, "i 4 tocchi a +200 sono outlier")
	assert_eq(e.inlier_count, 20)
	assert_true(e.is_reliable, e.reason)
	# variante: 16 buoni + 4 outlier (20 in tutto)
	var y: PackedFloat64Array = _centered(45.0, 16)
	for i in 4:
		y.append(200.0)
	var f: CalibrationStats.Estimate = CalibrationStats.compute(y)
	assert_almost(f.offset_ms, 45.0, 1.0)
	assert_true(f.is_reliable, f.reason)


func test_caso_del_rapporto_uniforme_40_ms_non_affidabile() -> void:
	# Tocchi sparsi uniformemente su ±40 ms: σ_MAD ≈ 30 > 18 → da ripetere.
	var x := PackedFloat64Array()
	for i in 20:
		x.append(-40.0 + 80.0 * float(i) / 19.0)
	var e: CalibrationStats.Estimate = CalibrationStats.compute(x)
	assert_false(e.is_reliable)
	assert_true(e.mad_sigma_ms > CalibrationStats.MAX_SIGMA_MS, "σ_MAD %.1f" % e.mad_sigma_ms)
	assert_true("irregolari" in e.reason, e.reason)


func test_mediana_mad_media_troncata() -> void:
	var v := PackedFloat64Array([1.0, 2.0, 3.0, 4.0, 100.0])
	assert_almost(CalibrationStats.median(v), 3.0)
	# distanze dalla mediana: 2,1,0,1,97 → mediana 1 → σ_MAD 1,4826
	assert_almost(CalibrationStats.mad_sigma(v, 3.0), 1.4826, 0.0001)
	var ten := PackedFloat64Array([-50.0, 1.0, 2.0, 3.0, 4.0, 5.0, 6.0, 7.0, 8.0, 90.0])
	assert_almost(CalibrationStats.trimmed_mean(ten, 0.1), 4.5, 0.0001, "tolti un valore per coda")
	assert_almost(CalibrationStats.median(PackedFloat64Array([1.0, 2.0])), 1.5)


func test_soglia_minima_outlier_15_ms() -> void:
	# Tocchi quasi identici (σ_MAD ≈ 0): un tocco a +12 ms dalla mediana NON è un outlier.
	var x := PackedFloat64Array()
	for i in 14:
		x.append(30.0)
	x.append(42.0)
	x.append(60.0)
	var e: CalibrationStats.Estimate = CalibrationStats.compute(x)
	assert_eq(e.outlier_count, 1, "solo il +30 oltre i 15 ms")


func test_troppo_pochi_inlier() -> void:
	var e: CalibrationStats.Estimate = CalibrationStats.compute(_centered(20.0, 8))
	assert_false(e.is_reliable)
	assert_eq(e.inlier_count, 8)
	assert_true("pochi" in e.reason, e.reason)
	var empty: CalibrationStats.Estimate = CalibrationStats.compute(PackedFloat64Array())
	assert_false(empty.is_reliable)
	assert_true(empty.reason != "")


func test_intervallo_di_confidenza() -> void:
	assert_almost(CalibrationStats.t_critical_95(1), 12.706, 0.001)
	assert_almost(CalibrationStats.t_critical_95(19), 2.093, 0.001)
	assert_almost(CalibrationStats.t_critical_95(1000), 1.96, 0.001)
	# 12 inlier molto sparsi ma sotto σ_MAD 18: è l'IC a bocciare la stima
	# (7 tocchi entro ±12 ms tengono bassa la MAD; 5 a ±38 ms allargano l'intervallo)
	var x := PackedFloat64Array([0.0, 2.0, -4.0, 6.0, -8.0, 10.0, -12.0, 38.0, -38.0, 38.0, -38.0, 38.0])
	var e: CalibrationStats.Estimate = CalibrationStats.compute(x)
	assert_true(e.mad_sigma_ms <= CalibrationStats.MAX_SIGMA_MS, "σ_MAD %.1f" % e.mad_sigma_ms)
	assert_true(e.ci95_half_ms > CalibrationStats.MAX_CI_MS, "IC %.1f" % e.ci95_half_ms)
	assert_false(e.is_reliable)
	assert_true("precisa" in e.reason, e.reason)


func test_tocchi_associati_ai_battiti() -> void:
	var beats: PackedFloat64Array = CalibrationChart.beat_times_ms(6000.0)  # 1000, 1500, ..., 5500
	var taps := PackedFloat64Array([1010.0, 1490.0, 2020.0, 2480.0,  # primi 4 battiti: aggancio
			3030.0, 3035.0,   # doppio tocco sullo stesso battito: conta il primo
			3760.0,           # +260 dal 3500 e −240 dal 4000: appartiene al 4000 (−240)
			4750.0,           # esattamente a metà (+250 dal 4500): finestra (−250, +250] → 4500
			5480.0])
	var d: PackedFloat64Array = CalibrationStats.taps_to_deltas(taps, beats)
	assert_eq(d, PackedFloat64Array([30.0, -240.0, 250.0, -20.0]))


func test_ritardo_oltre_mezzo_battito() -> void:
	# Sul telefono il ritardo può stare intorno a 250 ms, a metà fra due battiti da 500.
	var beats: PackedFloat64Array = CalibrationFlow.tap_beats()
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	for latency: float in [-60.0, 0.0, 45.0, 180.0, 240.0, 250.0, 260.0, 330.0]:
		var taps := PackedFloat64Array()
		for b in beats:
			taps.append(b + latency + rng.randfn(0.0, 10.0))
		taps[9] += 190.0  # un tocco sbagliato
		var e := CalibrationStats.compute(CalibrationStats.latency_deltas(taps, beats))
		assert_true(e.is_reliable, "%d ms: %s" % [roundi(latency), e.reason])
		assert_almost(e.offset_ms, latency, 8.0, "ritardo di %d ms" % roundi(latency))
	assert_eq(CalibrationStats.latency_deltas(PackedFloat64Array(), beats).size(), 0, "nessun tocco")


func test_catena_completa_calibrazione_e_giudizio() -> void:
	# Latenza audio 60 ms + latenza del tocco 15 ms: i tocchi arrivano 75 ms dopo i battiti.
	# La stima deve dare 75 ± 0,5; usata come offset del dispositivo, lo scarto medio torna 0 ± 0,5.
	var beats: PackedFloat64Array = CalibrationChart.beat_times_ms(13000.0)  # 24 battiti
	var taps := PackedFloat64Array()
	for i in beats.size():
		taps.append(beats[i] + 75.0 + (_jitter(i - 4) * 0.5 if i >= 4 else 0.0))
	var e: CalibrationStats.Estimate = CalibrationStats.compute(CalibrationStats.taps_to_deltas(taps, beats))
	assert_eq(e.sample_count, 20, "24 battiti − 4 di aggancio")
	assert_almost(e.offset_ms, 75.0, 0.5)
	assert_true(e.is_reliable, e.reason)
	var mean_err: float = 0.0
	for i in range(4, beats.size()):
		var judged: float = OffsetConfig.judge_time_ms(taps[i], e.offset_ms, 1.0, 0.0, false, 0.0)
		mean_err += (judged - beats[i]) / float(beats.size() - 4)
	assert_almost(mean_err, 0.0, 0.5, "con l'offset salvato i tocchi sono in orario")


func test_mappa_sintetica() -> void:
	var m: BeatmapData = CalibrationChart.make_beatmap()
	assert_eq(m.mode, BeatmapData.Mode.MANIA)
	assert_eq(m.hit_objects.size(), 118, "battiti da 1 s a 59,5 s ogni 500 ms")
	assert_eq(m.hit_objects[0].time_ms, 1000)
	assert_eq(m.hit_objects[1].time_ms - m.hit_objects[0].time_ms, 500)
	assert_eq(m.hit_objects[5].column, 1, "colonne a giro")
	assert_eq(m.hit_objects[5].index, 5)
	assert_almost(m.bpm_at(2000.0), 120.0, 0.001)
	assert_eq(m.key_count(), 4)
	var fixed: BeatmapData = CalibrationChart.make_beatmap(5000.0, 500.0, 1000.0, 4, 2)
	for o in fixed.hit_objects:
		assert_eq(o.column, 2)
