## Contatore delle prestazioni e orientamento dei menu con gli autoload veri; la lancia
## test_mobile_options.gd. Con "-- --immagini=cartella" e uno schermo vero
## salva le schermate; "--dritto" usa una finestra verticale.
extends Node

var _problems: int = 0


func _ready() -> void:
	await get_tree().process_frame
	reparent(get_tree().root)
	get_tree().current_scene = null
	var saved_perf: String = Settings.perf_overlay
	var saved_menu: String = Settings.menu_orientation
	for a: String in OS.get_cmdline_user_args():
		if a == "--dritto":
			get_window().size = Vector2i(540, 1170)
	await _run()
	Settings.set_value("perf_overlay", saved_perf)
	Settings.set_value("menu_orientation", saved_menu)
	print("PROVA OPZIONI MOBILE: %d problemi" % _problems)
	get_tree().quit(0 if _problems == 0 else 1)


func _run() -> void:
	var fresh: Node = (Settings.get_script() as GDScript).new()
	_check(fresh.get("perf_overlay") == "off", "contatore acceso di default")
	_check(fresh.get("menu_orientation") == "landscape", "menu non orizzontali di default")
	fresh.free()

	_check(not get_tree().quit_on_go_back, "su Android Indietro chiude il gioco")
	Settings.set_value("perf_overlay", "off")
	_check(Router._perf == null, "contatore presente da spento")
	Settings.set_value("perf_overlay", "fps")
	var overlay: PerfOverlay = Router._perf
	_check(overlay != null, "contatore assente")
	for path: String in [Router.HUB, Router.SONG_SELECT, Router.SETTINGS, Router.IMPORT, Router.GAMEPLAY]:
		Router.goto(path)
		await get_tree().create_timer(0.8).timeout
		_check(Router._perf == overlay and overlay._label.text.contains("FPS"), "contatore perso in " + path)
		_check(overlay._label.text.count("\n") == 0, "FPS su più righe")
		_photo(path.get_file().get_basename())
	Settings.set_value("perf_overlay", "full")
	await get_tree().create_timer(0.4).timeout
	_check(overlay._label.text.contains("draw call"), "dettagli assenti")
	_photo("partita_dettagli")
	Settings.set_value("perf_overlay", "off")
	_check(Router._perf == null, "contatore ancora attivo")

	# Vecchio interruttore della 0.9.0: chi lo aveva acceso ritrova i dettagli.
	var cfg := ConfigFile.new()
	cfg.load(Settings.PATH)
	cfg.erase_section_key("settings", "perf_overlay")
	cfg.set_value("settings", "debug_perf_overlay", true)
	cfg.save(Settings.PATH)
	Settings.load_settings()
	_check(Settings.perf_overlay == "full", "vecchia impostazione persa")

	for is_mobile: bool in [true, false]:
		var s: SettingsScreen = (load(Router.SETTINGS) as PackedScene).instantiate()
		s._is_mobile = is_mobile
		add_child(s)
		await get_tree().process_frame
		var found: bool = false
		for l: Node in s.find_children("*", "Label", true, false):
			found = found or (l as Label).text == "Orientamento dei menu"
		_check(found == is_mobile, "opzione dell'orientamento, mobile %s" % is_mobile)
		s.queue_free()


func _photo(name: String) -> void:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--immagini=") and DisplayServer.get_name() != "headless":
			get_viewport().get_texture().get_image().save_png(a.get_slice("=", 1).path_join(name + ".png"))


func _check(ok: bool, msg: String) -> void:
	if not ok:
		_problems += 1
		print("PROBLEMA ", msg)
