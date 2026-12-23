## Import dei pack StepMania: zip (struttura, Zip Slip, .rar/.7z), cartella estratta, avvisi audio,
## indicizzazione della libreria (pack_name, precedenza .ssc, cache).
extends TestCase

const Library := preload("res://src/runtime/beatmap_library.gd")
const TMP := "user://test_sm_pack"
const CHART_SSC := "#TITLE:Canzone;\n#ARTIST:Artista;\n#MUSIC:%s;\n#NOTEDATA:;\n#STEPSTYPE:dance-single;\n#DIFFICULTY:Hard;\n#METER:5;\n#BPMS:0=120;\n#NOTES:\n1000\n0000\n0000\n0000\n;\n"
const CHART := "#TITLE:Canzone;\n#ARTIST:Artista;\n#MUSIC:%s;\n#BPMS:0=120;\n#NOTES:\n dance-single:\n :\n Hard:\n 5:\n 0,0,0,0,0:\n1000\n0000\n0000\n0000\n;\n"


func before_each() -> void:
	_rm(TMP)
	DirAccess.make_dir_recursive_absolute(TMP)


func _rm(path: String) -> void:
	if not DirAccess.dir_exists_absolute(path):
		return
	for f in DirAccess.get_files_at(path):
		DirAccess.remove_absolute(path.path_join(f))
	for d in DirAccess.get_directories_at(path):
		_rm(path.path_join(d))
	DirAccess.remove_absolute(path)


func _zip(path: String, files: Dictionary) -> void:
	var z := ZIPPacker.new()
	assert_eq(z.open(path), OK)
	for name: String in files:
		z.start_file(name)
		z.write_file((files[name] as String).to_utf8_buffer())
		z.close_file()
	z.close()


func _write(path: String, text: String) -> void:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(text)
	f.close()


func test_piano_pack_canzone() -> void:
	var plan: Dictionary = PackImporter.plan_layout(PackedStringArray([
			"Mio Pack/Canzone Uno/a.ssc", "Mio Pack/Canzone Uno/a.sm", "Mio Pack/Canzone Uno/a.ogg",
			"Mio Pack/Canzone Due/b.sm", "Mio Pack/banner.png", "Mio Pack/Canzone Uno/"]), "zipnome")
	assert_true(plan["ok"])
	var map: Dictionary = plan["map"]
	assert_eq(map["Mio Pack/Canzone Uno/a.ogg"], "Mio Pack/Canzone Uno/a.ogg")
	assert_eq(map["Mio Pack/Canzone Due/b.sm"], "Mio Pack/Canzone Due/b.sm")
	assert_false(map.has("Mio Pack/banner.png"), "file fuori da ogni canzone")
	assert_eq(plan["packs"], PackedStringArray(["Mio Pack"]))


func test_piano_senza_cartella_pack_usa_nome_archivio() -> void:
	var plan: Dictionary = PackImporter.plan_layout(PackedStringArray(["Canzone/a.ssc", "Canzone/s/sfondo.png"]), "Nome Zip")
	assert_eq((plan["map"] as Dictionary)["Canzone/a.ssc"], "Nome Zip/Canzone/a.ssc")
	assert_eq((plan["map"] as Dictionary)["Canzone/s/sfondo.png"], "Nome Zip/Canzone/s/sfondo.png")
	var flat: Dictionary = PackImporter.plan_layout(PackedStringArray(["a.sm", "a.ogg"]), "Solo")
	assert_eq((flat["map"] as Dictionary)["a.ogg"], "Solo/Solo/a.ogg")
	assert_false(PackImporter.plan_layout(PackedStringArray(["x/y.png"]), "n")["ok"], "senza chart")


func test_zip_importato_file_per_file() -> void:
	var zip_path: String = TMP.path_join("Pack Prova.zip")
	_zip(zip_path, {"Pack Prova/Canzone/a.ssc": CHART_SSC % "a.ogg", "Pack Prova/Canzone/a.ogg": "finto",
			"Pack Prova/Canzone/a.sm": CHART % "a.ogg"})
	var root: String = TMP.path_join("songs")
	var r: Dictionary = PackImporter.import_path(zip_path, root)
	assert_true(r["ok"], str(r["error"]))
	assert_eq(r["files"], 3)
	assert_true(FileAccess.file_exists(root.path_join("Pack Prova/Canzone/a.ssc")))
	assert_true(FileAccess.file_exists(root.path_join("Pack Prova/Canzone/a.ogg")))
	assert_eq(r["packs"], PackedStringArray(["Pack Prova"]))
	assert_eq((r["warnings"] as PackedStringArray).size(), 0, "audio presente e supportato: nessun avviso")


func test_zip_slip_rifiutato() -> void:
	var zip_path: String = TMP.path_join("cattivo.zip")
	_zip(zip_path, {"Pack/Canzone/a.ssc": CHART_SSC % "a.ogg", "../evil.txt": "x"})
	var root: String = TMP.path_join("songs")
	var r: Dictionary = PackImporter.import_path(zip_path, root)
	assert_false(r["ok"])
	assert_true((r["error"] as String).contains("evil"), r["error"])
	assert_false(FileAccess.file_exists(TMP.path_join("evil.txt")))
	assert_false(FileAccess.file_exists(root.path_join("../evil.txt")))
	assert_false(DirAccess.dir_exists_absolute(root.path_join("Pack")), "non si scrive niente")
	for bad in ["/etc/x.sm", "C:/x/a.sm", "Pack/../../a.sm"]:
		assert_false(PackImporter.plan_layout(PackedStringArray([bad]), "n")["ok"], bad)


func test_rar_e_7z_messaggio_chiaro() -> void:
	for ext in ["rar", "7z", "RAR"]:
		var p: String = TMP.path_join("pack." + ext)
		_write(p, "x")
		var r: Dictionary = PackImporter.import_path(p, TMP.path_join("songs"))
		assert_false(r["ok"])
		assert_eq(r["error"], PackImporter.UNSUPPORTED_ARCHIVE_MESSAGE)
	assert_true(PackImporter.UNSUPPORTED_ARCHIVE_MESSAGE.contains("estrai in una cartella o usa .zip"))
	var other: Dictionary = PackImporter.import_path(TMP.path_join("niente.txt"), TMP.path_join("songs"))
	assert_false(other["ok"])


func test_cartella_gia_estratta() -> void:
	var src: String = TMP.path_join("sorgente/Pack Cartella")
	_write(src.path_join("Brano/b.ssc"), CHART_SSC % "b.ogg")
	_write(src.path_join("Brano/b.ogg"), "finto")
	var root: String = TMP.path_join("songs")
	var r: Dictionary = PackImporter.import_path(src, root)
	assert_true(r["ok"], str(r["error"]))
	assert_true(FileAccess.file_exists(root.path_join("Pack Cartella").path_join("Brano").path_join("b.ssc")))
	# cartella che è già una canzone: pack e canzone prendono il nome della cartella
	var single: String = TMP.path_join("sorgente/Singola")
	_write(single.path_join("c.sm"), CHART % "c.ogg")
	var r2: Dictionary = PackImporter.import_path(single, root)
	assert_true(r2["ok"], str(r2["error"]))
	assert_true(FileAccess.file_exists(root.path_join("Singola/Singola/c.sm")))


func test_avviso_audio_non_supportato_non_blocca() -> void:
	var zip_path: String = TMP.path_join("flac.zip")
	_zip(zip_path, {"P/Brano/a.ssc": CHART_SSC % "a.flac", "P/Brano/a.flac": "finto"})
	var r: Dictionary = PackImporter.import_path(zip_path, TMP.path_join("songs"))
	assert_true(r["ok"], "l'import riesce")
	var warnings: PackedStringArray = r["warnings"]
	assert_eq(warnings.size(), 1)
	assert_true(warnings[0].contains(".flac"), warnings[0])
	var m4a: BeatmapData = SmParser.parse_text_all(CHART % "x.m4a", false, "res://tests", true)[0]
	SmParser._resolve_files(m4a)
	assert_true("; ".join(m4a.warnings).contains(".m4a"))


func test_libreria_indicizza_pack_precedenza_ssc_e_cache() -> void:
	var songs: String = TMP.path_join("songs")
	_write(songs.path_join("Pack A/Brano 1/x.ssc"), CHART_SSC % "x.ogg")
	_write(songs.path_join("Pack A/Brano 1/x.sm"), CHART % "x.ogg")  # ignorato: c'è il .ssc
	_write(songs.path_join("Pack A/Brano 1/x.ogg"), "finto")
	_write(songs.path_join("Pack A/Brano 2/y.sm"), CHART % "y.ogg")
	_write(songs.path_join("Singola/z.ssc"), CHART_SSC % "z.ogg")
	var infos: Array[BeatmapInfo] = Library.scan_folders([songs], {})
	assert_eq(infos.size(), 3, ".sm accanto a un .ssc non conta")
	var by_title: Dictionary = {}
	for i in infos:
		by_title[i.osu_path.get_file()] = i
	var x: BeatmapInfo = by_title["x.ssc#0"]
	assert_eq(x.pack_name, "Pack A")
	assert_eq(x.source_format, "ssc")
	assert_eq(x.version, "Hard 5")
	assert_eq(x.warning, "", "audio .ogg presente")
	assert_eq((by_title["y.sm#0"] as BeatmapInfo).pack_name, "Pack A")
	assert_true((by_title["y.sm#0"] as BeatmapInfo).warning.contains("mancante"), "audio non c'è")
	assert_eq((by_title["z.ssc#0"] as BeatmapInfo).pack_name, "", "mappa singola")
	assert_true(x.object_count == 1 and x.density != null)
	# cache: andata e ritorno con i campi nuovi e riuso alla scansione dopo
	var cache_path: String = TMP.path_join("cache.bin")
	assert_true(Library.save_cache_file(cache_path, infos))
	var back: Dictionary = Library.load_cache_file(cache_path)
	assert_eq(back.size(), 3)
	var bx: BeatmapInfo = back[x.osu_path]
	assert_eq(bx.pack_name, "Pack A")
	assert_eq(bx.source_format, "ssc")
	var again: Array[BeatmapInfo] = Library.scan_folders([songs], back)
	assert_eq(again.size(), 3)
	for a in again:
		assert_true(back.get(a.osu_path) == a, "voce riusata dalla cache: " + a.osu_path)


func test_cache_di_versione_vecchia_si_scarta() -> void:
	assert_true(Library.CACHE_VERSION >= 4)
	var path: String = TMP.path_join("vecchia.bin")
	var infos: Array[BeatmapInfo] = [Library.build_info(CoreTestHelpers.REFERENCE_MAPS[0])]
	assert_true(Library.save_cache_file(path, infos))
	var bytes: PackedByteArray = FileAccess.get_file_as_bytes(path)
	bytes.encode_u32(4, Library.CACHE_VERSION - 1)
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_buffer(bytes)
	f.close()
	assert_eq(Library.load_cache_file(path).size(), 0)


func test_load_full_di_un_chart() -> void:
	var songs: String = TMP.path_join("songs")
	_write(songs.path_join("P/B/x.ssc"), CHART_SSC % "x.ogg")
	var infos: Array[BeatmapInfo] = Library.scan_folders([songs], {})
	var lib: Node = Library.new()
	var b: BeatmapData = lib.load_full(infos[0])
	assert_not_null(b)
	assert_eq(b.hit_objects.size(), 1)
	assert_eq(b.osu_path, infos[0].osu_path)
	assert_eq(b.pack_name, "P")
	lib.free()


## Codex: trascinare nell'import la cartella di un pack già installato apriva in scrittura
## (svuotandoli) gli stessi file da leggere. Il pack deve restare intatto.
func test_reimport_del_pack_installato_non_lo_svuota() -> void:
	var root: String = TMP.path_join("songs")
	var installed: String = root.path_join("Pack Cartella")
	_write(installed.path_join("Brano/b.ssc"), CHART_SSC % "b.ogg")
	_write(installed.path_join("Brano/b.ogg"), "audio finto")
	var before: String = FileAccess.get_file_as_string(installed.path_join("Brano/b.ssc"))
	PackImporter.import_path(installed, root)
	assert_eq(FileAccess.get_file_as_string(installed.path_join("Brano/b.ssc")), before, "chart intatta")
	assert_eq(FileAccess.get_file_as_string(installed.path_join("Brano/b.ogg")), "audio finto", "audio intatto")


func test_elenco_dei_pack_e_stato() -> void:
	var src: String = TMP.path_join("Songs")
	for song in ["Pack A/Uno", "Pack A/Due", "Pack B/Tre"]:
		_write(src.path_join(song).path_join("m.ssc"), CHART_SSC % "m.ogg")
		_write(src.path_join(song).path_join("m.ogg"), "finto")
	_write(src.path_join("Vuota/leggimi.txt"), "niente chart")
	var root: String = TMP.path_join("songs_dest")
	var packs: Array[Dictionary] = PackImporter.find_packs(src, root)
	assert_eq(packs.size(), 2)
	assert_eq(packs[0]["charts"], 2)
	assert_eq(packs[0]["status"], OsuFolderImporter.Status.NEW)
	PackImporter.import_path(packs[0]["source"], root)
	assert_eq(PackImporter.find_packs(src, root)[0]["status"], OsuFolderImporter.Status.PRESENT)
	_write(src.path_join("Pack A/Quattro/m.ssc"), CHART_SSC % "m.ogg")
	assert_eq(PackImporter.find_packs(src, root)[0]["status"], OsuFolderImporter.Status.UPDATE)
	# scelta la cartella di un pack: una voce sola
	assert_eq(PackImporter.find_packs(src.path_join("Pack A"), root).size(), 1)


## Reimportare una cartella non riscrive i file uguali e aggiorna quelli cambiati.
func test_reimport_cartella_salta_i_file_identici() -> void:
	var src: String = TMP.path_join("sorgente/P")
	_write(src.path_join("B/b.ssc"), CHART_SSC % "b.ogg")
	_write(src.path_join("B/b.ogg"), "audio 1")
	var root: String = TMP.path_join("songs")
	PackImporter.import_path(src, root)
	_write(src.path_join("B/b.ogg"), "audio 2")
	var phases: Array = []
	var report := func(phase: String, _n: int, _t: int, entry: String, _b: int) -> void: phases.append(phase + " " + entry)
	assert_true(PackImporter.import_path(src, root, Callable(), report, true)["ok"])
	assert_true(phases.has("Già presente B/b.ssc"))
	assert_true(phases.has("Estrazione B/b.ogg"))
	assert_eq(FileAccess.get_file_as_string(root.path_join("P/B/b.ogg")), "audio 2")
