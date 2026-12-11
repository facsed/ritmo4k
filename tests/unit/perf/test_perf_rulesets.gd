## Benchmark dei ruleset su mappe dense: tempo medio e massimo di update() + is_finished()
## per fotogramma, come li chiama il gameplay. Stampa i numeri; le soglie sono larghe
## (servono solo a scoprire regressioni grossolane, non a misurare la macchina).
extends TestCase


func _report(label: String, r: Ruleset, m: Dictionary) -> float:
	var frames: int = maxi(1, int(m["frames"]))
	var avg: float = float(m["usec"]) / frames
	var upd: float = float(m["update_usec"]) / frames
	print("    [bench] %s: update %.1f us + is_finished %.1f us = %.1f us medi, massimo %d us, %d fotogrammi" % [
		label, upd, avg - upd, avg, m["max_usec"], frames])
	assert_true(r.is_finished(), "partita conclusa")
	return avg


func test_mania_densa() -> void:
	var b: BeatmapData = PerfHelpers.dense_mania(6000)
	var r: Ruleset = Ruleset.create(b, PlaySettings.new())
	var avg: float = _report("4K 6000 note", r, PerfHelpers.simulate_frames(r))
	assert_true(avg < 300.0, "update medio sotto 0,3 ms (%.1f us)" % avg)


func test_taiko_densa() -> void:
	var b: BeatmapData = PerfHelpers.dense_taiko(5000)
	var r: Ruleset = Ruleset.create(b, PlaySettings.new())
	var avg: float = _report("Tamburo 5000 oggetti", r, PerfHelpers.simulate_frames(r))
	assert_true(avg < 300.0, "update medio sotto 0,3 ms (%.1f us)" % avg)
