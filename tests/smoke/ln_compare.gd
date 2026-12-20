extends Node

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 2 or not OS.get_environment("APPDATA").contains("ln-qa"):
		get_tree().quit(2)
		return
	var b := OsuParser.parse_file("res://songs/ritmo_tenute_140/ritmo_tenute_140_note_lunghe.osu")
	b.hit_objects.clear()
	for k in 4:
		for c in 4:
			var o := HitObjectData.new()
			o.column = c
			o.time_ms = [1000, 1300, 1800, 2900][k]
			if k == 1 or k == 2:
				o.kind = HitObjectData.Kind.HOLD
				o.end_time_ms = o.time_ms + (165 if k == 1 else 920)
			b.hit_objects.append(o)
	b.sort_and_reindex()
	for name in ["best", "builtin", "taiko"]:
		var taiko: bool = name == "taiko"
		var skin := SkinLoader.load_skin_dir(args[0]) if name == "best" else SkinLoader.builtin()
		var map := OsuParser.parse_file("res://songs/ritmo_tamburo_160/ritmo_tamburo_160_tamburo.osu") if taiko else b
		var dim := get_viewport().get_visible_rect().size
		var game := ChartPreviewWidget.new()
		var preview := ChartPreviewWidget.new()
		add_child(game)
		add_child(preview)
		game.size = dim * Vector2(0.65, 1)
		preview.position.x = dim.x * 0.68
		preview.size = dim * Vector2(0.30, 0.96)
		for view in [game, preview]:
			var mods: Array[int] = []
			view.set_beatmap(map, skin, mods)
		game.playfield.set("preview_mode", false)
		game.playfield.scale = Vector2.ONE
		game.playfield.position = Vector2.ZERO
		game.playfield.size = dim if not taiko else dim * Vector2(1, 0.34)
		var stage := Rect2(Vector2.ZERO, game.playfield.size) if taiko else (game.playfield as ManiaPlayfield).stage_bounds()
		game.playfield.scale = Vector2.ONE * minf(1, game.size.x / stage.size.x)
		game.playfield.position = game.size / 2 - stage.get_center() * game.playfield.scale
		for t in [750, 980, 1150, 1330, 1510, 1730, 1820, 2030, 2240, 2450, 2650, 2740]:
			game.set_time(t)
			preview.set_time(t)
			await RenderingServer.frame_post_draw
			if t == 1150 and name == "best":
				for view in [game, preview]:
					var f := view.playfield as ManiaPlayfield
					print("GEOM ", f.size, " col=", f._col_w[0], " h=", f._skin_note_h[0], "/", f._skin_head_h[0], "/", f._skin_tail_h[0], " key=", f._key_rect[0], " y=",f._line_y)
					for key in ["note0","noteH0","noteL0","noteT0","key0"]:
						print(key, " ", skin.element(key).first_frame().to_dict())
			if t in [980, 1330, 2030, 2740]:
				var path: String = OS.get_environment("APPDATA").path_join("%s-%s-%d.png" % [args[1],name,t])
				get_viewport().get_texture().get_image().save_png(path)
		game.free()
		preview.free()
	get_tree().quit()
