## Godot con renderer attivo e due cartelle di skin private dopo --.
extends Node


func _ready() -> void:
	var paths := OS.get_cmdline_user_args()
	if paths.size() != 2 or not OS.get_user_data_dir().replace("\\", "/").contains("/astra-a8/"):
		get_tree().quit(2)
		return
	var map := OsuParser.parse_file("res://songs/ritmo_tenute_140/ritmo_tenute_140_note_lunghe.osu")
	var row := HBoxContainer.new()
	add_child(row)
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var views: Array[ChartPreviewWidget] = []
	for path in paths:
		for up in [false, true]:
			var skin := SkinLoader.load_skin_dir(path)
			if skin.spec == null:
				get_tree().quit(1)
				return
			skin.spec.mania.upside_down = up
			skin.upside_down = up
			var view := ChartPreviewWidget.new()
			row.add_child(Ui.expand(view, true, true))
			view.set_beatmap(map, skin, [])
			views.append(view)
	for t in [750, 810, 910, 1420, 1450]:
		for view in views:
			view.set_time(t)
		await RenderingServer.frame_post_draw
		if t in [910, 1420]:
			get_viewport().get_texture().get_image().save_png(OS.get_environment("APPDATA").path_join("preview%d.png" % t))
	for i in views.size():
		var field := views[i].playfield as ManiaPlayfield
		for c in 4:
			if field._embedded_tip[c] and not is_equal_approx(field._head_off[c], field._tail_off[c]):
				push_error("Punta e testa non allineate nella colonna %d" % c)
				get_tree().quit(1)
				return
		if field._upscroll != (i % 2 == 1) or not field._skinned:
			get_tree().quit(1)
			return
	print("A8 preview OK")
	get_tree().quit()
