## Schermo intero con autoload ed eventi veri; la lancia test_fullscreen.gd.
## Con uno schermo vero controlla anche la finestra:
##   godot --path . res://tests/unit/ui/fullscreen_probe.tscn
extends Node

var _problems: int = 0
var _lane_presses: int = 0


func _ready() -> void:
	var saved: bool = Settings.fullscreen
	var saved_keys: PackedStringArray = Settings.keys_mania.duplicate()
	await _run()
	Settings.set_value("keys_mania", saved_keys)
	Settings.set_value("fullscreen", saved)
	print("PROVA SCHERMO INTERO: %d problemi" % _problems)
	get_tree().quit(0 if _problems == 0 else 1)


func _run() -> void:
	var fresh: Node = (Settings.get_script() as GDScript).new()
	_check(fresh.get("fullscreen") == false, "il predefinito non è la finestra")
	fresh.free()
	Settings.set_value("keys_mania", PackedStringArray(["D", "F", "J", "K"]))
	Settings.set_value("fullscreen", false)
	await _window_is(false, "partenza")
	var router := TouchInputRouter.new()
	add_child(router)
	router.lane_pressed.connect(func(_l: int, _t: float) -> void: _lane_presses += 1)
	var screen: SettingsScreen = _open_settings(false)
	await get_tree().process_frame

	await _press()
	_check(Settings.fullscreen, "F11 non attiva lo schermo intero")
	_check(screen._fullscreen_toggle.button_pressed, "l'interruttore non segue F11")
	await _window_is(true, "dopo F11")
	var cfg := ConfigFile.new()
	cfg.load(Settings.PATH)
	_check(cfg.get_value("settings", "fullscreen", false) == true, "scelta non salvata")
	Settings.fullscreen = false
	Settings.load_settings()
	_check(Settings.fullscreen, "scelta non riletta all'avvio")

	await _press(true)
	_check(Settings.fullscreen, "la ripetizione di F11 cambia modalità")
	screen._fullscreen_toggle.button_pressed = false
	_check(not Settings.fullscreen, "l'interruttore non torna in finestra")
	await _window_is(false, "dopo l'interruttore")
	_check(_lane_presses == 0, "F11 è diventato un colpo")

	# Durante la riassegnazione F11 va alla colonna, non alla finestra.
	var b := Button.new()
	add_child(b)
	screen._start_rebind("keys_mania", 0, b)
	await _press()
	_check(Settings.keys_mania[0] == "F11", "F11 non si assegna a una colonna")
	_check(not Settings.fullscreen, "la riassegnazione cambia modalità")
	await _press()
	_check(not Settings.fullscreen, "F11 di gioco cambia modalità")
	screen.queue_free()

	var mobile: SettingsScreen = _open_settings(true)
	_check(mobile._fullscreen_toggle == null, "interruttore visibile su mobile")
	mobile.queue_free()
	await get_tree().process_frame


func _open_settings(is_mobile: bool) -> SettingsScreen:
	var s: SettingsScreen = (load(Router.SETTINGS) as PackedScene).instantiate()
	s._is_mobile = is_mobile
	add_child(s)
	return s


func _press(echo: bool = false) -> void:
	for pressed: bool in [true, false]:
		var k := InputEventKey.new()
		k.keycode = KEY_F11
		k.physical_keycode = KEY_F11
		k.pressed = pressed
		k.echo = echo and pressed
		Input.parse_input_event(k)
		await get_tree().process_frame


func _window_is(on: bool, when: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	for i in 20:
		await get_tree().process_frame
	_check(FullscreenPolicy.is_fullscreen(DisplayServer.window_get_mode()) == on, "finestra sbagliata: " + when)


func _check(ok: bool, msg: String) -> void:
	if not ok:
		_problems += 1
		print("PROBLEMA ", msg)
