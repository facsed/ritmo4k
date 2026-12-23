## Ricerca delle cartelle di brani sul PC, su installazioni simulate.
extends TestCase

const TMP := "user://test_song_sources"


func before_each() -> void:
	for d in ["app/osu!/Songs", "app/Altrove", "disco/Games/Etterna/Songs"]:
		DirAccess.make_dir_recursive_absolute(TMP.path_join(d))
	_config("BeatmapDirectory = Songs\n")


func _config(text: String) -> void:
	var f := FileAccess.open(TMP.path_join("app/osu!/osu!.prova.cfg"), FileAccess.WRITE)
	f.store_string(text)
	f.close()


func test_posizioni_abituali() -> void:
	var none: PackedStringArray = PackedStringArray()
	assert_eq(SongSources.first_existing(SongSources.osu_places(TMP + "/app", none)), TMP + "/app/osu!/Songs")
	assert_eq(SongSources.first_existing(SongSources.sm_places(PackedStringArray([TMP + "/disco"]))), TMP + "/disco/Games/Etterna/Songs")
	assert_eq(SongSources.first_existing(SongSources.osu_places(TMP + "/niente", none)), "")
	assert_eq(SongSources.first_existing(SongSources.osu_places("", none)), "")


func test_cartella_scritta_nella_configurazione() -> void:
	var elsewhere: String = ProjectSettings.globalize_path(TMP + "/app/Altrove")
	_config("# commento\r\nBeatmapDirectory = %s\r\nVolume = 10\r\n" % elsewhere)
	assert_eq(SongSources.first_existing(SongSources.osu_places(TMP + "/app", PackedStringArray())), elsewhere)
	assert_eq(SongSources.beatmap_directory("BeatmapDirectory = D:\\Mappe\\osu\r\n", "C:/osu!"), "D:/Mappe/osu")
	assert_eq(SongSources.beatmap_directory("Altro = 1", "C:/osu!"), "")


func test_scelta_a_mano() -> void:
	assert_eq(SongSources.locate(SongSources.KIND_OSU, TMP + "/app/Altrove"), TMP + "/app/Altrove")
	assert_true(SongSources.locate(SongSources.KIND_OSU, TMP + "/sparita") != TMP + "/sparita")
	assert_eq(SongSources.songs_folder(TMP + "/app/osu!"), TMP + "/app/osu!/Songs")
	assert_eq(SongSources.songs_folder(TMP + "/app/Altrove"), TMP + "/app/Altrove")


func test_libreria_del_gioco_rifiutata() -> void:
	assert_true(SongSources.is_own_library("user://songs"))
	assert_true(SongSources.is_own_library("user://songs/pack"))
	assert_false(SongSources.is_own_library("user://songs_altro"))
