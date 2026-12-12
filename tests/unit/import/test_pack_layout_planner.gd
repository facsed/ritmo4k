## Regressione v0.7: rilevamento "dal basso" di pack e canzoni negli archivi StepMania/Etterna.
## Prima il 1° livello era sempre il pack: "Grape Cola/Grape Cola 2/Canzone" finiva nel pack
## "Grape Cola" con canzone "Grape Cola 2 - Canzone", e la libreria spezzava il pack.
extends TestCase

const Library := preload("res://src/runtime/beatmap_library.gd")
const TMP := "user://test_pack_layout"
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


func _write(path: String, text: String) -> void:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(text)
	f.close()


func _plan(entries: Array[String], source: String) -> Dictionary:
	var plan: Dictionary = PackLayoutPlanner.plan_layout(PackedStringArray(entries), source)
	assert_true(plan["ok"], str(plan["error"]))
	return plan


# --- tabella dei casi della ricerca v0.7 ---------------------------------------------------

func test_caso1_zip_canonico_con_banner() -> void:
	var plan: Dictionary = _plan(["Grape Cola 2/SongA/a.sm", "Grape Cola 2/SongB/b.ssc",
			"Grape Cola 2/banner.png"], "Grape Cola 2")
	var map: Dictionary = plan["map"]
	assert_eq(plan["packs"], PackedStringArray(["Grape Cola 2"]))
	assert_eq(plan["songs"], PackedStringArray(["Grape Cola 2/SongA", "Grape Cola 2/SongB"]))
	assert_eq(map["Grape Cola 2/SongA/a.sm"], "Grape Cola 2/SongA/a.sm")
	assert_eq(map["Grape Cola 2/SongB/b.ssc"], "Grape Cola 2/SongB/b.ssc")
	assert_eq(map["Grape Cola 2/banner.png"], "Grape Cola 2/banner.png", "banner nella radice del pack")


func test_caso2_wrapper_in_piu() -> void:
	var plan: Dictionary = _plan(["Grape Cola/Grape Cola 2/SongA/a.sm", "Grape Cola/Grape Cola 2/SongB/b.sm"], "Grape Cola")
	assert_eq(plan["packs"], PackedStringArray(["Grape Cola 2"]))
	assert_eq((plan["map"] as Dictionary)["Grape Cola/Grape Cola 2/SongA/a.sm"], "Grape Cola 2/SongA/a.sm")
	assert_eq((plan["map"] as Dictionary)["Grape Cola/Grape Cola 2/SongB/b.sm"], "Grape Cola 2/SongB/b.sm")


func test_caso3_prefisso_songs() -> void:
	var plan: Dictionary = _plan(["Songs/Grape Cola 2/SongA/a.ssc"], "Grape Cola 2")
	assert_eq(plan["packs"], PackedStringArray(["Grape Cola 2"]))
	assert_eq((plan["map"] as Dictionary)["Songs/Grape Cola 2/SongA/a.ssc"], "Grape Cola 2/SongA/a.ssc")


func test_caso4_canzoni_nella_radice_prendono_il_nome_sorgente() -> void:
	var plan: Dictionary = _plan(["SongA/a.sm", "SongB/b.sm", "banner.jpg", "leggimi.txt"], "Grape Cola 2")
	var map: Dictionary = plan["map"]
	assert_eq(plan["packs"], PackedStringArray(["Grape Cola 2"]))
	assert_eq(map["SongA/a.sm"], "Grape Cola 2/SongA/a.sm")
	assert_eq(map["SongB/b.sm"], "Grape Cola 2/SongB/b.sm")
	assert_eq(map["banner.jpg"], "Grape Cola 2/banner.jpg", "banner nella radice: asset del pack")
	assert_false(map.has("leggimi.txt"), "non è un asset del pack")


func test_caso5_sorgente_generica() -> void:
	var plan: Dictionary = _plan(["Songs/SongA/a.sm"], "Songs")
	assert_eq(plan["packs"], PackedStringArray([PackLayoutPlanner.DEFAULT_PACK]))
	assert_eq(PackLayoutPlanner.DEFAULT_PACK, "Pacchetto importato")
	assert_eq((plan["map"] as Dictionary)["Songs/SongA/a.sm"], "Pacchetto importato/SongA/a.sm")
	assert_eq(PackLayoutPlanner.fallback_pack_name("  "), "Pacchetto importato")
	assert_eq(PackLayoutPlanner.fallback_pack_name("StepMania"), "Pacchetto importato")


func test_caso6_chart_nella_radice() -> void:
	var plan: Dictionary = _plan(["chart.sm", "audio.ogg", "bg.png"], "SingleChart")
	var map: Dictionary = plan["map"]
	assert_eq(plan["songs"], PackedStringArray(["SingleChart/SingleChart"]))
	assert_eq(map["chart.sm"], "SingleChart/SingleChart/chart.sm")
	assert_eq(map["audio.ogg"], "SingleChart/SingleChart/audio.ogg")
	assert_eq(map["bg.png"], "SingleChart/SingleChart/bg.png", "con la canzone, non come banner")


func test_caso7_archivio_con_piu_pack() -> void:
	var plan: Dictionary = _plan(["MegaBundle/Pack2/SongB/b.ssc", "MegaBundle/Pack1/SongA/a.sm",
			"MegaBundle/Pack1/banner.png", "MegaBundle/Pack2/Pack.ini"], "MegaBundle")
	var map: Dictionary = plan["map"]
	assert_eq(plan["packs"], PackedStringArray(["Pack1", "Pack2"]), "ordinati")
	assert_eq(plan["songs"], PackedStringArray(["Pack1/SongA", "Pack2/SongB"]))
	assert_eq(map["MegaBundle/Pack1/SongA/a.sm"], "Pack1/SongA/a.sm")
	assert_eq(map["MegaBundle/Pack2/SongB/b.ssc"], "Pack2/SongB/b.ssc")
	assert_eq(map["MegaBundle/Pack1/banner.png"], "Pack1/banner.png")
	assert_eq(map["MegaBundle/Pack2/Pack.ini"], "Pack2/Pack.ini")


func test_caso8_spazzatura_di_sistema_ignorata() -> void:
	var plan: Dictionary = _plan(["__MACOSX/Pack1/SongA/._a.sm", "Pack1/SongA/a.sm", "Pack1/SongA/a.ssc",
			"Pack1/SongA/._a.ogg", "Pack1/.DS_Store", "Pack1/SongA/Thumbs.db", "Pack1/desktop.ini",
			".git/objects/x.sm", "Pack1/"], "PackMac")
	var map: Dictionary = plan["map"]
	assert_eq(plan["packs"], PackedStringArray(["Pack1"]), "__MACOSX non crea un pack")
	assert_eq(map.size(), 2, str(map))
	assert_eq(map["Pack1/SongA/a.sm"], "Pack1/SongA/a.sm")
	assert_eq(map["Pack1/SongA/a.ssc"], "Pack1/SongA/a.ssc")
	assert_true(PackLayoutPlanner.is_junk_path("a/__macosx/b"))
	assert_false(PackLayoutPlanner.is_junk_path("Pack/Song/a.sm"))


# --- altre regole --------------------------------------------------------------------------

func test_collisione_suffisso_deterministico() -> void:
	# due "Pack/Song" diversi (sotto wrapper diversi) finirebbero nella stessa cartella
	var entries: Array[String] = ["Z/Pack/Song/z.sm", "A/Pack/Song/a.sm", "M/pack/Song/m.sm"]
	var plan: Dictionary = _plan(entries, "x")
	var map: Dictionary = plan["map"]
	# ordine alfabetico dei percorsi d'origine: A, M, Z; la grafia del pack è quella di A
	assert_eq(map["A/Pack/Song/a.sm"], "Pack/Song/a.sm")
	assert_eq(map["M/pack/Song/m.sm"], "Pack/Song (2)/m.sm", "maiuscole diverse = stessa cartella su Windows")
	assert_eq(map["Z/Pack/Song/z.sm"], "Pack/Song (3)/z.sm")
	assert_eq(plan["packs"], PackedStringArray(["Pack"]))
	# l'ordine dell'elenco in ingresso non cambia il risultato
	entries.reverse()
	var again: Dictionary = _plan(entries, "x")
	assert_eq(again["map"], map)


func test_sottocartelle_della_canzone_e_percorsi_windows() -> void:
	var plan: Dictionary = _plan(["Pack\\Song\\a.ssc", "./Pack/Song/Backgrounds/bg.png", "Pack/Song/"], "z")
	var map: Dictionary = plan["map"]
	assert_eq(map["Pack\\Song\\a.ssc"], "Pack/Song/a.ssc")
	assert_eq(map["./Pack/Song/Backgrounds/bg.png"], "Pack/Song/Backgrounds/bg.png")
	assert_eq(map.size(), 2, "le voci-cartella si saltano")


func test_zip_slip_anche_nella_spazzatura() -> void:
	var plan: Dictionary = PackLayoutPlanner.plan_layout(PackedStringArray(["Pack/Song/a.sm", "__MACOSX/../../x"]), "p")
	assert_false(plan["ok"], "una voce non sicura annulla tutto")
	assert_true((plan["error"] as String).contains("non sicuro"))
	assert_false(PackLayoutPlanner.plan_layout(PackedStringArray(["__MACOSX/Pack/Song/a.sm"]), "p")["ok"], "solo spazzatura: niente chart")


func test_wrapper_di_pack_importer_stessa_forma() -> void:
	var a: Dictionary = PackImporter.plan_layout(PackedStringArray(["G/P/S/a.sm"]), "G")
	var b: Dictionary = PackLayoutPlanner.plan_layout(PackedStringArray(["G/P/S/a.sm"]), "G")
	assert_eq(a, b)
	for k in ["ok", "error", "map", "packs", "songs"]:
		assert_true(a.has(k), k)


# --- dal disco alla libreria ---------------------------------------------------------------

func test_import_cartella_con_wrapper_e_scansione_libreria() -> void:
	var src: String = TMP.path_join("scaricati/Grape Cola")
	_write(src.path_join("Grape Cola 2/SongA/a.ssc"), CHART_SSC % "a.ogg")
	_write(src.path_join("Grape Cola 2/SongA/a.sm"), CHART % "a.ogg")
	_write(src.path_join("Grape Cola 2/SongA/a.ogg"), "finto")
	_write(src.path_join("Grape Cola 2/SongB/b.sm"), CHART % "b.ogg")
	_write(src.path_join("Grape Cola 2/SongB/b.ogg"), "finto")
	_write(src.path_join("Grape Cola 2/banner.png"), "png")
	_write(src.path_join("__MACOSX/Grape Cola 2/SongA/._a.ssc"), "spazzatura")
	var root: String = TMP.path_join("songs")
	var r: Dictionary = PackImporter.import_path(src, root)
	assert_true(r["ok"], str(r["error"]))
	assert_eq(r["packs"], PackedStringArray(["Grape Cola 2"]))
	assert_true(FileAccess.file_exists(root.path_join("Grape Cola 2/banner.png")))
	assert_false(DirAccess.dir_exists_absolute(root.path_join("Grape Cola")), "il wrapper non diventa un pack")
	assert_false(DirAccess.dir_exists_absolute(root.path_join("__MACOSX")))
	var infos: Array[BeatmapInfo] = Library.scan_folders([root], {})
	assert_eq(infos.size(), 2, "SongA (.ssc vince sul .sm) + SongB")
	for i in infos:
		assert_eq(i.pack_name, "Grape Cola 2", i.osu_path)
	# re-import: stessi file sovrascritti, nessuna cartella in più
	var r2: Dictionary = PackImporter.import_path(src, root)
	assert_true(r2["ok"])
	assert_eq(DirAccess.get_directories_at(root.path_join("Grape Cola 2")).size(), 2)
	assert_eq(Library.scan_folders([root], {}).size(), 2)
