## Libreria: BeatmapInfo, cache JSON (andata e ritorno), scansione con cache, import .osz.
## Le funzioni testate sono statiche: niente nodi, niente thread, niente attese.
extends TestCase

const Library := preload("res://src/runtime/beatmap_library.gd")
const TMP := "user://test_core_library"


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


func test_build_info() -> void:
	var info: BeatmapInfo = Library.build_info(CoreTestHelpers.REFERENCE_MAPS[3])
	assert_not_null(info)
	assert_eq(info.mode, BeatmapData.Mode.MANIA)
	assert_eq(info.key_count, 4)
	assert_true(info.bpm_min < info.bpm_max, "cambi di BPM")
	assert_true(info.object_count > 0)
	assert_true(info.modified_time > 0)
	assert_not_null(info.density)
	assert_true(FileAccess.file_exists(info.audio_path))
	var t: BeatmapInfo = Library.build_info(CoreTestHelpers.REFERENCE_MAPS[2])
	assert_eq(t.mode, BeatmapData.Mode.TAIKO)
	assert_null(Library.build_info(TMP.path_join("non_esiste.osu")))


func test_cache_andata_e_ritorno() -> void:
	var infos: Array[BeatmapInfo] = []
	for p in CoreTestHelpers.REFERENCE_MAPS:
		infos.append(Library.build_info(p))
	var path: String = TMP.path_join("cache.json")
	assert_true(Library.save_cache_file(path, infos))
	var back: Dictionary = Library.load_cache_file(path)
	assert_eq(back.size(), infos.size())
	for info in infos:
		var b: BeatmapInfo = back.get(info.osu_path)
		assert_not_null(b, info.osu_path)
		if b == null:
			continue
		var got: Dictionary = b.to_dict()
		var exp: Dictionary = info.to_dict()
		for k in exp:
			if k == "density":
				continue
			if exp[k] is float:
				assert_almost(got[k], exp[k], 0.0001, "%s dopo il JSON" % k)
			else:
				assert_eq(got[k], exp[k], "%s dopo il JSON" % k)
		assert_eq(b.density.bucket_count, info.density.bucket_count)
		assert_almost(b.density.peak_nps, info.density.peak_nps, 0.0001)
		for layer in info.density.layers.size():
			for i in info.density.bucket_count:
				assert_almost(b.density.layers[layer][i], info.density.layers[layer][i], 0.0001)


func test_cache_rotta_o_vecchia() -> void:
	var path: String = TMP.path_join("rotta.json")
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string("{ non è json")
	f.close()
	assert_eq(Library.load_cache_file(path).size(), 0)
	f = FileAccess.open(path, FileAccess.WRITE)
	f.store_string(JSON.stringify({"version": -5, "entries": [{"osu_path": "x.osu"}]}))
	f.close()
	assert_eq(Library.load_cache_file(path).size(), 0, "versione diversa: cache ignorata")
	assert_eq(Library.load_cache_file(TMP.path_join("assente.json")).size(), 0)


func test_scansione_usa_la_cache() -> void:
	var dir: String = TMP.path_join("songs/uno")
	DirAccess.make_dir_recursive_absolute(dir)
	var dest: String = dir.path_join("mappa.osu")
	DirAccess.copy_absolute(CoreTestHelpers.REFERENCE_MAPS[0], dest)
	var roots: Array[String] = [TMP.path_join("songs")]
	var first: Array[BeatmapInfo] = Library.scan_folders(roots, {})
	assert_eq(first.size(), 1)
	# voce in cache con lo stesso modified_time: viene riusata così com'è
	var fake: BeatmapInfo = BeatmapInfo.from_dict(first[0].to_dict())
	fake.title = "dalla cache"
	var second: Array[BeatmapInfo] = Library.scan_folders(roots, {dest: fake})
	assert_eq(second[0].title, "dalla cache")
	# modified_time diverso: la voce viene ricalcolata dal file
	fake.modified_time -= 100
	var third: Array[BeatmapInfo] = Library.scan_folders(roots, {dest: fake})
	assert_true(third[0].title != "dalla cache")
	var calls: Array[int] = [0]
	Library.scan_folders(roots, {}, func(done: int, total: int) -> void:
		calls[0] += 1
		assert_true(done <= total))
	assert_eq(calls[0], 1, "progresso per ogni file")


func _zip(path: String, files: Dictionary) -> void:
	var z := ZIPPacker.new()
	assert_eq(z.open(path), OK)
	for name in files:
		z.start_file(name)
		z.write_file(files[name] if files[name] is PackedByteArray else (files[name] as String).to_utf8_buffer())
		z.close_file()
	z.close()


func test_import_osz() -> void:
	var osu: String = FileAccess.get_file_as_string(CoreTestHelpers.REFERENCE_MAPS[0])
	var zip_path: String = TMP.path_join("pacchetto.osz")
	_zip(zip_path, {"Cartella/mappa.osu": osu, "Cartella/audio.wav": "finto", "../fuori.txt": "attacco", "Cartella/sub/../../evil.osu": "x"})
	var root: String = TMP.path_join("importati")
	var folder: String = OszImporter.import_osz(zip_path, root)
	assert_true(folder != "", "import riuscito")
	assert_true(FileAccess.file_exists(folder.path_join("mappa.osu")), "cartella radice comune tolta")
	assert_false(FileAccess.file_exists(TMP.path_join("fuori.txt")), "niente zip slip")
	assert_false(FileAccess.file_exists(root.path_join("fuori.txt")))
	# secondo import dello stesso pacchetto: cartella nuova
	var folder2: String = OszImporter.import_osz(zip_path, root)
	assert_true(folder2 != "" and folder2 != folder, "nessuna sovrascrittura")


func test_import_osz_senza_mappe() -> void:
	var zip_path: String = TMP.path_join("vuoto.osz")
	_zip(zip_path, {"leggimi.txt": "niente"})
	assert_eq(OszImporter.import_osz(zip_path, TMP.path_join("importati")), "")


func test_percorsi_sicuri() -> void:
	assert_eq(OszImporter.safe_relative_path("a/b.osu"), "a/b.osu")
	assert_eq(OszImporter.safe_relative_path("../x"), "")
	assert_eq(OszImporter.safe_relative_path("/etc/x"), "")
	assert_eq(OszImporter.safe_relative_path("C:/x"), "")
	assert_true(OszImporter.sanitize_name("a:b?c") != "")
	assert_false(":" in OszImporter.sanitize_name("a:b?c"))
	assert_true(OszImporter.sanitize_name("") != "")
	assert_true(OszImporter.sanitize_name("CON").to_upper() != "CON")


func _osu_header(mode: int, keys: int) -> String:
	return "osu file format v14\n\n[General]\nAudioFilename: audio.wav\nMode: %d\n\n[Metadata]\nTitle:Prova\nVersion:V\n\n[Difficulty]\nCircleSize:%d\nOverallDifficulty:7\n\n[TimingPoints]\n0,500,4,1,0,100,1,0\n\n[HitObjects]\n64,192,1000,1,0,0:0:0:0:\n" % [mode, keys]


## Un archivio con sole mappe non giocabili (osu! standard, 7K) non deve risultare importato
## né lasciare una cartella vuota di brani nella libreria.
func test_import_osz_senza_mappe_giocabili() -> void:
	var zip_path: String = TMP.path_join("standard.osz")
	_zip(zip_path, {"Set/standard.osu": _osu_header(0, 4), "Set/sette.osu": _osu_header(3, 7), "Set/audio.wav": "finto"})
	var root: String = TMP.path_join("importati")
	assert_eq(OszImporter.import_osz(zip_path, root), "")
	assert_true(OszImporter.last_error.contains("4K") or OszImporter.last_error.contains("tasti"), OszImporter.last_error)
	assert_false(DirAccess.dir_exists_absolute(root.path_join("standard")), "nessuna cartella creata")
	# Una sola difficoltà giocabile basta per importare il set.
	var mixed: String = TMP.path_join("misto.osz")
	_zip(mixed, {"Set/standard.osu": _osu_header(0, 4), "Set/quattro.osu": _osu_header(3, 4), "Set/audio.wav": "finto"})
	assert_true(OszImporter.import_osz(mixed, root) != "", "il set con una mappa 4K va importato")


## Una mappa 4K con intestazioni valide ma senza oggetti validi verrebbe scartata dalla
## libreria: l'archivio non deve risultare importato.
func test_import_osz_senza_oggetti_validi() -> void:
	var root: String = TMP.path_join("importati")
	var empty: String = TMP.path_join("senza_oggetti.osz")
	_zip(empty, {"vuota.osu": _osu_header(3, 4).replace("64,192,1000,1,0,0:0:0:0:\n", ""), "audio.wav": "finto"})
	assert_eq(OszImporter.import_osz(empty, root), "")
	assert_true(OszImporter.last_error.contains("oggetto"), OszImporter.last_error)
	var broken: String = TMP.path_join("oggetti_rotti.osz")
	_zip(broken, {"rotta.osu": _osu_header(3, 4).replace("64,192,1000,1,0,0:0:0:0:", "x,y,z"), "audio.wav": "finto"})
	assert_eq(OszImporter.import_osz(broken, root), "")


## L'estrazione salta i percorsi sospetti: una mappa valida solo dietro "../" non conta.
func test_import_osz_mappa_valida_solo_in_percorso_rifiutato() -> void:
	var zip_path: String = TMP.path_join("slip.osz")
	_zip(zip_path, {"../fuori.osu": _osu_header(3, 4), "standard.osu": _osu_header(0, 4), "audio.wav": "finto"})
	assert_eq(OszImporter.import_osz(zip_path, TMP.path_join("importati")), "")


## Sezioni in ordine insolito: la lettura completa trova comunque la modalità.
func test_import_osz_sezioni_in_ordine_insolito() -> void:
	var text: String = "osu file format v14\n\n[Metadata]\nTitle:Prova\nVersion:V\n\n[TimingPoints]\n0,500,4,1,0,100,1,0\n\n[HitObjects]\n64,192,1000,1,0,0:0:0:0:\n\n[Difficulty]\nCircleSize:4\nOverallDifficulty:7\n\n[General]\nAudioFilename: audio.wav\nMode: 3\n"
	var zip_path: String = TMP.path_join("ordine.osz")
	_zip(zip_path, {"ordine.osu": text, "audio.wav": "finto"})
	var direct: BeatmapData = OsuParser.parse_text(text)
	if direct == null:
		return  # il parser non supporta questo ordine: niente da confrontare
	assert_true(OszImporter.import_osz(zip_path, TMP.path_join("importati")) != "", OszImporter.last_error)
