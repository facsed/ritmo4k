## Benchmark della libreria su 500 mappe sintetiche generate in una cartella temporanea del
## sistema (fuori dal repository). Misura: scansione a freddo, avvio a caldo dalla cache
## (lettura cache + scansione senza modifiche), aggiunta di 5 mappe, ricerca.
## Obiettivi (docs/RICERCA.md §5): avvio a caldo < 150 ms, 5 mappe nuove < 80 ms.
extends TestCase

const Library := preload("res://src/runtime/beatmap_library.gd")
const MAPS := 500
const NOTES := 1200


## Testo .osu sintetico (4K o Tamburo) con `notes` oggetti, seed fisso.
static func osu_text(i: int, notes: int, taiko: bool) -> String:
	var rng := RandomNumberGenerator.new()
	rng.seed = 1000 + i
	var lines: PackedStringArray = [
		"osu file format v14", "",
		"[General]", "AudioFilename: audio.ogg", "PreviewTime: 20000", "Mode: %d" % (1 if taiko else 3), "",
		"[Metadata]", "Title:Brano sintetico %d" % i, "TitleUnicode:Brano sintetico %d" % i,
		"Artist:Gruppo %d" % (i % 37), "ArtistUnicode:Gruppo %d" % (i % 37), "Creator:Banco di prova",
		"Version:Livello %d" % (i % 5), "Tags:prova sintetica benchmark", "BeatmapID:%d" % i, "BeatmapSetID:%d" % (i / 3), "",
		"[Difficulty]", "HPDrainRate:7", "CircleSize:4", "OverallDifficulty:8", "ApproachRate:5",
		"SliderMultiplier:1.4", "SliderTickRate:1", "",
		"[Events]", "0,0,\"sfondo.jpg\",0,0", "",
		"[TimingPoints]", "1000,333.333,4,2,0,60,1,0", "40000,300,4,2,0,60,1,1", "",
		"[HitObjects]",
	]
	var t: float = 1000.0
	for k in notes:
		t += rng.randi_range(1, 4) * 83.333
		if taiko:
			var hs: int = [0, 2, 8, 4][rng.randi_range(0, 3)]
			lines.append("256,192,%d,1,%d,0:0:0:0:" % [int(t), hs])
		else:
			var col: int = rng.randi_range(0, 3)
			var x: int = int((col + 0.5) * 128)
			if rng.randi_range(0, 9) == 0:
				lines.append("%d,192,%d,128,0,%d:0:0:0:0:" % [x, int(t), int(t) + 300])
			else:
				lines.append("%d,192,%d,1,0,0:0:0:0:" % [x, int(t)])
	return "\n".join(lines) + "\n"


static func write_maps(root: String, from: int, count: int) -> void:
	for i in range(from, from + count):
		var dir: String = root.path_join("mappa_%04d" % i)
		DirAccess.make_dir_recursive_absolute(dir)
		var f := FileAccess.open(dir.path_join("mappa.osu"), FileAccess.WRITE)
		f.store_string(osu_text(i, NOTES, i % 4 == 3))
		f.close()


func _ms(t0: int) -> float:
	return (Time.get_ticks_usec() - t0) / 1000.0


func test_libreria_500_mappe() -> void:
	var base: String = PerfHelpers.temp_dir("bench_library")
	var songs: String = base.path_join("songs")
	var cache_path: String = base.path_join("library_cache")
	write_maps(songs, 0, MAPS)
	var roots: Array[String] = [songs]

	var dirs: Dictionary = {}
	var t0: int = Time.get_ticks_usec()
	var cold: Array[BeatmapInfo] = Library.scan_folders(roots, {}, Callable(), dirs)
	var cold_ms: float = _ms(t0)
	assert_eq(cold.size(), MAPS)
	# Le cartelle sono appena state scritte, quindi la cache le segna "da rileggere" (-1, vedi
	# collect_osu_files_cached). In un vero avvio a caldo sono vecchie: metto le loro date vere.
	for d: String in dirs:
		(dirs[d] as Array)[0] = FileAccess.get_modified_time(d)
	var t1: int = Time.get_ticks_usec()
	Library.save_cache_file(cache_path, cold, dirs)
	var save_ms: float = _ms(t1)

	# Avvio a caldo (minimo di 3 prove): 1) lettura della cache = lista pronta per il Song Select
	# (Library._ready), 2) verifica in background che non trova modifiche (scan_async).
	var load_best: float = INF
	var verify_best: float = INF
	for k in 3:
		var t2: int = Time.get_ticks_usec()
		var data: Dictionary = Library.read_cache(cache_path)
		var infos: Dictionary = data["infos"]
		var sorted: Array[BeatmapInfo] = []
		for p: String in infos:
			sorted.append(infos[p])
		Library._sort_infos(sorted)
		load_best = minf(load_best, _ms(t2))
		assert_eq(sorted.size(), MAPS)
		var t3: int = Time.get_ticks_usec()
		var warm: Array[BeatmapInfo] = Library.scan_folders(roots, infos, Callable(), data["dirs"])
		verify_best = minf(verify_best, _ms(t3))
		assert_eq(warm.size(), MAPS)

	# 5 mappe nuove (scansione incrementale: solo le 5 cartelle nuove si leggono e si analizzano)
	write_maps(songs, MAPS, 5)
	var data2: Dictionary = Library.read_cache(cache_path)
	var t4: int = Time.get_ticks_usec()
	var inc: Array[BeatmapInfo] = Library.scan_folders(roots, data2["infos"], Callable(), data2["dirs"])
	var inc_ms: float = _ms(t4)
	assert_eq(inc.size(), MAPS + 5)

	var cache_kb: float = FileAccess.get_file_as_bytes(cache_path).size() / 1024.0
	print("    [bench] libreria %d mappe da %d note: scansione a freddo %.0f ms (%.2f ms/mappa), salvataggio cache %.1f ms (%.0f KB)" % [
		MAPS, NOTES, cold_ms, cold_ms / MAPS, save_ms, cache_kb])
	print("    [bench] avvio a caldo: lista pronta dalla cache %.1f ms; verifica in background senza modifiche %.1f ms; 5 mappe nuove %.1f ms" % [
		load_best, verify_best, inc_ms])

	# ricerca su tutta la libreria
	var t6: int = Time.get_ticks_usec()
	var found: Array[BeatmapInfo] = Library.search(inc, "gruppo 12 livello")
	var search_ms: float = _ms(t6)
	var t5: int = Time.get_ticks_usec()
	var again: Array[BeatmapInfo] = Library.search(inc, "grupo 12")  # refuso: la ricerca fuzzy lo trova lo stesso
	var search2_ms: float = _ms(t5)
	print("    [bench] ricerca su %d mappe: %.2f ms (%d risultati), con refuso %.2f ms (%d risultati)" % [
		inc.size(), search_ms, found.size(), search2_ms, again.size()])
	assert_true(found.size() > 0)
	assert_true(load_best < 450.0, "avvio a caldo (obiettivo 150 ms): %.1f ms" % load_best)
	PerfHelpers.remove_tree(base)
