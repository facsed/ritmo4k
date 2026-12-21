## Fondale Void Requiem. La decorazione resta indipendente dall'input.
class_name HubBackdrop
extends Control

const HOME := preload("res://assets/resonance/void_home.png")
const SKY := preload("res://assets/resonance/void_sky.png")
var home: bool = true
static var motion: bool = true

var stars := Stardust.new()

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	stars.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var blend := ShaderMaterial.new()
	blend.shader = preload("res://src/ui/widgets/void_stage.gdshader") if home else preload("res://src/ui/widgets/void_galaxy.gdshader")
	material = blend
	add_child(stars)
	if not home:
		stars.self_modulate.a = 0.20
	stars.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	stars.set_process(motion)

func _draw() -> void:
	if size.x <= 0 or size.y <= 0:
		return
	if home:
		var shader_material := material as ShaderMaterial
		shader_material.set_shader_parameter("aspect", size.aspect())
		draw_texture_rect(HOME, Rect2(Vector2.ZERO, size), false)
		return
	var art: Texture2D = SKY
	var source := art.get_size()
	var crop := size / maxf(size.x / source.x, size.y / source.y)
	var origin := (source - crop) * Vector2(0.65, 0.12)
	draw_texture_rect_region(art, Rect2(Vector2.ZERO, size), Rect2(origin, crop))

class Stardust extends Control:
	var time: float = 0.0
	var elapsed: float = 0.0

	func _process(delta: float) -> void:
		elapsed += delta
		if elapsed >= 1.0 / 24.0:
			time += elapsed
			elapsed = 0.0
			queue_redraw()

	func _draw() -> void:
		for i in 36:
			var phase := i * 2.4
			var light := pow(0.5 + 0.5 * sin(time * 1.6 + phase), 4.0)
			var p := size * Vector2(fposmod(i * 0.618, 1.0), fposmod(i * 0.391, 1.0))
			p.y += 6.0 * sin(time * 0.42 + phase)
			var ink := Color(Palette.IVORY, light * 0.86)
			draw_circle(p, 1.6, ink)
			if i % 3 == 0:
				for axis in [Vector2.RIGHT, Vector2.UP]:
					var ray: Vector2 = axis * light * 6.0
					draw_line(p - ray, p + ray, ink, 1.0, true)
		var t := fposmod(time, 8.0)
		if t < 1.0:
			var head := Vector2(size.x * 0.72, 0) + Vector2(-310, 182) * t
			for i in 12:
				var a := head + Vector2(6,-3.52) * i
				draw_line(a, a + Vector2(6,-3.52), Color(Palette.LAVENDER, sin(t * PI) * (12-i)/16.0), 1.4, true)
