## Benchmark del parser: lettura completa e solo intestazioni di mappe sintetiche da 1.200 note.
extends TestCase

const Bench := preload("res://tests/unit/perf/test_perf_library.gd")


func test_parser_intestazioni_e_completo() -> void:
	var texts: PackedStringArray = []
	for i in 40:
		texts.append(Bench.osu_text(i, 1200, i % 4 == 3))
	var report: Dictionary = {}
	var best_h: float = INF
	var best_f: float = INF
	for k in 3:
		var t0: int = Time.get_ticks_usec()
		for t in texts:
			var h: BeatmapData = OsuParser.parse_text_report(t, "", true, report)
			assert_true(h != null and h.hit_objects.is_empty() and h.title != "")
		var t1: int = Time.get_ticks_usec()
		for t in texts:
			var b: BeatmapData = OsuParser.parse_text_report(t, "", false, report)
			assert_eq(b.hit_objects.size(), 1200)
		var t2: int = Time.get_ticks_usec()
		best_h = minf(best_h, (t1 - t0) / 1000.0 / texts.size())
		best_f = minf(best_f, (t2 - t1) / 1000.0 / texts.size())
	print("    [bench] parser, mappa da 1.200 note: solo intestazioni %.3f ms, completo %.2f ms" % [best_h, best_f])
	assert_true(best_h < best_f / 3.0, "le intestazioni costano molto meno del parsing completo")
