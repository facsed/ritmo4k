## Set .osu già estratti: elenco, copia, reimportazione e protezione dell'origine.
extends TestCase

const TMP := "user://test_osu_folder"
const SRC := TMP + "/Songs"
const LIB := TMP + "/libreria"


func before_each() -> void:
	_rm(TMP)
	DirAccess.make_dir_recursive_absolute(SRC)


func _rm(path: String) -> void:
	if not DirAccess.dir_exists_absolute(path):
		return
	for f in DirAccess.get_files_at(path):
		DirAccess.remove_absolute(path.path_join(f))
	for d in DirAccess.get_directories_at(path):
		_rm(path.path_join(d))
	DirAccess.remove_absolute(path)


func _write(rel: String, text: String) -> void:
	var path: String = SRC.path_join(rel)
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(text)
	f.close()


func _chart(keys: int = 4, mode: int = 3, audio: String = "audio.mp3", image: String = "bg.jpg") -> String:
	return "osu file format v14\n\n[General]\nAudioFilename: %s\nMode: %d\n\n[Metadata]\nTitle:Brano\nArtist:Artista\nVersion:V\n\n[Difficulty]\nCircleSize:%d\nOverallDifficulty:8\n\n[Events]\n0,0,\"%s\",0,0\n\n[TimingPoints]\n0,500,4,1,0,100,1,0\n\n[HitObjects]\n64,192,1000,1,0,0:0:0:0:\n" % [audio, mode, keys, image]


func _full_set(dir: String) -> void:
	_write(dir + "/a [4K].osu", _chart())
	_write(dir + "/a [4K Hard].osu", _chart() + "192,192,1500,1,0,0:0:0:0:\n")
	_write(dir + "/a [7K].osu", _chart(7))
	_write(dir + "/a [std].osu", _chart(4, 0))
	_write(dir + "/audio.mp3", "suono")
	_write(dir + "/bg.jpg", "immagine")
	_write(dir + "/video.mp4", "video")
	_write(dir + "/soft-hitnormal.wav", "colpo")


func _snapshot(root: String) -> Dictionary:
	var out: Dictionary = {}
	for f in PackImporter.list_files_recursive(root):
		out[f] = FileAccess.get_file_as_string(root.path_join(f))
	return out


func test_elenco_solo_4k_e_sottocartelle() -> void:
	_full_set("1 Artista - Brano")
	_write("2 solo std/x.osu", _chart(4, 0))
	_write("Raccolta/3 Annidato/x.osu", _chart())
	_write("Raccolta/3 Annidato/audio.mp3", "suono")
	var stats: Dictionary = {}
	var sets: Array[Dictionary] = OsuFolderImporter.find_sets(SRC, LIB, Callable(), Callable(), stats)
	assert_eq(sets.size(), 2)
	assert_eq(stats["excluded"], 1)
	assert_eq(sets[0]["charts"], 2)
	assert_eq(sets[0]["title"], "Brano")
	assert_eq(sets[0]["name"], "1 Artista - Brano")
	assert_eq(sets[0]["status"], OsuFolderImporter.Status.NEW)
	assert_eq(sets[0]["bytes"], sets[0]["pending"])
	assert_eq(sets[1]["name"], "Raccolta - 3 Annidato")
	assert_false(DirAccess.dir_exists_absolute(LIB), "l'elenco non scrive")


func test_copia_solo_il_necessario_e_lascia_intatta_l_origine() -> void:
	_full_set("1 Set")
	var before: Dictionary = _snapshot(SRC)
	var r: Dictionary = OsuFolderImporter.import_set(OsuFolderImporter.find_sets(SRC, LIB)[0], LIB)
	assert_true(r["ok"], r["error"])
	assert_eq(r["count"], 2)
	var files: PackedStringArray = DirAccess.get_files_at(LIB.path_join("1 Set"))
	files.sort()
	assert_eq(files, PackedStringArray(["a [4K Hard].osu", "a [4K].osu", "audio.mp3", "bg.jpg"]))
	assert_eq(_snapshot(SRC), before, "origine invariata")
	var b: BeatmapData = OsuParser.parse_file(LIB.path_join("1 Set/a [4K].osu"))
	assert_not_null(b)
	assert_true(FileAccess.file_exists(b.audio_path()))


func test_maiuscole_e_sottocartelle_dei_media() -> void:
	_write("S/m.osu", _chart(4, 3, "Audio.MP3", "SB\\\\Sfondo.png".replace("\\\\", "\\")))
	_write("S/audio.mp3", "suono")
	_write("S/sb/sfondo.PNG", "immagine")
	assert_true(OsuFolderImporter.import_set(OsuFolderImporter.find_sets(SRC, LIB)[0], LIB)["ok"])
	var b: BeatmapData = OsuParser.parse_file(LIB.path_join("S/m.osu"))
	assert_eq(FileAccess.get_file_as_string(b.audio_path()), "suono")
	assert_eq(FileAccess.get_file_as_string(b.background_path()), "immagine")


func test_audio_mancante_e_percorsi_fuori_dal_set() -> void:
	_write("fuori.mp3", "privato")
	_write("A/m.osu", _chart(4, 3, "../fuori.mp3"))
	_write("B/m.osu", _chart(4, 3, "manca.mp3"))
	_write("C/m.osu", _chart(4, 3, "audio.mp3", "../fuori.mp3"))
	_write("C/audio.mp3", "suono")
	var sets: Array[Dictionary] = OsuFolderImporter.find_sets(SRC, LIB)
	for i in 2:
		var r: Dictionary = OsuFolderImporter.import_set(sets[i], LIB)
		assert_false(r["ok"])
		assert_true(String(r["error"]).begins_with("Audio mancante"))
	assert_true(OsuFolderImporter.import_set(sets[2], LIB)["ok"])
	assert_eq(PackImporter.list_files_recursive(LIB).size(), 2, "solo chart e audio di C")


func test_seconda_importazione_e_difficolta_aggiunta() -> void:
	_full_set("1 Set")
	OsuFolderImporter.import_set(OsuFolderImporter.find_sets(SRC, LIB)[0], LIB)
	var again: Dictionary = OsuFolderImporter.find_sets(SRC, LIB)[0]
	assert_eq(again["status"], OsuFolderImporter.Status.PRESENT)
	assert_eq(again["pending"], 0)
	assert_eq(OsuFolderImporter.import_set(again, LIB)["bytes"], 0, "nessuna riscrittura")
	_write("1 Set/a [Nuova].osu", _chart())
	var extra := FileAccess.open(LIB.path_join("1 Set/mio.txt"), FileAccess.WRITE)
	extra.store_string("mio")
	extra.close()
	var update: Dictionary = OsuFolderImporter.find_sets(SRC, LIB)[0]
	assert_eq(update["status"], OsuFolderImporter.Status.UPDATE)
	assert_true(OsuFolderImporter.import_set(update, LIB)["ok"])
	assert_true(FileAccess.file_exists(LIB.path_join("1 Set/a [Nuova].osu")))
	assert_true(FileAccess.file_exists(LIB.path_join("1 Set/mio.txt")), "gli altri file restano")
	assert_eq(DirAccess.get_directories_at(LIB).size(), 1, "nessun doppione")


func test_nomi_uguali_in_cartelle_distinte_e_stabili() -> void:
	for dir in ["A - B", "A/B"]:
		_write(dir + "/m.osu", _chart())
		_write(dir + "/audio.mp3", dir)
	var names: Array = OsuFolderImporter.find_sets(SRC, LIB).map(func(e: Dictionary) -> String: return e["name"])
	assert_eq(names.size(), 2)
	assert_true(names[0] != names[1])
	assert_true(names.has("A - B"))
	assert_eq(OsuFolderImporter.find_sets(SRC, LIB).map(func(e: Dictionary) -> String: return e["name"]), names)


## Un file che non si legge ferma la copia prima delle chart: niente mappe a metà in libreria.
func test_errore_a_meta_non_lascia_chart() -> void:
	_full_set("1 Set")
	var entry: Dictionary = OsuFolderImporter.find_sets(SRC, LIB)[0]
	DirAccess.remove_absolute(SRC.path_join("1 Set/bg.jpg"))
	assert_false(OsuFolderImporter.import_set(entry, LIB)["ok"])
	for f in DirAccess.get_files_at(LIB.path_join("1 Set")):
		assert_false(f.ends_with(".osu") or f.ends_with(".part"), f)


func test_singolo_set_arresto_e_libreria_esclusa() -> void:
	_full_set("1 Set")
	var one: Array[Dictionary] = OsuFolderImporter.find_sets(SRC.path_join("1 Set"), LIB)
	assert_eq(one.size(), 1)
	assert_eq(one[0]["name"], "1 Set")
	assert_eq(OsuFolderImporter.find_sets(SRC, SRC).size(), 0, "la libreria non è un'origine")
	assert_eq(OsuFolderImporter.find_sets(SRC, LIB, Callable(), func() -> bool: return true).size(), 0)


func test_nome_vicino_al_limite_del_disco() -> void:
	var chart: String = "n".repeat(250) + ".osu"
	_write("S/" + chart, _chart())
	_write("S/audio.mp3", "suono")
	var r: Dictionary = OsuFolderImporter.import_set(OsuFolderImporter.find_sets(SRC, LIB)[0], LIB)
	assert_true(r["ok"], r["error"])
	assert_true(FileAccess.file_exists(LIB.path_join("S").path_join(chart)))


func test_file_oltre_un_blocco() -> void:
	_write("S/m.osu", _chart())
	var big: PackedByteArray = PackedByteArray()
	big.resize(OsuFolderImporter.BLOCK * 2 + 123)
	big.fill(7)
	var f := FileAccess.open(SRC.path_join("S/audio.mp3"), FileAccess.WRITE)
	f.store_buffer(big)
	f.close()
	assert_true(OsuFolderImporter.import_set(OsuFolderImporter.find_sets(SRC, LIB)[0], LIB)["ok"])
	assert_true(FileAccess.get_file_as_bytes(LIB.path_join("S/audio.mp3")) == big)
