## Render "golden" dei playfield in una SubViewport, con la skin sintetica completa e con quella
## integrata, a istanti fissi (nessun orologio reale: set_time con tempi sintetici).
## Serve un renderer vero: con --headless il renderer è finto e le immagini sono vuote, quindi
## questo script NON è nei test unitari e va lanciato con finestra:
##   godot --path . --script res://tests/unit/render/golden_render.gd            (confronta)
##   godot --path . --script res://tests/unit/render/golden_render.gd -- aggiorna (riscrive)
## Confronto con Image.compute_image_metrics: errore quadratico medio sotto soglia (i driver
## possono differire di qualche livello sui bordi antialias).
extends SceneTree

const Fixtures := preload("res://tests/unit/render/render_skin_fixtures.gd")
const GOLDEN_DIR := "res://tests/unit/render/golden"
const SIZE := Vector2i(640, 360)
const MAX_RMSE := 6.0
const MAP_4K := "res://songs/ritmo_tenute_140/ritmo_tenute_140_note_lunghe.osu"
const MAP_TAIKO := "res://songs/ritmo_tamburo_160/ritmo_tamburo_160_tamburo.osu"

var _failures: int = 0


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	var update: bool = OS.get_cmdline_user_args().has("aggiorna")
	var skin: SkinConfig = SkinLoader.load_skin_dir(Fixtures.render_complete())
	var upside: SkinConfig = SkinLoader.load_skin_dir(Fixtures.render_upside_down())
	var builtin: SkinConfig = SkinLoader.builtin()
	var circle: SkinConfig = SkinLoader.load_skin_dir(Fixtures.render_circle())
	var arrow: SkinConfig = SkinLoader.load_skin_dir(Fixtures.render_arrow())
	var percy: SkinConfig = SkinLoader.load_skin_dir(Fixtures.render_percy())
	var hud: SkinConfig = SkinLoader.load_skin_dir(Fixtures.render_hud())
	# [nome, mappa, skin, istante, velocità, salute (<0 = barra nascosta), combo]
	var cases: Array = [
		["4k_integrata", MAP_4K, builtin, 21500.0],
		["4k_cerchio", MAP_4K, circle, 1950.0, 10.0],
		["4k_skin", MAP_4K, skin, 21500.0],
		["4k_capovolta", MAP_4K, upside, 21500.0],
		["4k_freccia", MAP_4K, arrow, 27600.0, 20.0],
		["4k_percy", MAP_4K, percy, 27600.0, 20.0],
		["4k_hud", MAP_4K, hud, 21500.0, 20.0, 0.35, 1234],
		["4k_integrata_salute", MAP_4K, builtin, 21500.0, 20.0, 0.7, 0],
		["tamburo_integrata", MAP_TAIKO, builtin, 30000.0],
		["tamburo_skin", MAP_TAIKO, skin, 30000.0],
	]
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(GOLDEN_DIR))
	for c in cases:
		var speed: float = c[4] if c.size() > 4 else 20.0
		var hp: float = c[5] if c.size() > 5 else -1.0
		var combo: int = c[6] if c.size() > 6 else 0
		var a: Image = await _render(c[1], c[2], c[3], speed, hp, combo)
		var b: Image = await _render(c[1], c[2], c[3], speed, hp, combo)
		var name: String = c[0]
		if a == null or b == null:
			_fail(name + ": render non riuscito")
			continue
		var same: Dictionary = a.compute_image_metrics(b, false)
		if float(same["mean"]) > 0.01:
			_fail("%s: due render dello stesso istante differiscono (media %.3f)" % [name, same["mean"]])
		if name == "4k_cerchio":
			_check_circle_body(a)
		var path: String = GOLDEN_DIR.path_join(name + ".png")
		if update or not FileAccess.file_exists(path):
			a.save_png(ProjectSettings.globalize_path(path))
			print("  SCRITTO ", path)
			continue
		var golden := Image.load_from_file(ProjectSettings.globalize_path(path))
		golden.convert(a.get_format())
		var m: Dictionary = a.compute_image_metrics(golden, false)
		if float(m["root_mean_squared"]) > MAX_RMSE:
			_fail("%s: diverso dal golden (rmse %.2f > %.2f)" % [name, m["root_mean_squared"], MAX_RMSE])
			a.save_png(ProjectSettings.globalize_path(GOLDEN_DIR.path_join(name + "_ottenuto.png")))
		else:
			print("  OK      %s  rmse %.2f" % [name, m["root_mean_squared"]])
	await _check_blank(SkinLoader.load_skin_dir(Fixtures.render_blank()))
	print("=== golden: %d problemi ===" % _failures)
	quit(0 if _failures == 0 else 1)


## Skin a cerchio: ogni tratto verticale di pixel del corpo (verde) deve finire SOTTO un disco
## rosso (testa o coda), mai sul fondo scuro: se il corpo spuntasse dalla curvatura del cerchio,
## sopra o sotto il tratto verde ci sarebbe il nero. Si guarda solo sopra la zona dei tasti.
func _check_circle_body(img: Image) -> void:
	var limit: int = int(img.get_height() * 0.82)
	var bad: int = 0
	var green: int = 0
	for x in img.get_width():
		var y: int = 0
		while y < limit:
			if not _is_body(img.get_pixel(x, y)):
				y += 1
				continue
			var y0: int = y
			while y < limit and _is_body(img.get_pixel(x, y)):
				y += 1
			green += y - y0
			if y0 > 0 and not _red_near(img, x, y0 - 1, -1):
				bad += 1
			if y < limit and not _red_near(img, x, y, 1):
				bad += 1
	if green == 0:
		_fail("4k_cerchio: nessun pixel del corpo nel render")
	elif bad > 0:
		_fail("4k_cerchio: %d estremità del corpo fuori dalla sagoma delle teste" % bad)
	else:
		print("  OK      4k_cerchio: corpo dentro le teste (%d px verdi)" % green)


## v0.6 (piano 3.1): skin con _blank. Colonna 1 premuta e colpita con giudizio MAX: sopra la
## zona dei tasti l'immagine deve essere IDENTICA a quella senza tocco (zero quadrati o barre),
## mentre il contorno del tasto premuto (KeyImage#D) deve cambiare i pixel dei tasti.
func _check_blank(skin: SkinConfig) -> void:
	var t: float = 21500.0
	var idle: Image = await _render(MAP_4K, skin, t, 20.0, -1.0, 0, -1)
	var hit: Image = await _render(MAP_4K, skin, t, 20.0, -1.0, 0, 1)
	if idle == null or hit == null:
		_fail("4k_blank: render non riuscito")
		return
	# i tasti della fixture sono alti 160 px SD (768 px di riferimento): sopra c'è solo la colonna
	var key_top: int = SIZE.y - int(160.0 * SIZE.y / 768.0) - 2
	var whitish: int = 0
	var diff_above: int = 0
	var diff_keys: int = 0
	for y in SIZE.y:
		for x in SIZE.x:
			var a: Color = idle.get_pixel(x, y)
			var b: Color = hit.get_pixel(x, y)
			var d: float = absf(a.r - b.r) + absf(a.g - b.g) + absf(a.b - b.b)
			if d > 0.06:
				if y < key_top:
					diff_above += 1
				else:
					diff_keys += 1
				# i file predefiniti della fixture sono bianchi: un pixel quasi bianco nuovo = luce
				if b.r > 0.8 and b.g > 0.8 and b.b > 0.8:
					whitish += 1
	if diff_above > 0 or whitish > 0:
		_fail("4k_blank: %d pixel di luce/quadrati sopra i tasti, %d pixel bianchi nuovi al colpo" % [diff_above, whitish])
		hit.save_png(ProjectSettings.globalize_path(GOLDEN_DIR.path_join("4k_blank_ottenuto.png")))
	elif diff_keys == 0:
		_fail("4k_blank: il contorno del tasto premuto non si vede")
	else:
		print("  OK      4k_blank: zero luci sopra i tasti, contorno del tasto premuto (%d px)" % diff_keys)


func _is_body(c: Color) -> bool:
	return c.g > 0.6 and c.r < 0.35 and c.b < 0.35


func _red_near(img: Image, x: int, y: int, dir: int) -> bool:
	for k in 3:
		var yy: int = y + dir * k
		if yy < 0 or yy >= img.get_height():
			return true
		var c: Color = img.get_pixel(x, yy)
		if c.r > 0.5:
			return true
	return false


func _fail(msg: String) -> void:
	_failures += 1
	print("  FALLITO ", msg)


## Disegna un playfield a un istante fisso e restituisce l'immagine della SubViewport.
## press_lane >= 0: quella colonna è premuta e appena colpita con un MAX (prova 4k_blank).
func _render(osu: String, skin: SkinConfig, t: float, speed: float = 20.0, hp: float = -1.0, combo: int = 0, press_lane: int = -1) -> Image:
	var map: BeatmapData = OsuParser.parse_file(osu)
	if map == null:
		return null
	var vp := SubViewport.new()
	vp.size = SIZE
	vp.disable_3d = true
	vp.transparent_bg = false
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	var bg := ColorRect.new()
	bg.color = Color(0.04, 0.05, 0.07)
	bg.size = Vector2(SIZE)
	vp.add_child(bg)
	var field: Control
	if map.mode == BeatmapData.Mode.TAIKO:
		var tp := TaikoPlayfield.new()
		tp.particles_enabled = false
		field = tp
		tp.position = Vector2(0, 100)
		tp.size = Vector2(SIZE.x, 140)
	else:
		var mp := ManiaPlayfield.new()
		mp.particles_enabled = false
		mp.scroll_speed = speed
		# salute e combo fissi: la rincorsa della barra arriva al valore al primo disegno e il
		# salto 0 -> combo non anima (deterministico)
		mp.show_health = hp >= 0.0
		mp.health = maxf(hp, 0.0)
		mp.combo = combo
		field = mp
		mp.size = Vector2(SIZE)
	field.set("skin", skin)
	vp.add_child(field)
	field.call("set_beatmap", map)
	# stato riproducibile: niente tasti premuti, nessun giudizio, solo il tempo
	field.call("set_time", t)
	if press_lane >= 0 and field is ManiaPlayfield:
		var mpf: ManiaPlayfield = field
		var p: Array[bool] = [false, false, false, false]
		p[press_lane] = true
		mpf.pressed = p
		mpf.on_judged(HitEvent.make(-1, Judgement.Type.PERFECT, 0.0, t, press_lane))
	for i in 3:
		await process_frame
	await RenderingServer.frame_post_draw
	var img: Image = vp.get_texture().get_image()
	vp.queue_free()
	await process_frame
	return img
