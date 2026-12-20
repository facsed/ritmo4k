extends Node

var errors := 0


func check(ok: bool, label: String) -> void:
	print(label, " ", ok)
	if not ok:
		errors += 1


func mouse(position: Vector2, down: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.position = position
	event.pressed = down
	get_viewport().push_input(event, true)


func _ready() -> void:
	if not OS.get_user_data_dir().replace("\\", "/").contains("/fix-interactive/"):
		get_tree().quit(2)
		return
	Library.scan_now()
	var path := "res://songs/prova_120bpm/prova_120bpm_facile.osu"
	var info := Library.build_info(path)
	var archive := ZIPPacker.new()
	archive.open("user://cinque.osz")
	var text := FileAccess.get_file_as_string(path)
	for i in 5:
		archive.start_file("d%d.osu" % i)
		archive.write_file(text.replace("Version:Facile", "Version:Test%d\nBeatmapSetID:998877" % i).to_utf8_buffer())
		archive.close_file()
	archive.start_file("prova_120bpm.wav")
	archive.write_file(FileAccess.get_file_as_bytes(path.get_base_dir().path_join("prova_120bpm.wav")))
	archive.close_file()
	archive.close()
	check(Library.import_osz("user://cinque.osz") == 5, "Importazione OSZ")
	var home := MainHub.new()
	add_child(home)
	var second := OS.get_cmdline_user_args().has("second")
	if not second:
		home._open_profile()
		home._nickname.text = "Ada"
		home._manual.button_pressed = true
		home._date.text = "2024-02-29 23:59:59"
		var img := Image.create_empty(40, 40, false, Image.FORMAT_RGBA8)
		img.fill(Color.RED)
		img.save_png("user://photo.png")
		await home._load_photo("user://photo.png")
		home._save_profile(true)
		var score := PlayResult.new()
		score.osu_path = path
		score.title = "Prova"
		score.grade = "A"
		score.score = 123456
		score.counts = {Judgement.Type.GREAT: 1, Judgement.Type.MISS: 1}
		score.hit_events.append(HitEvent.make(0, Judgement.Type.GREAT, 3, 1003))
		score.hit_events.append(HitEvent.make(1, Judgement.Type.MISS, NAN, 2200, 0, true))
		score.hit_events[1].set_meta("target_ms", 2000)
		Game.save_result(score)
		Game.scores.wait_writes()
	else:
		check(Game.guest.active and Game.guest.nickname == "Ada" and Game.guest.manual and home._avatar.texture != null, "Ripristino Guest")
		home._save_profile(false)
		check(not Game.guest.active, "Logout")
	var result := Game.best_scores(path)[0]
	check(result.guest_name == "Ada" and Game.load_events(result).size() == 2, "Storico")
	MusicService.enter_hub()
	MusicService.play_map(info, 0)
	for i in 180:
		await get_tree().process_frame
		if MusicService.get_length_ms() > 0 and i > 20:
			break
	var card := home.find_children("*", "MusicPlayerCard", true, false)[0] as MusicPlayerCard
	if not MusicService.user_paused:
		MusicService.toggle_pause()
	var track := card._track.get_global_rect()
	mouse(track.position + track.size * 0.25, true)
	var move := InputEventMouseMotion.new()
	move.position = track.get_center()
	move.button_mask = MOUSE_BUTTON_MASK_LEFT
	get_viewport().push_input(move, true)
	await get_tree().process_frame
	check(absf(card._progress.value - 50) < 1, "Trascinamento mouse")
	mouse(track.get_center(), false)
	var length := MusicService.get_length_ms()
	check(length > 0 and absf(MusicService.get_playback_time_ms() - length * 0.5) < 500 and MusicService.user_paused, "Seek mouse in pausa")
	MusicService.toggle_pause()
	for down in [true, false]:
		var touch := InputEventScreenTouch.new()
		touch.position = track.position + track.size * Vector2(0.75, 0.5)
		touch.pressed = down
		get_viewport().push_input(touch, true)
	check(absf(MusicService._saved_pos_sec * 1000 - length * 0.75) < 500 and not MusicService.user_paused, "Touch sintetico")
	home.queue_free()
	await get_tree().process_frame
	var screen := SongSelectScreen.new()
	add_child(screen)
	for i in 15:
		await get_tree().process_frame
	var imported := "user://songs/cinque/d0.osu"
	screen._list.select_path(imported, true)
	check(screen._variants.size() == (10 if second else 5), "Difficoltà OSZ dopo importazione")
	var slot: int = screen._art.index
	var scroll := screen._list.scroll_position()
	for i in screen._variants.size():
		screen._difficulty.item_selected.emit(i)
		check(screen._current == screen._variants[i] and screen._art.index == slot and screen._list.scroll_position() == scroll, "Variante %d" % i)
	screen._list.select_path(path, true)
	screen._open_records()
	screen._show_record(result)
	await get_tree().process_frame
	check(screen._history._events.size() == 2 and not screen._history._apply_button.visible, "Dettaglio")
	screen.handle_back()
	await get_tree().process_frame
	check(screen._records.is_open and screen._current.osu_path == path and Game.scores.count() == 1, "Ritorno")
	screen.queue_free()
	await get_tree().process_frame
	Game.select(info)
	Game.selected_beatmap = OsuParser.parse_file(path)
	var first := Game.selected_beatmap.hit_objects[0]
	Game.selected_beatmap.hit_objects = [first]
	first.kind = HitObjectData.Kind.HOLD
	first.time_ms = 9000
	first.end_time_ms = 11000
	Game.play_settings = PlaySettings.new()
	Game.play_settings.custom_rate = 1.5
	var game := preload("res://src/gameplay/gameplay_screen.tscn").instantiate()
	add_child(game)
	for i in 8:
		await get_tree().process_frame
	check(game._skip.visible, "Salta")
	for i in 2:
		mouse(game._skip.get_global_rect().get_center(), true)
		mouse(game._skip.get_global_rect().get_center(), false)
	await get_tree().process_frame
	print("tempo ", game._clock.time_ms())
	check(absf(game._clock.time_ms() - 5700) < 500 and game._score.events.is_empty() and game._score.combo == 0, "Salto LN doppio")
	game._pause()
	game._retry()
	await get_tree().process_frame
	check(game._skip.visible and not game._skip.disabled, "Retry")
	game.queue_free()
	await get_tree().process_frame
	get_tree().quit(errors)
