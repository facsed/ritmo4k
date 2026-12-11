## Misura statistica del filtro dell'orologio con campioni sintetici (generatore a seed fisso).
## Scenari: 60 e 120 Hz, audio a blocchi di 10,7–42,7 ms, jitter σ 8–20 ms, picchi ±25 ms al 10%,
## deriva ±500 ppm. Criteri (sull'uscita, in ms reali, dopo 5 s di aggancio):
##   bias medio entro ±0,5 ms, p99 dell'errore sotto 4 ms, uscita monotona,
##   deriva agganciata entro 5 s (senza rumore l'errore resta sotto 0,5 ms dopo 5 s).
## Lo stesso generatore misura anche il vecchio filtro asimmetrico della v0.2 (stampato a video):
## il suo bias in anticipo è di +4,7…+20,8 ms negli stessi scenari.
extends TestCase

const Gen := preload("res://tests/unit/runtime/clock_signal_generator.gd")
const Legacy := preload("res://tests/unit/runtime/legacy_clock_smoother.gd")

const DURATION_S := 150.0
## Il bias è una media: con σ = 20 ms l'uscita del filtro ha un errore correlato su ~1 s, e la
## media di un solo run di 145 s oscilla di ±0,3 ms da un seed all'altro. Per misurare il bias
## SISTEMATICO ogni scenario è la media di 3 run (seed e blocco diversi: 435 s, ±0,15 ms).
const BLOCKS: Array[float] = [10.67, 21.33, 42.67]


## Gruppi di generatori: un gruppo per (fps, σ, deriva), un run per dimensione del blocco.
func _scenarios() -> Array[Array]:
	var out: Array[Array] = []
	var seed: int = 100
	for fps in [60.0, 120.0]:
		for sigma in [8.0, 20.0]:
			for drift in [500.0, -500.0]:
				var group: Array = []
				for block in BLOCKS:
					var g: RefCounted = Gen.new()
					g.set("fps", fps)
					g.set("sigma_ms", sigma)
					g.set("drift_ppm", drift)
					g.set("block_ms", block)
					g.set("duration_s", DURATION_S)
					seed += 1
					g.set("seed", seed)
					group.append(g)
				out.append(group)
	return out


## Media del bias del gruppo, p99 peggiore, monotonia di tutti i run.
func _run_group(group: Array, make_filter: Callable) -> Dictionary:
	var bias: float = 0.0
	var p99: float = 0.0
	var mono: bool = true
	for g in group:
		var r: Dictionary = (g as RefCounted).call("run", make_filter.call())
		bias += float(r["bias"]) / group.size()
		p99 = maxf(p99, float(r["p99"]))
		mono = mono and bool(r["monotonic"])
	return {"bias": bias, "p99": p99, "monotonic": mono}


func test_nuovo_filtro_bias_p99_monotono() -> void:
	var worst_bias: float = 0.0
	var worst_p99: float = 0.0
	for group in _scenarios():
		var r: Dictionary = _run_group(group, func() -> RefCounted: return ClockSmoother.new())
		var name: String = str((group[0] as RefCounted).call("describe")).get_slice(", blocco", 0)
		name += ", deriva " + str((group[0] as RefCounted).get("drift_ppm"))
		assert_almost(float(r["bias"]), 0.0, 0.5, "bias " + name)
		assert_true(float(r["p99"]) < 4.0, "p99 %.2f ms con %s" % [float(r["p99"]), name])
		assert_true(bool(r["monotonic"]), "uscita monotona con " + name)
		print("    nuovo   %-28s bias %+.2f ms  p99 %.2f ms" % [name, float(r["bias"]), float(r["p99"])])
		if absf(float(r["bias"])) > absf(worst_bias):
			worst_bias = float(r["bias"])
		worst_p99 = maxf(worst_p99, float(r["p99"]))
	print("    filtro nuovo: bias peggiore %+.2f ms, p99 peggiore %.2f ms" % [worst_bias, worst_p99])


func test_nuovo_filtro_a_rate_diverso() -> void:
	# A 1,5× gli scarti in ms mappa sono più grandi, ma in ms reali devono restare uguali.
	for rate in [0.75, 1.5, 2.0]:
		var g: RefCounted = Gen.new()
		g.set("fps", 60.0)
		g.set("sigma_ms", 20.0)
		g.set("rate", rate)
		g.set("duration_s", DURATION_S)
		var r: Dictionary = g.call("run", ClockSmoother.new())
		assert_almost(float(r["bias"]), 0.0, 0.5, "bias a rate %.2f" % rate)
		assert_true(float(r["p99"]) < 4.0, "p99 a rate %.2f" % rate)
		assert_true(bool(r["monotonic"]))


func test_aggancio_deriva_entro_5_s() -> void:
	# Senza rumore resta solo la dinamica del loop: con 500 ppm di deriva e una stima iniziale
	# sbagliata di ±30 ms, dopo 5 s l'errore deve essere sotto 0,5 ms.
	for fps in [60.0, 120.0]:
		for start_err in [0.0, 30.0, -30.0]:
			for drift in [500.0, -500.0]:
				var g: RefCounted = Gen.new()
				g.set("fps", fps)
				g.set("sigma_ms", 0.0)
				g.set("spike_prob", 0.0)
				g.set("drift_ppm", drift)
				g.set("start_error_ms", start_err)
				g.set("duration_s", 30.0)
				var f := ClockSmoother.new()
				var r: Dictionary = g.call("run", f)
				assert_true(float(r["max_abs"]) < 0.5, "errore massimo dopo 5 s %.3f ms (%d Hz, start %+d, %+d ppm)" % [
					float(r["max_abs"]), roundi(fps), roundi(start_err), roundi(drift)])
				assert_almost(f.frequency_correction_ppm(), drift, 50.0, "frequenza imparata")


func test_vecchio_filtro_misurato() -> void:
	# Non è un requisito del gioco: documenta (e stampa) il difetto del filtro della v0.2.
	var min_bias: float = INF
	var max_bias: float = -INF
	for group in _scenarios():
		var r: Dictionary = _run_group(group, func() -> RefCounted: return Legacy.new())
		min_bias = minf(min_bias, float(r["bias"]))
		max_bias = maxf(max_bias, float(r["bias"]))
	print("    filtro vecchio (v0.2): bias da %+.2f a %+.2f ms (in anticipo)" % [min_bias, max_bias])
	assert_true(min_bias > 3.0, "il vecchio filtro anticipa sistematicamente l'orologio")
