## Fondale dei menu. In home mostra l'illustrazione del tema composta per il formato dello schermo
## (HomeComposition); nelle altre schermate un cielo sfumato nelle tinte dello stesso tema.
## La decorazione resta indipendente dall'input.
class_name HubBackdrop
extends Control

const SKY := preload("res://assets/resonance/void_sky.png")
const SCENE := preload("res://src/ui/widgets/hub_scene.gdshader")
const LAYERED := preload("res://src/ui/widgets/hub_layers.gdshader")
## Nome nello shader → file nella cartella del tema.
const LAYERS: Dictionary = {"details": "dettagli", "hair": "capelli", "body": "corpo", "hands": "mani", "lids": "palpebre"}
const BLINK_SEC := 0.22
const GALAXY := preload("res://src/ui/widgets/void_galaxy.gdshader")

var home: bool = true

var stars := Stardust.new()
var _art: Texture2D
var _scene := ShaderMaterial.new()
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
	_scene.shader = SCENE if home else GALAXY
	material = _scene
	add_child(stars)
	if not home:
		stars.self_modulate.a = 0.20
	stars.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	stars.rich = home
	set_motion(Settings.hub_motion)
	apply_theme(HubTheme.by_id(Settings.hub_theme))


func apply_theme(t: HubTheme) -> void:
	stars.tint = t.glow
	stars.embers = t.embers
	stars.queue_redraw()
	if home:
		# Caricata solo quella in uso: due tavole insieme occuperebbero il doppio della memoria.
		_art = load(t.art_path) as Texture2D
		_scene.shader = SCENE if t.layers == "" else LAYERED
		for key: String in LAYERS:
			_scene.set_shader_parameter(key, null if t.layers == "" else load(t.layers + str(LAYERS[key]) + ".webp"))
		_scene.set_shader_parameter("night", _rgb(t.night))
		_scene.set_shader_parameter("glow", _rgb(t.glow))
	else:
		_art = SKY
		_scene.set_shader_parameter("mid_tint", _rgb(t.sky_mid))
		_scene.set_shader_parameter("core_tint", _rgb(t.sky_core))
		_scene.set_shader_parameter("ink", _rgb(t.night) * 0.3)
	queue_redraw()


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
	queue_redraw()


static func _rgb(c: Color) -> Vector3:
	return Vector3(c.r, c.g, c.b)


func _draw() -> void:
	if size.x <= 0 or size.y <= 0 or _art == null:
		return
	if home:
		draw_texture_rect(_art, Rect2(Vector2.ZERO, size), false)
		return
	var source := _art.get_size()
	var crop := size / maxf(size.x / source.x, size.y / source.y)
	var origin := (source - crop) * Vector2(0.65, 0.12)
	draw_texture_rect_region(_art, Rect2(Vector2.ZERO, size), Rect2(origin, crop))


## Particelle: stelle o braci su più piani, frammenti che galleggiano, stelle cadenti.
class Stardust extends Control:
	const PLAIN := 36
	var time: float = 0.0
	var elapsed: float = 0.0
	var tint: Color = Palette.LAVENDER
	var embers: bool = false
	## Versione piena per la home; nelle altre schermate poche luci lente a 24 Hz.
	var rich: bool = false
	var look := Vector2.ZERO
	var beat: float = 0.0
	var _shard := PackedVector2Array([Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO])
	var _half := PackedVector2Array([Vector2.ZERO, Vector2.ZERO, Vector2.ZERO])

	func _process(delta: float) -> void:
		elapsed += delta
		if rich or elapsed >= 1.0 / 24.0:
			time += elapsed
			elapsed = 0.0
			queue_redraw()

	func _draw() -> void:
		if size.x <= 1.0 or size.y <= 1.0:
			return
		if embers:
			_draw_embers()
		else:
			_draw_stars()
		if rich:
			_draw_shards()

	func _count(full: int) -> int:
		if not rich:
			return PLAIN
		return full / 2 if OS.has_feature("mobile") else full

	## I piani vicini seguono di più lo sguardo.
	func _shift(depth: float) -> Vector2:
		return -look * size.y * (0.006 + 0.040 * depth)

	func _draw_stars() -> void:
		var unit: float = size.y / 720.0
		for i in _count(110):
			var phase := i * 2.4
			var depth: float = fposmod(i * 0.731, 1.0)
			var light := pow(0.5 + 0.5 * sin(time * (1.2 + depth) + phase), 3.0)
			var drift: float = time * (0.0015 + 0.0075 * depth * depth) if rich else 0.0
			var p := size * Vector2(fposmod(i * 0.618 - drift, 1.0), fposmod(i * 0.391 - drift * 0.6, 1.0)) + _shift(depth)
			p.y += 6.0 * sin(time * 0.42 + phase)
			var ink := Color(tint.lerp(Color.WHITE, 0.6), minf(1.0, light * 0.85 + beat * 0.25))
			var r: float = (1.0 + 1.5 * depth) * unit if rich else 1.6
			draw_circle(p, r, ink)
			if i % 3 == 0:
				for axis in [Vector2.RIGHT, Vector2.UP]:
					var ray: Vector2 = axis * (light + beat * 0.5) * (5.0 + 7.0 * depth) * (unit if rich else 1.0)
					draw_line(p - ray, p + ray, ink, 1.0, true)
		_comet(8.0 if not rich else 6.5, 0.0, Vector2(0.42, 0.0))
		if rich:
			_comet(9.0, 4.3, Vector2(1.02, 0.02))
			_comet(11.0, 7.1, Vector2(0.24, -0.02))

	func _comet(period: float, delay: float, from: Vector2) -> void:
		var t := fposmod(time + delay, period)
		if t >= 1.0:
			return
		var unit: float = size.y / 720.0 if rich else 1.0
		var step := Vector2(9, -5.28) * unit if rich else Vector2(6, -3.52)
		var head := size * from + Vector2(-430, 252) * t * unit
		for i in 16:
			var a := head + step * i
			draw_line(a, a + step, Color(tint.lerp(Color.WHITE, 0.4), sin(t * PI) * (16 - i) / 17.0), (2.4 - i * 0.12) * unit, true)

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
			draw_circle(p, r * 3.0, Color(tint, light * 0.16), true, -1.0, true)
			draw_circle(p, r, Color(tint.lerp(Color.WHITE, 0.35), minf(1.0, light * 0.9)), true, -1.0, true)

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
			draw_colored_polygon(_shard, Color(tint.darkened(0.35), a))
			draw_colored_polygon(_half, Color(tint.lerp(Color.WHITE, 0.45), a * 0.8))
