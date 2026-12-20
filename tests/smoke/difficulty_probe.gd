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
	if not OS.get_user_data_dir().replace("\\", "/").contains("/astra-a9/"):
		get_tree().quit(2)
		return
	var holder := Node.new()
	get_tree().root.add_child.call_deferred(holder)
	await get_tree().process_frame
	get_tree().current_scene = holder
	Library.scan_now()
	for path in [A, B, "res://songs/ritmo_tamburo_160/ritmo_tamburo_160_tamburo.osu"]:
		Game.select(Library.find_by_path(path))
		Router.goto_root(Router.SONG_SELECT)
		var screen := await _scene(Router.SONG_SELECT)
		await _loaded(screen)
		_check(screen._current.osu_path == path, "Chart selezionata")
		var raw: BeatmapData = screen._beatmap
		var original := raw.overall_difficulty
		screen._toggle_preview()
		screen._set_rate(1.25)
		screen._adjust(0, -1)
		screen._adjust(1, 1)
		screen._adjust(0, 0)
		_check(screen._preview_settings().od_override < 0, "Reset OD")
		screen._adjust(0, -1)
		await _photo(path.get_file() + "-preview")
		screen._difficulty_open(0)
		await _photo(path.get_file() + "-edit")
		screen.handle_back()
		var settings: PlaySettings = screen._preview_settings()
		screen._on_play()
		var game := await _scene(Router.GAMEPLAY)
		_check(is_equal_approx(game._map.overall_difficulty, settings.od_override) and is_equal_approx(game._map.hp_drain, settings.hp_override), "Partita")
		_check(raw.overall_difficulty == original, "Cache intatta")
		game._finish()
		var results := await _scene(Router.RESULTS)
		_check(Game.last_result.custom_od, "Badge OD")
		Game.scores.wait_writes()
		var disk := ScoreStorage.new("user://")
		disk.ensure_loaded()
		var best := disk.best_scores(path)
		_check(not best.is_empty() and best[0].custom_od and is_equal_approx(best[0].chart_od, settings.od_override), "Storico")
		results._on_retry()
		game = await _scene(Router.GAMEPLAY)
		_check(is_equal_approx(game._map.overall_difficulty, settings.od_override) and is_equal_approx(game._map.hp_drain, settings.hp_override), "Riprova")
		Router.goto_root(Router.HUB)
		await _scene(Router.HUB)
	print("A9 failures=", failures)
	get_tree().quit(1 if failures else 0)


func _photo(file: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	await get_tree().create_timer(0.5).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(OS.get_environment("APPDATA").path_join(file + ".png"))
