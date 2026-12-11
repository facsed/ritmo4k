## Test della diagnostica dell'orologio: buffer di 30 s, statistiche ed esportazione CSV.
extends TestCase


func _filled(seconds: float, hz: float, err: float) -> ClockDiagnostics:
	var d := ClockDiagnostics.new()
	var n: int = int(seconds * hz)
	for i in n:
		var usec: int = int(float(i) * 1_000_000.0 / hz)
		var t: float = float(usec) / 1000.0
		d.record(usec, t, 3.0, 10.0, t + err, t, err, 12.0, 1.0)
	return d


func test_finestra_di_30_secondi() -> void:
	var d: ClockDiagnostics = _filled(40.0, 120.0, 0.0)
	assert_true(d.sample_count() <= int(30.0 * 120.0) + 1, "tiene solo gli ultimi 30 s (%d)" % d.sample_count())
	assert_true(d.sample_count() >= int(30.0 * 120.0) - 1)
	d.free()


func test_statistiche() -> void:
	var d: ClockDiagnostics = _filled(10.0, 60.0, 2.0)
	var s: Dictionary = d.stats(5.0)
	assert_almost(float(s["err_mean"]), 2.0, 0.001)
	assert_almost(float(s["err_std"]), 0.0, 0.001)
	assert_almost(float(s["freq_ppm"]), 12.0, 0.001)
	assert_almost(float(s["rate_hz"]), 60.0, 1.0)
	d.free()


func test_esportazione_csv() -> void:
	var d: ClockDiagnostics = _filled(2.0, 50.0, 1.5)
	var path: String = "user://test_diagnostica_orologio.csv"
	assert_eq(d.export_csv(path), path)
	var lines: PackedStringArray = FileAccess.get_file_as_string(path).strip_edges().split("\n")
	assert_eq(lines[0], "sys_usec,playback_pos_ms,since_last_mix_ms,output_latency_ms,raw_audio_ms,filter_ms,err_ms,freq_ppm,rate")
	assert_eq(lines.size(), 101, "intestazione + 100 campioni")
	assert_eq(lines[1].split(",")[6], "1.500", "colonna err_ms")
	DirAccess.remove_absolute(path)
	d.free()
