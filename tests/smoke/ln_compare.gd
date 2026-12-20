extends Node

const EPS := 0.0001
var failures := 0


func _check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		push_error(label)


func _ratios(field: ManiaPlayfield, lane: int) -> Dictionary:
	var w: float = field._col_w[lane]
	var x: float = field._col_x[lane]
	var metrics := {"quota": field._line_y / field.size.y, "colonna": w / field.size.y}
	if lane > 0:
		metrics["spazio"] = (x - field._col_x[lane - 1] - field._col_w[lane - 1]) / w
	if field._skinned:
		var key: Rect2 = field._key_rect[lane]
		metrics["nota"] = field._skin_note_h[lane] / w
		metrics["testa"] = field._skin_head_h[lane] / w
		metrics["coda"] = field._skin_tail_h[lane] / w
		metrics["larghezza recettore"] = key.size.x / w
		metrics["altezza recettore"] = key.size.y / w
		metrics["centro recettore"] = (key.get_center().x - x) / w
	else:
		metrics["nota"] = field._note_h / w
	return metrics


func _compare(a: Control, b: Control, sample: String) -> void:
	for field: Control in [a, b]:
		_check(field.scale.x > 0 and absf(field.scale.x - field.scale.y) <= EPS, sample + " scala non uniforme")
	if sample == "taiko":
		_check(absf(a.size.aspect() - b.size.aspect()) <= EPS, "Proporzioni Tamburo")
		return
	var game := a as ManiaPlayfield
	var preview := b as ManiaPlayfield
	_check(game._skinned == preview._skinned and game._skinned == (sample == "best"), sample + " renderer inatteso")
	for c in 4:
		var label := "%s colonna %d " % [sample, c + 1]
		if game._col_w[c] <= 0 or preview._col_w[c] <= 0:
			_check(false, label + "larghezza nulla")
			continue
		var expected := _ratios(game, c)
		var actual := _ratios(preview, c)
		for key: String in expected:
			_check(actual.has(key) and absf(float(actual[key]) - float(expected[key])) <= EPS, label + key)


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var no_png := args.size() == 3 and args[2] == "no-png"
	if (args.size() != 2 and not no_png) or not OS.get_environment("APPDATA").contains("ln-qa"):
		get_tree().quit(2)
		return
	if not DirAccess.dir_exists_absolute(args[0]):
		push_error("Cartella della skin di prova assente")
		get_tree().quit(1)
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
		if name == "best" and (skin == null or skin.spec == null or skin.is_builtin()):
			push_error("Skin di prova non caricata")
			get_tree().quit(1)
			return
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
			if t in [980, 1330, 2030, 2740]:
				_compare(game.playfield, preview.playfield, name)
			if t == 1150 and name == "best":
				for view in [game, preview]:
					var f := view.playfield as ManiaPlayfield
					print("GEOM ", f.size, " col=", f._col_w[0], " h=", f._skin_note_h[0], "/", f._skin_head_h[0], "/", f._skin_tail_h[0], " key=", f._key_rect[0], " y=",f._line_y)
					for key in ["note0","noteH0","noteL0","noteT0","key0"]:
						var element: SkinElement = skin.element(key)
						if element != null and element.first_frame() != null:
							print(key, " ", element.first_frame().to_dict())
						else:
							_check(false, "Elemento mancante nel campione " + key)
			if not no_png and t in [980, 1330, 2030, 2740]:
				var path: String = OS.get_environment("APPDATA").path_join("%s-%s-%d.png" % [args[1],name,t])
				var img := get_viewport().get_texture().get_image()
				_check(img != null and not img.is_empty() and img.save_png(path) == OK, "Cattura fallita " + path)
		game.free()
		preview.free()
	print("F4 LN errori=", failures, " PNG=", not no_png)
	get_tree().quit(1 if failures else 0)
