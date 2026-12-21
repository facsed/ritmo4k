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
	check(not GuestProfile.valid_name("   "), "Guest senza nome")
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
	var menu_rects: Array[Rect2] = []
	for b: Node in home.find_children("*","Button",true,false):
		var action := b as Button
		if action.accessibility_name in ["Gioca","Importa","Skin e layout"]:
			var rect := action.get_global_rect()
			var art_scale := action.get_global_transform().get_scale()
			check(is_equal_approx(art_scale.x, art_scale.y), "Proporzioni " + action.accessibility_name)
			check(action.is_visible_in_tree() and rect.size.y >= 44 and not rect.intersects(card.get_global_rect()), action.accessibility_name)
			for other in menu_rects:
				check(not rect.intersects(other), "Aree touch distinte")
			menu_rects.append(rect)
	check(menu_rects.size() == 3, "Tre azioni home")
	if OS.get_cmdline_user_args().has("meter"):
		var peak := 0.0
		var changes := 0
		var last := 0.0
		for i in 40:
			await get_tree().create_timer(0.05).timeout
			var level := 0.0
			for value in card._levels:
				level = maxf(level, value)
			peak = maxf(peak, level)
			if absf(level - last) > 0.01:
				changes += 1
			last = level
		print("FFT picco ", peak, " variazioni ", changes, " utenti ", MusicService._meter_users)
		check(peak > 0.05 and changes >= 3, "FFT reagisce alla traccia")
	if not MusicService.user_paused:
		MusicService.toggle_pause()
	var track := card._track.get_global_rect()
	await get_tree().create_timer(0.1).timeout
	check(MusicService._meter_users == 0, "FFT sospesa")
	var paused_caption := card._time.text
	var finger := InputEventScreenTouch.new()
	finger.index = 2
	finger.pressed = true
	finger.position = track.position + track.size * 0.8
	get_viewport().push_input(finger, true)
	check(card._pointer == 2 and card._time.text != paused_caption, "Inizio seek touch")
	finger.pressed = false
	finger.canceled = true
	get_viewport().push_input(finger, true)
	await get_tree().create_timer(0.15).timeout
	check(card._pointer == -2 and card._time.text == paused_caption, "Annullamento seek in pausa")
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
	check(MusicService._meter_users == 0, "FFT rilasciata")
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
	for i in 180:
		if screen._beatmap != null and screen._clock.is_playing():
			break
		await get_tree().process_frame
	screen._clock.pause()
	for ms in [3000.0, 1000.0]:
		screen._on_scrub_ended(ms)
		screen._update_preview_time()
		check(screen._clock.is_paused() and absf(screen._graph.playhead_ms - ms) < 2.0, "Seek anteprima in pausa")
	var repeat_space := InputEventKey.new()
	repeat_space.keycode = KEY_SPACE
	repeat_space.pressed = true
	repeat_space.echo = true
	get_viewport().gui_release_focus()
	get_viewport().push_input(repeat_space, true)
	check(screen._clock.is_paused(), "Spazio ripetuto")
	screen._clock.pause()
	for expanded in [true, false]:
		screen._toggle_preview()
		await get_tree().process_frame
		await get_tree().process_frame
		check(screen._expanded == expanded and screen._current.osu_path == path, "Selezione dopo cambio vista")
		var previous_end := 0.0
		for item: Node in screen._bar.get_children():
			var control := item as Control
			var rect := control.get_global_rect()
			check(control.is_visible_in_tree() and rect.position.x >= previous_end - 0.5 and rect.end.x <= get_viewport().get_visible_rect().end.x + 0.5, "Comando barra " + control.name)
			previous_end = rect.end.x
	screen._open_records()
	screen._show_record(result)
	await get_tree().process_frame
	check(screen._history._events.size() == 2 and not screen._history._apply_button.visible, "Dettaglio")
	screen.handle_back()
	await get_tree().process_frame
	check(screen._records.is_open and screen._current.osu_path == path and Game.scores.count() == 1, "Ritorno")
	screen.handle_back()
	screen._set_rate(1.25)
	screen._on_mod_toggled(ModId.Id.DOUBLE_TIME, true)
	for request: String in ["", imported]:
		screen._clock.audio_offset_ms = 100.0
		var audio_ms := screen._clock.raw_time_ms()
		screen._leave_preview()
		if request.is_empty():
			check(audio_ms > 0 and is_equal_approx(screen._menu_position, audio_ms), "Posizione audio con offset")
		screen.queue_free()
		await get_tree().process_frame
		Game.library_request = request
		screen = SongSelectScreen.new()
		add_child(screen)
		for i in 15:
			await get_tree().process_frame
		var via := "Gioca" if request.is_empty() else "Card"
		check(screen._current != null and screen._current.osu_path == (path if request.is_empty() else imported), via + " brano")
		var settings := screen._preview_settings()
		check(is_equal_approx(settings.custom_rate, 1.25) and settings.has_mod(ModId.Id.DOUBLE_TIME) and is_equal_approx(ModSystem.effective_rate(settings), 1.875), via + " rate e DT")
	var strip := screen._pack_strip
	var origin := strip.get_global_rect().get_center()
	mouse(origin, true)
	move.position = origin - Vector2(strip._step() * 0.85, 0)
	get_viewport().push_input(move, true)
	mouse(move.position, false)
	await get_tree().create_timer(0.35).timeout
	check(strip.index > 0, "Scorrimento pack")
	strip._settle(0)
	strip._move(0.1)
	var center := strip.get_global_rect().position + Vector2(strip._center_x(), strip.size.y * 0.5)
	mouse(center, true)
	mouse(center, false)
	check(screen._pack_key == screen._all.pack_keys[0], "Tap durante snap pack")
	screen._page(0)
	await get_tree().process_frame
	var art := screen._art
	var next := (art.index + 1) % art.count()
	var expected := screen._view.preferred(next, screen._list.remembered)
	art._settle(next)
	art._move(next - 0.1)
	var cover_center := art.get_global_rect().get_center()
	mouse(cover_center, true)
	mouse(cover_center, false)
	check(screen._expanded and screen._current == expected and art.index == next, "Tap durante snap chart")
	screen._open_records()
	screen._clear_selection()
	screen._records.close_drawer()
	await get_tree().process_frame
	var focus := get_viewport().gui_get_focus_owner()
	check(focus != null and focus.is_visible_in_tree() and focus != screen._close_preview, "Focus dopo rimozione")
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
	# Evita che il servizio riprenda la musica della home durante la chiusura.
	MusicService.acquire_exclusive(MusicService.Owner.GAMEPLAY)
	# Il mixer rilascia gli stream WAV in un ciclo successivo al rilascio del player.
	await get_tree().create_timer(0.5).timeout
	get_tree().quit(errors)
