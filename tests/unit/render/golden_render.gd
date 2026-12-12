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
	var cases: Array = [
		["4k_integrata", MAP_4K, builtin, 21500.0],
		["4k_skin", MAP_4K, skin, 21500.0],
		["4k_capovolta", MAP_4K, upside, 21500.0],
		["tamburo_integrata", MAP_TAIKO, builtin, 30000.0],
		["tamburo_skin", MAP_TAIKO, skin, 30000.0],
	]
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(GOLDEN_DIR))
	for c in cases:
		var a: Image = await _render(c[1], c[2], c[3])
		var b: Image = await _render(c[1], c[2], c[3])
		var name: String = c[0]
		if a == null or b == null:
			_fail(name + ": render non riuscito")
			continue
		var same: Dictionary = a.compute_image_metrics(b, false)
		if float(same["mean"]) > 0.01:
			_fail("%s: due render dello stesso istante differiscono (media %.3f)" % [name, same["mean"]])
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
	print("=== golden: %d problemi ===" % _failures)
	quit(0 if _failures == 0 else 1)


func _fail(msg: String) -> void:
	_failures += 1
	print("  FALLITO ", msg)


## Disegna un playfield a un istante fisso e restituisce l'immagine della SubViewport.
func _render(osu: String, skin: SkinConfig, t: float) -> Image:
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
		field = mp
		mp.size = Vector2(SIZE)
	field.set("skin", skin)
	vp.add_child(field)
	field.call("set_beatmap", map)
	# stato riproducibile: niente tasti premuti, nessun giudizio, solo il tempo
	field.call("set_time", t)
	for i in 3:
		await process_frame
	await RenderingServer.frame_post_draw
	var img: Image = vp.get_texture().get_image()
	vp.queue_free()
	await process_frame
	return img
