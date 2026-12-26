## Fondale dei menu. In home mostra l'illustrazione del tema composta per il formato dello schermo
## (HomeComposition); nelle altre schermate un cielo sfumato nelle tinte dello stesso tema.
## La decorazione resta indipendente dall'input.
##
## Lo shader del fondale gira in un SubViewport: il cielo, che è fermo, si calcola una volta sola e
## poi si copia. Sul telefono anche la tavola animata si calcola alla sua risoluzione vera e non a
## quella dello schermo: i pixel in più non aggiungono dettaglio e costavano metà del frame.
class_name HubBackdrop
extends Control

const SKY := preload("res://assets/resonance/void_sky.png")
const LAYERED := preload("res://src/ui/widgets/hub_layers.gdshader")
## Nome nello shader → file nella cartella dei livelli.
const LAYERS: Dictionary = {"details": "dettagli", "hair": "capelli", "body": "corpo", "hands": "mani", "lids": "palpebre"}
const BLINK_SEC := 0.22
## Celle della griglia su cui hub_layers calcola i movimenti: circa 21 punti della tavola l'una.
const GRID := Vector2i(64, 36)
static var _grid: ArrayMesh
## Livelli già decodificati. Rileggerli a ogni ritorno in home bloccava il gioco per centinaia di ms.
static var _layers: Dictionary = {}
## Percorsi chiesti in sottofondo e non ancora ritirati.
static var _asked: Dictionary = {}
const GALAXY := preload("res://src/ui/widgets/void_galaxy.gdshader")

var home: bool = true

var stars := Stardust.new()
var _art: Texture2D
var _scene := ShaderMaterial.new()
var _view := SubViewport.new()
var _board := Control.new()
## Larghezza logica della tavola (da HomeComposition).
var _art_width: float = 0.0
var _art_height: float = 0.0
## Stato del movimento, letto anche dai comandi della home.
var clock: float = 0.0
var look := Vector2.ZERO
var beat: float = 0.0
var _bass_mean: float = 0.0
var _rest := Vector2.ZERO
## Battito di ciglia: quando inizia il prossimo (secondi di clock).
var _blink_at: float = 2.5
var _chance := RandomNumberGenerator.new()


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	stars.mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_scene.shader = LAYERED if home else GALAXY
	_view.disable_3d = true
	_view.gui_disable_input = true
	_view.size_2d_override_stretch = true
	_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_board.material = _scene
	_board.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_board.draw.connect(_draw_board)
	_view.add_child(_board)
	add_child(_view)
	resized.connect(_fit_view)
	get_window().size_changed.connect(_fit_view)
	add_child(stars)
	if not home:
		stars.self_modulate.a = 0.20
	stars.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	stars.rich = home
	set_motion(Settings.hub_motion)
	_apply_theme(HubTheme.current())
	_fit_view()


func _apply_theme(t: HubTheme) -> void:
	stars.tint = t.glow
	stars.queue_redraw()
	if home:
		_art = _layer("fondo")
		for key: String in LAYERS:
			_scene.set_shader_parameter(key, _layer(str(LAYERS[key])))
		_scene.set_shader_parameter("night", _rgb(t.night))
		_scene.set_shader_parameter("glow", _rgb(t.glow))
	else:
		_art = SKY
		_scene.set_shader_parameter("mid_tint", _rgb(t.sky_mid))
		_scene.set_shader_parameter("core_tint", _rgb(t.sky_core))
		_scene.set_shader_parameter("ink", _rgb(t.night) * 0.3)
	_render_board()


static func _layer(file: String) -> Texture2D:
	if not _layers.has(file):
		var path: String = _layer_path(file)
		_layers[file] = ResourceLoader.load_threaded_get(path) if _asked.has(path) else load(path)
		_asked.erase(path)
	return _layers[file] as Texture2D


static func _layer_path(file: String) -> String:
	return HubTheme.LAYERS + file + ".webp"


## Durante la partita l'illustrazione (circa 80 MB) non serve.
static func release_layers() -> void:
	# Una lettura non ritirata terrebbe le immagini in memoria per tutta la partita.
	for path: String in _asked:
		ResourceLoader.load_threaded_get(path)
	_asked.clear()
	_layers.clear()


## La rilegge in sottofondo, così il ritorno in home non si ferma ad aspettarla.
static func prepare_layers() -> void:
	for file: String in ["fondo"] + LAYERS.values():
		var path: String = _layer_path(file)
		if not _layers.has(file) and not _asked.has(path) and ResourceLoader.load_threaded_request(path) == OK:
			_asked[path] = true


## Accende o spegne ogni movimento; da spento la tavola torna ferma nella sua inquadratura.
func set_motion(on: bool) -> void:
	stars.set_process(on)
	set_process(on and home)
	if not on:
		look = Vector2.ZERO
		beat = 0.0
	if home:
		_scene.set_shader_parameter("motion", 1.0 if on else 0.0)
		_push()
		_render_board()


func _process(delta: float) -> void:
	clock += delta
	look = look.lerp(_aim(delta), 1.0 - exp(-delta * 4.0))
	beat = maxf(beat * exp(-delta * 6.5), _bass_hit(delta))
	stars.look = look
	stars.beat = beat
	_push()


func _push() -> void:
	_scene.set_shader_parameter("clock", clock)
	_scene.set_shader_parameter("look", look)
	_scene.set_shader_parameter("beat", beat)
	_scene.set_shader_parameter("blink", _blink())


## Quanto sono chiusi gli occhi. Intervallo irregolare, a volte due battiti di fila.
func _blink() -> float:
	if not is_processing():
		return 0.0
	var t: float = (clock - _blink_at) / BLINK_SEC
	if t < 0.0:
		return 0.0
	if t >= 1.0:
		_blink_at = clock + (0.12 if _chance.randf() < 0.18 else _chance.randf_range(2.2, 6.0))
		return 0.0
	# Si chiudono in fretta e si riaprono più piano.
	return smoothstep(0.0, 0.3, t) * (1.0 - smoothstep(0.5, 1.0, t))


## Da dove si guarda: il mouse sul PC, l'inclinazione rispetto alla presa abituale sul telefono.
func _aim(delta: float) -> Vector2:
	if OS.has_feature("mobile"):
		var g: Vector3 = Input.get_gravity()
		var tilt := Vector2(g.x, -g.y)
		_rest = tilt if _rest == Vector2.ZERO else _rest.lerp(tilt, 1.0 - exp(-delta * 0.5))
		return ((tilt - _rest) / 3.0).limit_length(1.0)
	if size.x <= 0.0 or size.y <= 0.0:
		return Vector2.ZERO
	return ((get_local_mouse_position() / size - Vector2(0.5, 0.5)) * 2.0).clamp(-Vector2.ONE, Vector2.ONE)


## Colpo dei bassi rispetto alla loro media: funziona anche a volume basso. L'analizzatore lo
## accende il lettore (MusicPlayerCard); senza musica resta zero.
func _bass_hit(delta: float) -> float:
	var fft: AudioEffectSpectrumAnalyzerInstance = MusicService.menu_spectrum() if MusicService.is_playing() else null
	if fft == null:
		return 0.0
	var stereo: Vector2 = fft.get_magnitude_for_frequency_range(35.0, 150.0)
	var level: float = maxf(stereo.x, stereo.y)
	var hit: float = clampf((level / maxf(_bass_mean, 0.00002) - 1.25) * 0.9, 0.0, 1.0) if _bass_mean > 0.0 else 0.0
	_bass_mean = lerpf(_bass_mean, level, 1.0 - exp(-delta * 1.6))
	return hit


## Applica la composizione calcolata dalla schermata (la stessa dei comandi).
func compose(c: HomeComposition) -> void:
	if size.x <= 0.0 or size.y <= 0.0:
		return
	_scene.set_shader_parameter("origin", c.art.position / size)
	_scene.set_shader_parameter("extent", c.art.size / size)
	_scene.set_shader_parameter("fade", c.fade / size.y)
	_scene.set_shader_parameter("shade_x", c.shade_x / size.x)
	_art_width = c.art.size.x
	_art_height = c.art.size.y
	_fit_view()


func _fit_view() -> void:
	if not is_inside_tree() or size.x < 1.0 or size.y < 1.0:
		return
	var screen: float = get_viewport().get_final_transform().get_scale().x * get_global_transform_with_canvas().get_scale().x
	var factor: float = HomeComposition.view_scale(maxf(screen, 0.01), _art_width, home and OS.has_feature("mobile"))
	_view.size = Vector2i((size * factor).ceil()).max(Vector2i.ONE * 2)
	_view.size_2d_override = Vector2i(size.ceil())
	_board.size = size
	if home and _art_width > 0.0:
		_scene.set_shader_parameter("lod", HomeComposition.board_lod(Vector2(_art_width, _art_height) * factor, OS.has_feature("mobile")))
	_board.queue_redraw()
	_render_board()
	queue_redraw()


## In moto si ridisegna a ogni frame, da fermo una volta sola.
func _render_board() -> void:
	var live: bool = home and is_processing()
	_board.queue_redraw()
	_view.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE if live else SubViewport.UPDATE_ONCE


static func _rgb(c: Color) -> Vector3:
	return Vector3(c.r, c.g, c.b)


func _draw() -> void:
	draw_texture_rect(_view.get_texture(), Rect2(Vector2.ZERO, size), false)


func _draw_board() -> void:
	if size.x <= 0 or size.y <= 0 or _art == null:
		return
	if home:
		if _grid == null:
			_grid = _make_grid()
		_board.draw_mesh(_grid, _art, Transform2D(0.0, size, 0.0, Vector2.ZERO))
		return
	var source := _art.get_size()
	var crop := size / maxf(size.x / source.x, size.y / source.y)
	var origin := (source - crop) * Vector2(0.65, 0.12)
	_board.draw_texture_rect_region(_art, Rect2(Vector2.ZERO, size), Rect2(origin, crop))


## Griglia da (0, 0) a (1, 1) con le UV uguali alla posizione.
static func _make_grid() -> ArrayMesh:
	var points := PackedVector2Array()
	var order := PackedInt32Array()
	for y in GRID.y + 1:
		for x in GRID.x + 1:
			points.append(Vector2(x, y) / Vector2(GRID))
	for y in GRID.y:
		for x in GRID.x:
			var i: int = y * (GRID.x + 1) + x
			var below: int = i + GRID.x + 1
			order.append_array([i, i + 1, below, below, i + 1, below + 1])
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_TEX_UV] = points
	arrays[Mesh.ARRAY_INDEX] = order
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, Mesh.ARRAY_FLAG_USE_2D_VERTICES)
	return mesh


## Particelle: braci su più piani e frammenti che galleggiano.
class Stardust extends Control:
	const PLAIN := 36
	const DISC := 64
	## Un disco bianco per tutte le luci: con una sola texture si disegnano in una chiamata sola.
	static var _disc: ImageTexture
	var time: float = 0.0
	var elapsed: float = 0.0
	var tint: Color = Palette.LAVENDER
	## Versione piena per la home; nelle altre schermate poche luci lente a 24 Hz.
	var rich: bool = false
	var look := Vector2.ZERO
	var beat: float = 0.0
	var _shard := PackedVector2Array([Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO])
	var _half := PackedVector2Array([Vector2.ZERO, Vector2.ZERO, Vector2.ZERO])
	var _shard_ink := PackedColorArray([Color.WHITE])
	var _half_ink := PackedColorArray([Color.WHITE])
	var _no_uv := PackedVector2Array()

	func _process(delta: float) -> void:
		elapsed += delta
		if rich or elapsed >= 1.0 / 24.0:
			time += elapsed
			elapsed = 0.0
			queue_redraw()

	func _draw() -> void:
		if size.x <= 1.0 or size.y <= 1.0:
			return
		if _disc == null:
			_disc = _make_disc()
		_draw_embers()
		if rich:
			_draw_shards()

	func _count(full: int) -> int:
		if not rich:
			return PLAIN
		return full / 2 if OS.has_feature("mobile") else full

	## I piani vicini seguono di più lo sguardo.
	func _shift(depth: float) -> Vector2:
		return -look * size.y * (0.006 + 0.040 * depth)

	## Braci: salgono ondeggiando, si accendono a metà strada e si spengono in alto.
	func _draw_embers() -> void:
		var unit: float = size.y / 720.0 if rich else 1.0
		for i in _count(96):
			var depth: float = fposmod(i * 0.731, 1.0) if rich else 0.3
			var speed: float = (0.018 + 0.022 * fposmod(i * 0.37, 1.0)) * (1.0 + depth * 1.6 if rich else 1.0)
			var life: float = fposmod(i * 0.391 + time * speed, 1.0)
			var sway: float = (14.0 + 26.0 * depth) * sin(time * (0.7 + depth * 0.6) + i * 2.1) * unit
			var p := Vector2(fposmod(i * 0.618, 1.0) * size.x + sway, size.y * (1.0 - life)) + (_shift(depth) if rich else Vector2.ZERO)
			var light: float = sin(life * PI) * (0.65 + 0.35 * sin(time * 3.0 + i)) + beat * 0.3 * sin(life * PI)
			var r: float = (1.0 + 1.2 * fposmod(i * 0.73, 1.0) + 1.1 * depth) * unit
			_light(p, r * 3.0, Color(tint, light * 0.16))
			_light(p, r, Color(tint.lerp(Color.WHITE, 0.35), minf(1.0, light * 0.9)))

	func _light(p: Vector2, r: float, color: Color) -> void:
		# Il disco lascia un pixel di margine per il bordo morbido.
		var half: float = r * DISC / (DISC - 2.0)
		draw_texture_rect(_disc, Rect2(p - Vector2(half, half), Vector2(half, half) * 2.0), false, color)

	static func _make_disc() -> ImageTexture:
		var img := Image.create_empty(DISC, DISC, false, Image.FORMAT_RGBA8)
		for y in DISC:
			for x in DISC:
				var d: float = Vector2(x + 0.5, y + 0.5).distance_to(Vector2.ONE * DISC * 0.5)
				img.set_pixel(x, y, Color(1, 1, 1, clampf(DISC * 0.5 - 0.5 - d, 0.0, 1.0)))
		img.generate_mipmaps()
		return ImageTexture.create_from_image(img)

	## Frammenti che ruotano e salgono piano ai lati, lontano dal volto.
	func _draw_shards() -> void:
		var unit: float = size.y / 720.0
		for i in 12:
			var depth: float = fposmod(i * 0.417 + 0.2, 1.0)
			var life: float = fposmod(i * 0.283 + time * (0.010 + 0.014 * depth), 1.0)
			var lane: float = fposmod(i * 0.618, 1.0)
			lane = lane * 0.72 if i % 2 == 0 else 0.78 + lane * 0.24
			if i % 2 == 0:
				lane *= 0.55
			var c := Vector2(lane * size.x, size.y * (1.1 - 1.2 * life)) + _shift(0.4 + depth)
			c.x += 18.0 * unit * sin(time * 0.5 + i)
			var turn: float = time * (0.35 + 0.3 * depth) * (1.0 if i % 3 else -1.0) + i
			var tall: float = (6.0 + 9.0 * depth) * unit
			# La larghezza che oscilla dà l'idea di una scheggia che gira su sé stessa.
			var wide: float = tall * (0.16 + 0.30 * absf(cos(time * 0.9 + i * 1.7)))
			var up := Vector2.UP.rotated(turn)
			var side := Vector2.RIGHT.rotated(turn)
			_shard[0] = c + up * tall
			_shard[1] = c + side * wide
			_shard[2] = c - up * tall
			_shard[3] = c - side * wide
			_half[0] = _shard[0]
			_half[1] = _shard[1]
			_half[2] = _shard[2]
			var a: float = sin(life * PI) * (0.55 + 0.25 * beat)
			_shard_ink[0] = Color(tint.darkened(0.35), a)
			_half_ink[0] = Color(tint.lerp(Color.WHITE, 0.45), a * 0.8)
			# draw_primitive e non draw_colored_polygon: quello crea e butta un buffer sulla scheda
			# grafica per ogni scheggia a ogni fotogramma.
			draw_primitive(_shard, _shard_ink, _no_uv)
			draw_primitive(_half, _half_ink, _no_uv)
