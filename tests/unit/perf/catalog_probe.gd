## godot --headless --path . --script res://tests/unit/perf/catalog_probe.gd
## Tempi di calcolo e attesa worker. Nessun debounce, rendering o accesso al disco.
extends SceneTree

const Catalog := preload("res://src/ui/logic/song_catalog.gd")
const Fixture := preload("res://tests/unit/ui/test_song_catalog.gd")


func _initialize() -> void:
	var fixture := Fixture.new()
	for n in [0, 1, 10000, 20000]:
		var data: Array[BeatmapInfo] = fixture._fixture(n)
		for i in n:
			if i >= n * 0.8:
				var entry := data[i]
				entry.pack_name = "Luna"
				entry.folder_path = entry.folder_path.replace("/Pack/", "/Luna/")
				entry.osu_path = entry.osu_path.replace("/Pack/", "/Luna/")
		if OS.get_cmdline_user_args().has("--cycles"):
			if n == 20000:
				_measure_cycles(data)
			continue
		var catalog := Catalog.new(data)
		var start := Time.get_ticks_usec()
		var sorted := SongListLogic.sorted(data, "title")
		var elapsed := Time.get_ticks_usec() - start
		print("SORT ", n, " ", elapsed, " ", sorted.size())
		var queries := ["", "città 0000", "tamburri", "autore 3", "v1", ""]
		for q: String in queries:
			var job := catalog.prepare(q, -1, "title")
			start = Time.get_ticks_usec()
			job.start()
			job.collect()
			elapsed = Time.get_ticks_usec() - start
			var paths := PackedStringArray()
			for info in job.layout.charts:
				paths.append(info.osu_path)
			print("JOB ", n, " ", q.replace(" ", "_"), " ", elapsed, " ", paths.size(), " ", "\n".join(paths).sha256_text())
	quit()


# -- --cycles: memoria statica Godot, non RSS, dopo il rilascio del filtro.
func _measure_cycles(data: Array[BeatmapInfo]) -> void:
	var base := OS.get_static_memory_usage()
	var catalog := Catalog.new(data)
	var full := catalog.build_layout("", -1, "title")
	for i in 20:
		var subset := catalog.build_layout("v1", -1, "title")
		var active := OS.get_static_memory_usage() - base
		subset = catalog.build_layout("", -1, "title")
		if subset != full:
			push_error("Vista completa non riutilizzata")
		print("CYCLE ", i + 1, " ", active, " ", OS.get_static_memory_usage() - base)
