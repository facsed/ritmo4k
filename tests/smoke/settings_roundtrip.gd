extends Node

# Eseguire due processi con APPDATA di prova in resonanceG5Probe e -- write / -- read.
var failed := false


func check(ok: bool, label: String) -> void:
	if not ok:
		failed = true
		push_error(label)


func _ready() -> void:
	if not OS.get_user_data_dir().replace("\\", "/").contains("/resonanceG5Probe/") or OS.get_cmdline_user_args().size() != 1:
		get_tree().quit(2)
		return
	var phase := OS.get_cmdline_user_args()[0]
	if phase == "write":
		var screen = preload("res://src/ui/screens/settings_screen.tscn").instantiate()
		add_child(screen)
		screen._show_tab(1)
		screen._profile.item_selected.emit(0)
		screen._audio_slider.slider.value = 8
		screen._audio_slider._plus.pressed.emit()
		screen._profile.item_selected.emit(1)
		screen._audio_slider.slider.value = -17
		screen._visual_slider.slider.value = -13
		Settings.set_map_offset("probe.osu", 11)
		screen._reset_confirm.ask("Test", "Test", "OK", "Annulla")
		check(screen.handle_back() and not screen._reset_confirm.visible, "Annullamento reset")
		screen._show_tab(2)
		screen._on_editor_committed([0.2, 0.5, 0.8] as Array[float], 0.23)
		screen._show_tab(3)
		var button := Button.new()
		add_child(button)
		var event := InputEventKey.new()
		event.pressed = true
		event.keycode = KEY_ESCAPE
		var before := Settings.keys_mania.duplicate()
		screen._start_rebind("keys_mania", 0, button)
		screen._input(event)
		check(Settings.keys_mania == before, "Esc tasti")
		screen._start_rebind("keys_mania", 0, button)
		event.keycode = KEY_F
		screen._input(event)
		screen._show_tab(4)
		screen._select_skin("")
		screen.queue_free()
		await get_tree().process_frame
		var importer = preload("res://src/ui/screens/import_screen.tscn").instantiate()
		get_tree().root.add_child(importer)
		get_tree().current_scene = importer
		importer._import_files(PackedStringArray())
		check(not importer._busy, "Selezione vuota")
		importer._import_files(PackedStringArray(["user://fake.bad"]))
		if importer._busy:
			check(importer.handle_back(), "Indietro durante import")
		for i in 150:
			await get_tree().process_frame
			if not Imports.busy and get_tree().current_scene != null:
				break
		check(not Imports.busy and Imports.errors == 1, "Formato non valido")
	elif phase != "read":
		get_tree().quit(2)
		return
	var cfg := Settings.offset_config()
	check(cfg.audio_offset_ms(OffsetConfig.PROFILE_SPEAKERS) == 9, "Altoparlanti")
	check(cfg.audio_offset_ms(OffsetConfig.PROFILE_WIRED) == -17, "Cavo")
	check(Settings.visual_offset_now_ms() == -13, "Visivo")
	check(Settings.map_offset("probe.osu") == 11, "Offset per mappa")
	check(is_equal_approx(Settings.touch_zone_top, 0.23) and is_equal_approx(Settings.touch_split_3, 0.8), "Touch")
	check(Settings.keys_mania[0] == "F" and Settings.keys_mania[1] == "D", "Scambio tasti")
	check(Settings.skin_name == "", "Skin integrata")
	# Il ritorno apre la Home. Lascia concludere il fade audio prima del teardown.
	Settings.set_value("music_in_menus", false)
	await get_tree().create_timer(0.9).timeout
	print("G5 ", phase, " failed=", failed)
	get_tree().quit(1 if failed else 0)
