## Diagnostica ASTRA. Solo profilo usa e getta, prima di modificare il prodotto.
extends "res://tests/smoke/smoke_test.gd"

const A := "res://songs/ritmo_stepmania_120/ritmo_stepmania_120.ssc#0"
const B := "res://songs/prova_120bpm/prova_120bpm_normale.osu"
var revision := 0


func _ready() -> void:
	if not OS.get_user_data_dir().replace("\\", "/").contains("/astra-a0/"):
		get_tree().quit(2)
		return
	var holder := Node.new()
	get_tree().root.add_child.call_deferred(holder)
	await get_tree().process_frame
	get_tree().current_scene = holder
	Library.library_changed.connect(func() -> void: revision += 1)
	Library.scan_now()
	if Library.find_by_path(A) == null or Library.find_by_path(B) == null:
		_fail("Fixture A/B mancanti")
	else:
		await _music_probe()
		for variant in ["normale", "immediato", "espansa", "import"]:
			await _skin_probe(variant)
		await _import_probe()
		await _mixed_pack()
		Router.goto_root(Router.HUB)
		await _wait_scene(Router.HUB)
		Settings.set_value("music_in_menus", false)
		await get_tree().create_timer(1.7).timeout
	print("A0 END failures=", _failures)
	get_tree().quit(1 if _failures else 0)


func _trace(label: String) -> void:
	var service := MusicService
	var stream := service._decks[service._active].stream
	print("A0 ", label, " scene=", get_tree().current_scene.scene_file_path.get_file(),
			" owners=", service._exclusive, " gen=", service._load_gen, " rev=", revision,
			" current=", service.current.osu_path if service.current else "-",
			" stream=", stream.resource_path if stream else "-", " playing=", service.is_playing(),
			" ms=", roundi(service.get_playback_time_ms()))


func _music_probe() -> void:
	Settings.set_value("music_in_menus", true)
	Game.select(Library.find_by_path(B))
	Router.goto_root(Router.HUB)
	await _wait_scene(Router.HUB)
	await get_tree().create_timer(0.7).timeout
	_trace("home B")
	await _play_one(Library.find_by_path(A))
	await get_tree().create_timer(0.7).timeout
	_trace("results A")
	_check_stream(A)
	Router.goto_root(Router.HUB)
	await _wait_scene(Router.HUB)
	await get_tree().create_timer(0.7).timeout
	_trace("home after A")
	_check_stream(A)
	print("A0 history=", MusicService.history)
	var deck := MusicService._decks[MusicService._active]
	if deck.stream != null and deck.playing:
		deck.seek(maxf(0, deck.stream.get_length() - 0.15))
		await get_tree().create_timer(0.9).timeout
		_trace("end of stream")
		if MusicService.current == null or MusicService.current.osu_path == A:
			_fail("Fine naturale senza rotazione")
	else:
		_fail("Stream non attivo")
	await _queue_probe()


func _check_stream(path: String) -> void:
	var deck := MusicService._decks[MusicService._active]
	if not MusicService.is_playing() or MusicService.current.osu_path != path or deck.stream.resource_path != Library.find_by_path(path).audio_path:
		_fail("Stream errato per " + path)


func _queue_probe() -> void:
	var ms := MusicService
	if ms._queue.size() != 5:  # un brano per audio incluso
		_fail("Deduplicazione per audio")
	var next := ms.current.osu_path
	ms.prev_history()
	await get_tree().create_timer(0.5).timeout
	_check_stream(A)
	ms.next_history()
	await get_tree().create_timer(0.5).timeout
	_check_stream(next)
	for i in 12:
		ms.next_history()
	ms.play_map(Library.find_by_path(B), 4000)
	await get_tree().create_timer(0.7).timeout
	_check_stream(B)
	var deck := ms._active
	ms.play_map(Library.find_by_path(B.replace("normale", "facile")))
	if deck != ms._active or ms.get_playback_time_ms() < 3900:
		_fail("Cambio difficoltà riavvia l'audio")
	ms.set_queue_mode(ms.QueueMode.REPEAT)
	ms._decks[ms._active].seek(ms.get_length_ms() / 1000.0 - 0.15)
	await get_tree().create_timer(0.7).timeout
	_check_stream(B.replace("normale", "facile"))
	ms.set_queue_mode(ms.QueueMode.LIBRARY)
	ms.toggle_pause()
	ms.next_history()
	await get_tree().create_timer(0.5).timeout
	if ms.is_playing() or not ms.user_paused:
		_fail("Pausa manuale persa")
	ms.toggle_pause()
	ms.set_queue_mode(ms.QueueMode.MIX)
	var bad := BeatmapInfo.new()
	bad.osu_path = "user://missing.ssc#0"
	bad.audio_path = "user://missing.ogg"
	ms.play_map(bad)
	await get_tree().create_timer(0.7).timeout
	if not ms.is_playing() or ms.current == bad:
		_fail("Recupero audio mancante")
	await _edge_queues()
	print("A2 queue failures=", _failures)


func _edge_queues() -> void:
	var all := Library._infos
	var cache := Library._cache
	var original := Library.find_by_path(A)
	var ms := preload("res://src/runtime/music_service.gd").new()
	add_child(ms)
	Library._infos = []
	Library._cache = {}
	ms.enter_hub()
	if ms.current != null or ms.is_playing():
		_fail("Coda vuota")
	Library._infos = [original]
	Library._cache = {A: original}
	ms.set_queue_mode(ms.QueueMode.LIBRARY)
	await get_tree().create_timer(0.55).timeout
	if not ms.is_playing() or ms.current != original:
		_fail("Coda solo Etterna")
	else:
		ms._decks[ms._active].seek(ms.get_length_ms() / 1000.0 - 0.15)
		await get_tree().create_timer(0.65).timeout
		if not ms.is_playing() or ms.get_playback_time_ms() >= 1500:
			_fail("Loop singolo")
	# Codex: il brano corrente rimosso dalla libreria restava nella card dell'hub (e suonava).
	var only_b: BeatmapInfo = cache[B] as BeatmapInfo
	Library._infos = [only_b]
	Library._cache = {B: only_b}
	ms._library_changed()
	ms.enter_hub()
	if ms.current != null and ms.current.osu_path == A:
		_fail("Brano rimosso ancora corrente")
	Library._infos = []
	Library._cache = {}
	ms._library_changed()
	ms.enter_hub()
	if ms.current != null:
		_fail("Libreria vuota con brano corrente")
	var bad := BeatmapInfo.new()
	bad.osu_path = "user://bad.sm#0"
	bad.audio_path = "user://missing.wav"
	Library._infos = [bad]
	Library._cache = {bad.osu_path: bad}
	ms.set_queue_mode(ms.QueueMode.LIBRARY)
	ms.next_history()
	await get_tree().create_timer(0.5).timeout
	if ms.current != null or ms.is_playing() or ms._load_task >= 0 or not ms._resource_path.is_empty():
		_fail("Coda con soli file mancanti")
	Library._infos = all
	Library._cache = cache
	# Uscita prima del polling. Anche una richiesta già pronta va raccolta.
	var other := Library.find_by_path(B)
	ms.play_map(other)
	if ms._resource_path != other.audio_path:
		_fail("Richiesta audio integrato non avviata")
	remove_child(ms)
	if not ms._resource_path.is_empty() or ms._loaded_stream != null:
		_fail("Richiesta audio residua all'uscita")
	ms.free()


func _skin_probe(variant: String) -> void:
	Router.goto_root(Router.SONG_SELECT)
	var screen := await _wait_scene(Router.SONG_SELECT) as SongSelectScreen
	if not screen or not await _preview_loaded(screen):
		return
	if not screen._list.select_path(B, true):
		_fail("B assente")
		return
	screen._set_rate(1.25)
	if variant != "immediato" and not await _preview_loaded(screen):
		return
	if variant == "espansa":
		screen._toggle_preview()
	print("A0 ", variant, " before=", screen._current.osu_path, " rate=", screen._custom_rate,
			" loaded=", screen._beatmap != null, " last=", Game.selected_info.osu_path)
	screen._on_skin()
	var settings := await _wait_scene(Router.SETTINGS)
	if variant == "import":
		Router.goto(Router.IMPORT)
		var importer := await _wait_scene(Router.IMPORT)
		var sample := "user://probe.osk"
		if not importer._make_demo_osk(sample):
			_fail("Creazione skin")
			return
		importer._import_files(PackedStringArray([sample]))
		while importer._busy:
			await get_tree().process_frame
		if importer._skins_added != 1:
			_fail("Import skin")
		importer._rescan()
		while Library.is_scanning():
			await get_tree().process_frame
		importer.handle_back()
		settings = await _wait_scene(Router.SETTINGS)
	settings.handle_back()
	screen = await _wait_scene(Router.SONG_SELECT) as SongSelectScreen
	if not screen or not await _preview_loaded(screen):
		return
	if screen._current.osu_path != B or not is_equal_approx(screen._custom_rate, 1.25) or not is_equal_approx(screen._clock.get_rate(), 1.25) or screen._expanded != (variant == "espansa"):
		_fail("Ripristino " + variant)
	print("A0 ", variant, " after=", screen._current.osu_path, " rate=", screen._custom_rate,
			" clock=", screen._clock.get_rate(), " expanded=", screen._expanded, " rev=", revision)
	screen._clock.stop()
	Router.goto_root(Router.HUB)
	await _wait_scene(Router.HUB)


func _import_probe() -> void:
	Router.goto_root(Router.IMPORT)
	var importer := await _wait_scene(Router.IMPORT)
	var zip := ZIPPacker.new()
	var path := "user://astra.zip"
	if zip.open(path) != OK:
		_fail("ZIP")
		return
	var data := FileAccess.get_file_as_bytes(A.get_slice("#", 0))
	for i in 300:
		zip.start_file("Astra/Song%03d/map.ssc" % i)
		zip.write_file(data)
		zip.close_file()
	zip.close()
	for run in 2:
		var start := Time.get_ticks_usec()
		var last := start
		var worst := 0
		var extraction := -1
		importer._import_files(PackedStringArray([path]))
		while importer._busy or Library.is_scanning():
			await get_tree().process_frame
			var now := Time.get_ticks_usec()
			worst = maxi(worst, now - last)
			last = now
			if not importer._busy and extraction < 0:
				extraction = now - start
			if now - start > 30000000:
				_fail("Timeout import")
				return
		print("A0 import ", run, " queue_us=", extraction, " total_us=", last - start,
				" worst_us=", worst, " library=", Library.get_all().size(), " errors=", importer._errors)
		if importer._errors or importer._maps_found != 300 or Library.get_all().size() != 306:  # 300 + 6 mappe incluse
			_fail("Import incompleto")


func _mixed_pack() -> void:
	var source := FileAccess.get_file_as_string(A.get_slice("#", 0))
	var charts := source.substr(source.find("#NOTEDATA:"))
	var sm := "#TITLE:C;#ARTIST:ASTRA;#MUSIC:missing.wav;#BPMS:0=120;#NOTES:dance-single::Easy:2:0,0,0,0,0:1000\n0100\n0010\n0001;"
	for pack in ["One", "Two"]:
		var folder := "user://songs/%s/Common" % pack
		DirAccess.make_dir_recursive_absolute(folder)
		var file := FileAccess.open(folder.path_join("map.ssc"), FileAccess.WRITE)
		file.store_string(source + "\n" + charts.replace("Medium", "Hard").replace("#METER:4;", "#METER:8;"))
		file.close()
		DirAccess.copy_absolute(A.get_slice("#", 0).get_base_dir().path_join("ritmo_stepmania_120.wav"), folder.path_join("ritmo_stepmania_120.wav"))
	DirAccess.make_dir_recursive_absolute("user://songs/One/C")
	var other := FileAccess.open("user://songs/One/C/map.sm", FileAccess.WRITE)
	other.store_string(sm)
	other.close()
	Library.scan_async()
	while Library.is_scanning():
		await get_tree().process_frame
	var count := 0
	for info in Library.get_all():
		if info.osu_path.begins_with("user://songs/One/") or info.osu_path.begins_with("user://songs/Two/"):
			count += 1
			print("A0 fixture ", info.osu_path, " audio=", info.audio_path)
	if count != 5:
		_fail("Fixture SM/SSC %d/5" % count)
