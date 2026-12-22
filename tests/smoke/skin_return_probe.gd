## Non precaricare la scena o il tipo della libreria: la prova deve consentire
## a Godot di scaricare lo script durante il passaggio a Impostazioni.
extends Node

const A := "res://songs/ritmo_stepmania_120/ritmo_stepmania_120.ssc#0"
const B := "res://songs/prova_120bpm/prova_120bpm_normale.osu"
var failures := 0


func _check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		push_error(label)


func _scene(path: String) -> Node:
	for i in 600:
		await get_tree().process_frame
		var node := get_tree().current_scene
		if node != null and node.scene_file_path == path and node.is_node_ready():
			return node
	get_tree().quit(2)
	return null


func _loaded(screen: Node) -> void:
	for i in 1000:
		await get_tree().process_frame
		if screen._queries.active == null and screen._beatmap != null and screen._loaded_audio_path != "":
			return
	_check(false, "Timeout anteprima")


func _ready() -> void:
	if not OS.get_user_data_dir().replace("\\", "/").contains("/astra-a1/"):
		get_tree().quit(2)
		return
	var holder := Node.new()
	get_tree().root.add_child.call_deferred(holder)
	await get_tree().process_frame
	get_tree().current_scene = holder
	var data := FileAccess.get_file_as_string(A.get_slice("#", 0))
	for i in 270:
		var folder := "user://songs/Extra/set%d" % i
		DirAccess.make_dir_recursive_absolute(folder)
		var dest := FileAccess.open(folder.path_join("map.ssc"), FileAccess.WRITE)
		dest.store_string(data.replace("Ritmo StepMania 120", "Prova %03d" % i))
		dest.close()
	Library.scan_now()
	_check(Library.get_all().size() == 276, "Corpus")
	Game.select(Library.find_by_path(A))
	Game.play_settings.custom_rate = 1.0
	Router.goto_root(Router.SONG_SELECT)
	var screen := await _scene(Router.SONG_SELECT)
	await _loaded(screen)
	screen._search.text = "prova"
	screen._refresh_list()
	while screen._queries.active != null:
		await get_tree().process_frame
	var pack: int = screen._all.pack_keys.find("res://")
	_check(pack > 0, "Pack incluso")
	screen._choose_pack(pack)
	_check(screen._list.select_path(B, true), "B assente")
	screen._set_rate(1.25)
	screen._on_mod_toggled(ModId.Id.HIDDEN, true)
	await _loaded(screen)
	screen.handle_back()
	var home := await _scene(Router.HUB)
	MusicService.play_map(Library.find_by_path(A), 0)
	_check(MusicService.current != null and MusicService.current.osu_path == A, "Cambio simulato della traccia Home")
	await get_tree().process_frame
	var clicked := false
	for node in home.find_children("*", "Button", true, false):
		var button := node as Button
		if button.accessibility_name != "Gioca" or not button.is_visible_in_tree():
			continue
		var center := button.get_global_rect().get_center()
		for down in [true, false]:
			var click := InputEventMouseButton.new()
			click.position = center
			click.button_index = MOUSE_BUTTON_LEFT
			click.pressed = down
			get_viewport().push_input(click, true)
		clicked = true
		break
	_check(clicked, "Pulsante Gioca assente")
	screen = await _scene(Router.SONG_SELECT)
	await _loaded(screen)
	_check(screen._current.osu_path == B and screen._search.text == "prova" and screen._pack_key == "res://" and is_equal_approx(screen._custom_rate, 1.25), "Home → Gioca conserva selezione, pack, filtri e rate")
	screen._practice_button.button_pressed = true
	screen._on_range_selected(3000.0, 9000.0)
	screen._toggle_preview()
	screen._difficulty_open(0)
	screen._adjust(0, -1)
	screen._adjust(1, 1)
	var od: float = screen._preview_settings().od_override
	var hp: float = screen._preview_settings().hp_override
	_check(od >= 0 and hp >= 0 and not Game.chart_overrides.has(A), "Override per chart")
	screen.handle_back()
	screen._on_scrub_ended(5000.0)
	if not screen._clock.is_paused():
		screen._toggle_pause()
	for i in 10:
		if i == 6:
			screen._page(2)
			await get_tree().process_frame
		screen._skin_button.grab_focus()
		screen._on_skin()
		var settings := await _scene(Router.SETTINGS)
		await get_tree().process_frame
		if i == 1:
			Router.goto(Router.IMPORT)
			var importer := await _scene(Router.IMPORT)
			importer._rescan()
			while Library.is_scanning():
				await get_tree().process_frame
			importer.handle_back()
			settings = await _scene(Router.SETTINGS)
		settings.handle_back()
		screen = await _scene(Router.SONG_SELECT)
		if i == 3:
			print("A1 pending=", screen._current == null)
			screen._on_skin()
			settings = await _scene(Router.SETTINGS)
			settings.handle_back()
			screen = await _scene(Router.SONG_SELECT)
		if i == 2:
			Library.library_changed.emit()
		await _loaded(screen)
		_check(screen._preview_settings().od_override == od and screen._preview_settings().hp_override == hp, "OD e HP al ritorno")
		_check(is_equal_approx(screen._preview.playfield.rate, 1.25), "Rate preview")
		if i == 5:
			var old := Library.find_by_path(B)
			var fresh := BeatmapInfo.from_dict(old.to_dict())
			Library._cache[B] = fresh
			Library._infos[Library._infos.find(old)] = fresh
			Library.library_changed.emit()
			await _loaded(screen)
		if i == 6:
			_check(screen._list.visible, "Pagina lista")
			screen._page(0)
		_check(ModId.Id.HIDDEN in screen._mods, "Mod")
		_check(screen._skin_button.has_focus(), "Focus Skin")
		print("A1 ", i, " ", screen._current.osu_path, " ", screen._custom_rate, " ", screen._pack_key, " ", screen._clock.time_ms())
		_check(screen._current.osu_path == B and screen._pack_key == "res://" and screen._search.text == "prova", "Selezione")
		_check(screen._custom_rate == 1.25 and screen._clock.get_rate() == 1.25, "Rate")
		_check(screen._expanded and screen._practice and screen._loop_a == 3000 and screen._loop_b == 9000, "Loop")
		_check(screen._clock.is_paused() and absf(screen._clock.time_ms() - 5000) < 70, "Trasporto")
		_check(Game.selected_info.osu_path == A and Game.play_settings.custom_rate == 1.0, "Ultima partita")
		if failures:
			break
	if not failures:
		screen._on_play()
		_check(Game.selected_info.osu_path == B and Game.play_settings.custom_rate == 1.25 and Game.play_settings.loop_start_ms == 3000, "Gioca")
		await _scene(Router.GAMEPLAY)
		Router.goto_root(Router.SONG_SELECT)
		screen = await _scene(Router.SONG_SELECT)
		await _loaded(screen)
		screen._practice_button.button_pressed = true
		screen._on_range_selected(3000.0, 9000.0)
		screen._on_skin()
		var settings := await _scene(Router.SETTINGS)
		var removed := Library.find_by_path(B)
		Library._infos.erase(removed)
		Library._cache.erase(B)
		settings.handle_back()
		screen = await _scene(Router.SONG_SELECT)
		for frame in 600:
			if screen._current != null:
				break
			await get_tree().process_frame
		_check(screen._current != null and screen._current.osu_path != B and screen._loop_a < 0 and screen._loop_b < 0 and Game.library_return.is_empty(), "Chart rimossa")
		Router.goto_root(Router.HUB)
		var hub := await _scene(Router.HUB)
		hub._on_player_open(A)
		screen = await _scene(Router.SONG_SELECT)
		await _loaded(screen)
		_check(screen._current.osu_path == A and Game.library_request.is_empty(), "Richiesta player")
	Router.goto_root(Router.HUB)
	await _scene(Router.HUB)
	Settings.set_value("music_in_menus", false)
	await get_tree().create_timer(1.0).timeout
	print("A1 END failures=", failures)
	get_tree().quit(1 if failures else 0)
