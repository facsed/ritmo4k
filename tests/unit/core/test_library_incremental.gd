## Libreria: cache binaria (andata e ritorno, file rotti, vecchia cache JSON), scansione
## incrementale (cache delle cartelle, dimensione dei file) e ricerca.
extends TestCase

const Library := preload("res://src/runtime/beatmap_library.gd")
const Bench := preload("res://tests/unit/perf/test_perf_library.gd")

var _root: String = ""


func before_each() -> void:
	_root = PerfHelpers.temp_dir("library_incremental")


func _songs() -> String:
	return _root.path_join("songs")


func _write(i: int, notes: int = 60) -> String:
	Bench.write_maps(_songs(), i, 1)
	return _songs().path_join("mappa_%04d/mappa.osu" % i)


func test_cache_binaria_andata_e_ritorno() -> void:
	for i in 3:
		_write(i)
	var dirs: Dictionary = {}
	var infos: Array[BeatmapInfo] = Library.scan_folders([_songs()], {}, Callable(), dirs)
	assert_eq(infos.size(), 3)
	assert_true(int(infos[0].get_meta(Library.SIZE_META, -1)) > 0, "dimensione del file nella voce")
	assert_eq(dirs.size(), 4, "radice + 3 cartelle")
	var path: String = _root.path_join("cache.bin")
	assert_true(Library.save_cache_file(path, infos, dirs))
	assert_false(FileAccess.file_exists(path + ".tmp"), "scrittura atomica: niente .tmp")
	var data: Dictionary = Library.read_cache(path)
	var back: Dictionary = data["infos"]
	assert_eq(back.size(), 3)
	assert_eq((data["dirs"] as Dictionary).size(), 4)
	for info in infos:
		var b: BeatmapInfo = back[info.osu_path]
		var got: Dictionary = b.to_dict()
		var exp: Dictionary = info.to_dict()
		for k in exp:
			if k != "density":
				assert_eq(got[k], exp[k], "campo %s" % k)
		assert_eq(int(b.get_meta(Library.SIZE_META)), int(info.get_meta(Library.SIZE_META)))
		assert_eq(b.density.layers.size(), info.density.layers.size())
		assert_eq(b.density.layers[0], info.density.layers[0], "densità identica (PackedFloat32Array)")
		assert_almost(b.density.peak_nps, info.density.peak_nps, 0.00001)


func test_cache_binaria_rotta() -> void:
	_write(0)
	var infos: Array[BeatmapInfo] = Library.scan_folders([_songs()], {})
	var path: String = _root.path_join("cache.bin")
	Library.save_cache_file(path, infos)
	var bytes: PackedByteArray = FileAccess.get_file_as_bytes(path)
	for cut in [bytes.size() - 1, bytes.size() / 2, 10, 3]:
		var f := FileAccess.open(path, FileAccess.WRITE)
		f.store_buffer(bytes.slice(0, cut))
		f.close()
		assert_eq(Library.load_cache_file(path).size(), 0, "troncata a %d byte" % cut)
	var flipped: PackedByteArray = bytes.duplicate()
	flipped[bytes.size() / 2] = flipped[bytes.size() / 2] ^ 0xFF
	var f2 := FileAccess.open(path, FileAccess.WRITE)
	f2.store_buffer(flipped)
	f2.close()
	assert_eq(Library.load_cache_file(path).size(), 0, "byte corrotto")


func test_vecchia_cache_json_ancora_letta() -> void:
	var info: BeatmapInfo = Library.build_info(_write(0))
	var path: String = _root.path_join("library_cache.json")
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(JSON.stringify({"version": 2, "entries": [info.to_dict()]}))
	f.close()
	var back: Dictionary = Library.load_cache_file(path)
	assert_eq(back.size(), 1, "la cache v0.2 evita di riscansionare tutto dopo l'aggiornamento")
	assert_eq((back[info.osu_path] as BeatmapInfo).title, info.title)


func test_dimensione_diversa_rilegge() -> void:
	var p: String = _write(0)
	var first: Array[BeatmapInfo] = Library.scan_folders([_songs()], {})
	var fake: BeatmapInfo = Library._decode_info(Library._encode_info(first[0]))
	fake.title = "dalla cache"
	assert_eq(Library.scan_folders([_songs()], {p: fake})[0].title, "dalla cache", "stesso file: voce riusata")
	fake.set_meta(Library.SIZE_META, int(fake.get_meta(Library.SIZE_META)) + 1)
	assert_true(Library.scan_folders([_songs()], {p: fake})[0].title != "dalla cache",
			"stessa data ma dimensione diversa: rilette")


func test_cache_delle_cartelle() -> void:
	for i in 3:
		_write(i)
	var dirs: Dictionary = {}
	var cache: Dictionary = {}
	for info in Library.scan_folders([_songs()], {}, Callable(), dirs):
		cache[info.osu_path] = info
	# Una cartella con la stessa data non viene riletta: se la cache dice "vuota", resta vuota.
	var d1: String = _songs().path_join("mappa_0001")
	assert_eq(int(dirs[d1][0]), -1, "cartella appena scritta (stesso secondo): segnata da rileggere")
	var fooled: Dictionary = dirs.duplicate()
	fooled[d1] = [FileAccess.get_modified_time(d1), PackedStringArray(), PackedStringArray()]
	assert_eq(Library.scan_folders([_songs()], cache, Callable(), fooled).size(), 2,
			"cartella con data invariata: contenuto preso dalla cache, nessuna lettura")
	# Data 0 (sconosciuta, es. pacchetto .pck): la cartella si rilegge sempre.
	fooled[d1] = [0, PackedStringArray(), PackedStringArray()]
	assert_eq(Library.scan_folders([_songs()], cache, Callable(), fooled).size(), 3, "data sconosciuta: riletta")
	# Cartella nuova: aggiungere una sottocartella cambia la data della radice (verificato su
	# Windows/NTFS). Qui le cartelle sono appena create, quindi in cache hanno -1 e si rileggono
	# comunque (nei test non si aspetta a orologio che passi il secondo).
	_write(7)
	var found: Array[BeatmapInfo] = Library.scan_folders([_songs()], cache, Callable(), dirs)
	assert_eq(found.size(), 4, "mappa nuova trovata")
	# Cartella tolta: sparisce dalla lista e dalla cache delle cartelle.
	PerfHelpers.remove_tree(_songs().path_join("mappa_0002"))
	found = Library.scan_folders([_songs()], cache, Callable(), dirs)
	assert_eq(found.size(), 3, "mappa tolta")
	assert_false(dirs.has(_songs().path_join("mappa_0002")), "cartella sparita tolta dalla cache")
	# Radice inesistente: nessun errore, nessuna mappa.
	assert_eq(Library.scan_folders([_root.path_join("non_esiste")], {}).size(), 0)


func test_ricerca() -> void:
	var infos: Array[BeatmapInfo] = []
	for spec in [["Luce del mattino", "Coro Alpino"], ["Notte stellata", "Banda Rossa"], ["Mattino presto", "Banda Blu"]]:
		var info := BeatmapInfo.new()
		info.title = spec[0]
		info.artist = spec[1]
		infos.append(info)
	assert_eq(Library.search(infos, "").size(), 3, "vuota = tutto")
	var r: Array[BeatmapInfo] = Library.search(infos, "MATTINO")
	assert_eq(r.size(), 2, "esatta, maiuscole indifferenti")
	assert_eq(r[0].title, "Luce del mattino", "ordine della lista")
	assert_eq(Library.search(infos, "banda mattino").size(), 1, "tutte le parole")
	var fuzzy: Array[BeatmapInfo] = Library.search(infos, "stelata")
	assert_eq(fuzzy.size(), 1, "refuso: la ricerca sfocata di Godot trova lo stesso")
	if fuzzy.size() == 1:
		assert_eq(fuzzy[0].title, "Notte stellata")
	assert_eq(Library.search(infos, "zzzzqqq").size(), 0)


## Codex: dopo una riscansione load_full() restituiva ancora la mappa vecchia dalla cache LRU
## se il file era stato sostituito allo stesso percorso.
func test_riscansione_scarta_la_mappa_completa_cambiata() -> void:
	var path: String = _write(0)
	var lib: Node = Library.new()
	var infos: Array[BeatmapInfo] = Library.scan_folders([_songs()], {})
	var lookup: Dictionary = {}
	for i in infos:
		lookup[i.osu_path] = i
	lib._publish_scan(infos, {}, lookup, true)
	var old_count: int = lib.load_full(lib.find_by_path(path)).hit_objects.size()
	# stessa mappa con una nota in più, allo stesso percorso
	var f := FileAccess.open(path, FileAccess.READ_WRITE)
	f.seek_end()
	f.store_string("64,192,99000,1,0,0:0:0:0:\n")
	f.close()
	var again: Array[BeatmapInfo] = Library.scan_folders([_songs()], {})
	var lookup2: Dictionary = {}
	for i in again:
		lookup2[i.osu_path] = i
	lib._publish_scan(again, {}, lookup2, true)
	assert_eq(lib.load_full(lib.find_by_path(path)).hit_objects.size(), old_count + 1, "mappa riletta dopo la riscansione")
	lib.free()
