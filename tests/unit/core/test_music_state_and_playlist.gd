## Musica dei menu v0.7 (logica pura): biglietti dei caricamenti (le race della v0.6), intenti
## delle schermate, playlist dell'hub con osu ed Etterna, dissolvenza anticipata.
extends TestCase


func _info(path: String, audio: String, title: String = "") -> BeatmapInfo:
	var i := BeatmapInfo.new()
	i.osu_path = path
	i.audio_path = audio
	i.title = title if title != "" else path
	return i


## Regressione v0.6: con B che suona, A diff1 e subito A diff2 (stesso audio) non devono
## buttare il caricamento di A: resta lo stesso biglietto e alla fine suona A.
func test_stessa_canzone_in_caricamento() -> void:
	var s := MusicLoadState.new()
	assert_eq(s.request("B.ogg"), MusicLoadState.Action.LOAD)
	assert_true(s.complete(s.generation, true))
	assert_eq(s.playing_path, "B.ogg")
	assert_eq(s.request("A.ogg"), MusicLoadState.Action.LOAD)
	var gen_a: int = s.generation
	assert_eq(s.request("a.OGG"), MusicLoadState.Action.KEEP_PENDING, "stesso audio (maiuscole indifferenti)")
	assert_eq(s.generation, gen_a, "il biglietto non cambia")
	assert_eq(s.playing_path, "B.ogg", "finché carica suona ancora B")
	assert_true(s.complete(gen_a, true))
	assert_eq(s.playing_path, "A.ogg")


## Cambio rapido fuori ordine: A poi C; il caricamento tardivo di A si butta, C va sul deck.
func test_cambio_rapido_scarta_il_vecchio() -> void:
	var s := MusicLoadState.new()
	s.request("B.ogg")
	s.complete(s.generation, true)
	s.request("A.ogg")
	var gen_a: int = s.generation
	s.request("C.ogg")
	var gen_c: int = s.generation
	assert_true(gen_c > gen_a)
	assert_false(s.complete(gen_a, true), "A è superato")
	assert_eq(s.playing_path, "B.ogg")
	assert_true(s.complete(gen_c, true))
	assert_eq(s.playing_path, "C.ogg")


## Tornare all'audio che suona mentre un altro carica: il caricamento in volo non vale più.
func test_ritorno_all_audio_che_suona() -> void:
	var s := MusicLoadState.new()
	s.request("B.ogg")
	s.complete(s.generation, true)
	s.request("A.ogg")
	var gen_a: int = s.generation
	assert_eq(s.request("B.ogg"), MusicLoadState.Action.NOTHING)
	assert_false(s.complete(gen_a, true))
	assert_eq(s.playing_path, "B.ogg")
	# e un caricamento fallito non lascia il servizio "in attesa" per sempre
	s.request("X.ogg")
	assert_false(s.complete(s.generation, false))
	assert_false(s.pending)
	assert_eq(s.request("X.ogg"), MusicLoadState.Action.LOAD, "si può riprovare")


func test_intenti_delle_schermate() -> void:
	assert_true(MusicIntent.hub().wants_sound())
	assert_eq(MusicIntent.hub().end_mode, MusicIntent.EndMode.ADVANCE)
	assert_false(MusicIntent.silent(&"gameplay").wants_sound())
	assert_false(MusicIntent.song_select().wants_sound(), "nel Song Select suona il suo orologio")
	assert_eq(MusicIntent.results().source, MusicIntent.Source.JUST_PLAYED)
	assert_almost(MusicIntent.results().ducking_db, -3.0)
	assert_almost(MusicIntent.settings().duck_linear(), db_to_linear(-6.0))


## Playlist mista: 4 mappe osu (2 audio) e 3 chart .ssc#0..2 (1 audio) = 3 voci; la giocata
## di recente in testa; nessuna ripetizione ravvicinata facendo "successivo".
func test_playlist_mista_osu_etterna() -> void:
	var infos: Array[BeatmapInfo] = [
		_info("osu/a/1.osu", "osu/a/audio.mp3"), _info("osu/a/2.osu", "osu/a/audio.mp3"),
		_info("osu/b/1.osu", "osu/b/song.ogg"), _info("osu/b/2.osu", "osu/b/song.ogg"),
		_info("songs/P/S/x.ssc#0", "songs/P/S/x.ogg"), _info("songs/P/S/x.ssc#1", "songs/P/S/x.ogg"),
		_info("songs/P/S/x.ssc#2", "songs/P/S/x.ogg"),
	]
	var p := MusicPlaylist.new()
	p.rebuild(infos, {"songs/P/S/x.ssc#2": 500}, 42)
	assert_eq(p.items.size(), 3)
	assert_eq(p.current().osu_path, "songs/P/S/x.ssc#2", "giocata di recente in testa, con la sua difficoltà")
	var last: String = p.current().audio_path
	var seen: Dictionary = {}
	for i in 10:
		var n: BeatmapInfo = p.step(1)
		assert_true(n.audio_path != last, "nessuna ripetizione immediata")
		last = n.audio_path
		seen[n.audio_path] = true
	assert_eq(seen.size(), 3, "girano tutte, anche quelle mai giocate")
	assert_true(p.seek_audio("OSU/B/SONG.OGG"))
	assert_eq(p.current().audio_path, "osu/b/song.ogg")


## Stesso seed = stessa playlist (test deterministici), libreria vuota = nessun crash.
func test_playlist_deterministica() -> void:
	var infos: Array[BeatmapInfo] = []
	for i in 12:
		infos.append(_info("m%d.osu" % i, "a%d.ogg" % i))
	var p1 := MusicPlaylist.new()
	var p2 := MusicPlaylist.new()
	p1.rebuild(infos, {}, 7)
	infos.reverse()
	p2.rebuild(infos, {}, 7)
	for i in 12:
		assert_eq(p1.items[i].osu_path, p2.items[i].osu_path)
	var empty := MusicPlaylist.new()
	empty.rebuild([] as Array[BeatmapInfo], {}, 1)
	assert_null(empty.step(1))


func test_dissolvenza_anticipata() -> void:
	assert_false(MusicEndPolicy.should_crossfade(118000.0, 120000.0))
	assert_true(MusicEndPolicy.should_crossfade(118500.0, 120000.0))
	assert_false(MusicEndPolicy.should_crossfade(7999.0, 8000.0), "brano corto: si aspetta finished")
