## Fondale dei menu. In home mostra l'illustrazione del tema composta per il formato dello schermo
## (HomeComposition); nelle altre schermate un cielo sfumato nelle tinte dello stesso tema.
## La decorazione resta indipendente dall'input.
class_name HubBackdrop
extends Control

const SKY := preload("res://assets/resonance/void_sky.png")
const SCENE := preload("res://src/ui/widgets/hub_scene.gdshader")
const GALAXY := preload("res://src/ui/widgets/void_galaxy.gdshader")

var home: bool = true

var stars := Stardust.new()
var _art: Texture2D
var _scene := ShaderMaterial.new()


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
	stars.set_process(Settings.hub_motion)
	apply_theme(HubTheme.by_id(Settings.hub_theme))


func apply_theme(t: HubTheme) -> void:
	stars.tint = t.glow
	stars.embers = t.embers
	stars.queue_redraw()
	if home:
		# Caricata solo quella in uso: due tavole insieme occuperebbero il doppio della memoria.
		_art = load(t.art_path) as Texture2D
		_scene.set_shader_parameter("night", _rgb(t.night))
	else:
		_art = SKY
		_scene.set_shader_parameter("mid_tint", _rgb(t.sky_mid))
		_scene.set_shader_parameter("core_tint", _rgb(t.sky_core))
		_scene.set_shader_parameter("ink", _rgb(t.night) * 0.3)
	queue_redraw()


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


class Stardust extends Control:
	var time: float = 0.0
	var elapsed: float = 0.0
	var tint: Color = Palette.LAVENDER
	var embers: bool = false

	func _process(delta: float) -> void:
		elapsed += delta
		if elapsed >= 1.0 / 24.0:
			time += elapsed
			elapsed = 0.0
			queue_redraw()

	func _draw() -> void:
		if embers:
			_draw_embers()
		else:
			_draw_stars()

	func _draw_stars() -> void:
		for i in 36:
			var phase := i * 2.4
			var light := pow(0.5 + 0.5 * sin(time * 1.6 + phase), 4.0)
			var p := size * Vector2(fposmod(i * 0.618, 1.0), fposmod(i * 0.391, 1.0))
			p.y += 6.0 * sin(time * 0.42 + phase)
			var ink := Color(tint.lerp(Color.WHITE, 0.6), light * 0.8)
			draw_circle(p, 1.6, ink)
			if i % 3 == 0:
				for axis in [Vector2.RIGHT, Vector2.UP]:
					var ray: Vector2 = axis * light * 6.0
					draw_line(p - ray, p + ray, ink, 1.0, true)
		var t := fposmod(time, 8.0)
		if t < 1.0:
			var head := Vector2(size.x * 0.42, 0) + Vector2(-310, 182) * t
			for i in 12:
				var a := head + Vector2(6,-3.52) * i
				draw_line(a, a + Vector2(6,-3.52), Color(tint, sin(t * PI) * (12-i)/16.0), 1.4, true)

	## Braci: salgono piano ondeggiando, si accendono a metà strada e si spengono in alto.
	func _draw_embers() -> void:
		for i in 34:
			var speed: float = 0.018 + 0.022 * fposmod(i * 0.37, 1.0)
			var life: float = fposmod(i * 0.391 + time * speed, 1.0)
			var x: float = fposmod(i * 0.618, 1.0) * size.x + 14.0 * sin(time * 0.7 + i * 2.1)
			var p := Vector2(x, size.y * (1.0 - life))
			var light: float = sin(life * PI) * (0.65 + 0.35 * sin(time * 3.0 + i))
			var r: float = 1.2 + 1.2 * fposmod(i * 0.73, 1.0)
			draw_circle(p, r * 2.6, Color(tint, light * 0.16), true, -1.0, true)
			draw_circle(p, r, Color(tint.lerp(Color.WHITE, 0.35), light * 0.85), true, -1.0, true)
