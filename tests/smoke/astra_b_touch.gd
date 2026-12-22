extends Node

var errors := 0


func check(ok: bool, label: String) -> void:
	if not ok:
		push_error(label)
		errors += 1


func _ready() -> void:
	if not OS.get_environment("APPDATA").contains("astra-b-touch"):
		get_tree().quit(2)
		return
	var args := OS.get_cmdline_user_args()
	var map := OsuParser.parse_file("res://songs/ritmo_tenute_140/ritmo_tenute_140_note_lunghe.osu")
	for path in ["integrata", args[0], args[1], args[2]]:
		var skin := SkinLoader.builtin()
		if path.ends_with(".osk"):
			var name_key := SkinLoader.import_osk(path)
			skin = SkinLoader.load_by_name(name_key)
			check(skin.spec != null, path)
		elif path == args[2]:
			skin = SkinLoader.load_skin_dir(path)
			check(skin.spec != null, path)
		var view := ChartPreviewWidget.new()
		add_child(view)
		view.size = get_viewport().get_visible_rect().size
		view.set_beatmap(map, skin, [])
		view.playfield.set("preview_effects", false)
		view.set_time(2300)
		var original: PackedByteArray
		for i in 4:
			var splits: Array[float] = []
			splits.assign([[0.25, 0.5, 0.75], [0.1, 0.2, 0.3], [0.4, 0.5, 0.6], [0.2, 0.6, 0.9]][i])
			Settings.put_touch_splits(splits)
			Settings.touch_zone_top = [0.0, 0.6, 0.2, 0.1][i]
			Settings.debug_mouse_touch = i > 0
			view._fit_playfield()
			view.playfield.queue_redraw()
			await RenderingServer.frame_post_draw
			var img := get_viewport().get_texture().get_image()
			if i == 0:
				original = img.get_data()
				img.save_png(OS.get_environment("APPDATA").path_join(path.get_file() + ".png"))
			else:
				check(original == img.get_data(), "Differenza visiva %s %d" % [path, i])
			var zones := TouchInputRouter.compute_mania_zones(view.size)
			for j in zones.size():
				check(TouchLayout.mania_lane_at(zones, zones[j].get_center()) == j, "Corsia %d" % j)
		print(path.get_file(), " 4 layout, errori cumulativi ", errors)
		view.free()
	var editor := TouchLayoutEditor.new()
	add_child(editor)
	editor.size = Vector2(420, 230)
	Settings.touch_mirrored = false
	editor.changed.connect(func(splits: Array[float], top: float) -> void:
		Settings.put_touch_splits(splits)
		Settings.touch_zone_top = top)
	editor.queue_redraw()
	await RenderingServer.frame_post_draw
	for index in editor._handles.size():
		# Ogni gesto sposta anche le altre maniglie.
		var h: Dictionary = editor._handles[index]
		var press := InputEventScreenTouch.new()
		press.index = 4
		press.pressed = true
		press.position = h.pos
		editor._gui_input(press)
		check(editor._drag == h.key, "Presa %d" % h.key)
		var drag := InputEventScreenDrag.new()
		drag.index = 5
		drag.position = Vector2(8000, -9000)
		editor._gui_input(drag)
		check(Settings.touch_splits() == editor._start_splits, "Secondo dito")
		drag.index = 4
		editor._gui_input(drag)
		press.pressed = false
		press.position = drag.position
		editor._gui_input(press)
		check(editor._drag == TouchLayoutEditor.NONE, "Rilascio")
		await RenderingServer.frame_post_draw
		for item: Dictionary in editor._handles:
			check(Rect2(Vector2.ZERO, editor.size).grow(-13).has_point(item.pos), "Maniglia fuori limite")
	editor.free()
	print("B3 END errors=", errors)
	get_tree().quit(errors)
