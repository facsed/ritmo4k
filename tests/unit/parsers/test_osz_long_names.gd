## Nomi di file lunghi negli archivi: estensione, difficoltà distinte e riferimenti devono restare.
extends TestCase

const TMP := "user://test_osz_long_names"
const MAP := "res://songs/prova_120bpm/prova_120bpm_facile.osu"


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


func _import(files: Dictionary) -> String:
	var zip := ZIPPacker.new()
	zip.open(TMP.path_join("set.osz"))
	for name: String in files:
		zip.start_file(name)
		zip.write_file(String(files[name]).to_utf8_buffer())
		zip.close_file()
	zip.close()
	return OszImporter.import_osz(TMP.path_join("set.osz"), TMP.path_join("songs"))


func test_difficolta_e_audio_con_nomi_lunghi() -> void:
	var stem: String = "Artista - " + "Titolo lungo ".repeat(12)  # 166 caratteri
	var audio: String = "a".repeat(140) + ".mp3"
	var map: String = FileAccess.get_file_as_string(MAP).replace("prova_120bpm.wav", audio)
	var folder: String = _import({stem + "[Facile].osu": map, stem + "[Difficile].osu": map, audio: "suono"})
	assert_true(folder != "", OszImporter.last_error)
	assert_true(FileAccess.file_exists(folder.path_join(stem + "[Facile].osu")))
	assert_true(FileAccess.file_exists(folder.path_join(stem + "[Difficile].osu")))
	var b: BeatmapData = OsuParser.parse_file(folder.path_join(stem + "[Facile].osu"))
	assert_not_null(b)
	if b != null:
		assert_true(FileAccess.file_exists(b.audio_path()), "l'audio conserva il nome scritto nella chart")


## Oltre il limite dei dischi (255 byte su Android e Linux) il nome si accorcia per forza.
func test_nomi_oltre_il_limite_del_disco() -> void:
	var stem: String = "曲".repeat(100)  # 300 byte
	var map: String = FileAccess.get_file_as_string(MAP)
	var folder: String = _import({stem + "[A].osu": map, stem + "[B].osu": map})
	assert_true(folder != "", OszImporter.last_error)
	if folder == "":
		return
	var files: PackedStringArray = DirAccess.get_files_at(folder)
	assert_eq(files.size(), 2, "le due difficoltà restano distinte")
	for f in files:
		assert_eq(f.get_extension(), "osu")
		assert_true(f.to_utf8_buffer().size() <= 255)


func test_cartella_unica_dal_nome_lungo() -> void:
	var dir: String = "c".repeat(150)
	var folder: String = _import({dir + "/": "", dir + "/m.osu": FileAccess.get_file_as_string(MAP)})
	assert_true(FileAccess.file_exists(folder.path_join("m.osu")), "la cartella interna viene tolta")
