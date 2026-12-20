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
	var drums := OsuParser.parse_file("res://songs/ritmo_tamburo_160/ritmo_tamburo_160_tamburo.osu")
	for path in ["integrata", args[0], args[1], args[2], "tamburo"]:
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
		view.set_mode(path == "tamburo")
		view.set_beatmap(drums if path == "tamburo" else map, skin, [])
		view.playfield.set("preview_effects", false)
		view.set_time(2300)
		var original: PackedByteArray
		for i in 4:
			Settings.mania_column_width = [1.0, 0.5, 1.6, 0.85][i]
			Settings.mania_bottom_margin = [0.0, 0.4, 0.2, 0.1][i]
			Settings.mania_stage_offset_x = [0.0, 0.0, 0.0, -0.5][i]
			Settings.mania_hitbox_height = [0.8, 0.3, 1.0, 0.6][i]
			Settings.taiko_layout = ["KDDK", "DDKK", "KKDD", "DRUM"][i]
			Settings.taiko_zone_height = [0.5, 0.2, 1.0, 0.6][i]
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
			for z in TouchInputRouter.compute_taiko_zones(view.size):
				var point: Vector2 = z.rect.get_center() if z.has("rect") else z.center + Vector2(z.side * (z.inner + z.outer) * 0.5, 0)
				check(TouchLayout.taiko_lane_at(TouchInputRouter.compute_taiko_zones(view.size), point) == z.lane, "Tamburo")
		print(path.get_file(), " 4 layout, errori cumulativi ", errors)
		view.free()
	var editor := TouchLayoutEditor.new()
	add_child(editor)
	editor.size = Vector2(420, 230)
	editor.changed.connect(func(key: String, value: float) -> void: Settings.set(key, value))
	for kind in ["mania", "taiko", "tutto"]:
		editor.mode = kind
		Settings.taiko_rim_whole_screen = kind == "tutto"
		Settings.taiko_layout = "DRUM"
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
			check(editor._drag_key == h.key, "Presa " + String(h.key))
			var drag := InputEventScreenDrag.new()
			drag.index = 5
			drag.position = Vector2(8000, -9000)
			editor._gui_input(drag)
			check(editor._drag_value == editor._drag_start_value, "Secondo dito")
			drag.index = 4
			editor._gui_input(drag)
			press.pressed = false
			press.position = drag.position
			editor._gui_input(press)
			check(editor._drag_key == "", "Rilascio")
			await RenderingServer.frame_post_draw
			for item: Dictionary in editor._handles:
				check(Rect2(Vector2.ZERO, editor.size).grow(-13).has_point(item.pos), "Maniglia fuori limite")
	editor.free()
	print("B3 END errors=", errors)
	get_tree().quit(errors)
