## Lotto di forme procedurali (SDF) disegnate in una sola draw call con un MultiMesh.
##
## Uso a ogni frame: begin(); add_*(...) per ogni forma, nell'ordine di disegno; commit().
## I dati vanno in un PackedFloat32Array preallocato (16 float per istanza: trasformazione 2D,
## colore, dati personalizzati) caricato con RenderingServer.multimesh_set_buffer: nessuna
## allocazione per frame e nessuna chiamata per singola istanza.
## Le forme sono descritte in src/gameplay/shaders/sdf_shapes.gdshader.
class_name SdfBatch
extends MultiMeshInstance2D

## DRUM: il colore NON è un colore ma le intensità delle 4 corsie (r = bordo sx, g = centro sx,
## b = centro dx, a = bordo dx). RECT: rettangolo pieno (pannelli che devono coprire le forme).
enum Shape { NOTE = 0, BODY = 1, RECEPTOR = 2, CIRCLE = 3, RING = 4, CAPSULE = 5, SWELL = 6, DIAMOND = 7, DRUM = 8, RECT = 9 }

const SHADER_PATH := "res://src/gameplay/shaders/sdf_shapes.gdshader"
## Margine per il bagliore attorno a ogni forma (pixel), uguale all'uniform glow_px dello shader.
const GLOW_PX := 16.0
const STRIDE := 16

var capacity: int = 0
var count: int = 0
## Forme scartate nel frame corrente perché il lotto era pieno.
var dropped: int = 0
var _buf := PackedFloat32Array()
var _mm_rid: RID

static var _shader: Shader = null
static var _mesh: ArrayMesh = null


func _init(p_capacity: int = 512) -> void:
	capacity = p_capacity
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_2D
	mm.use_colors = true
	mm.use_custom_data = true
	mm.mesh = unit_quad()
	mm.instance_count = capacity
	mm.visible_instance_count = 0
	multimesh = mm
	_mm_rid = mm.get_rid()
	_buf.resize(capacity * STRIDE)
	var mat := ShaderMaterial.new()
	mat.shader = shader()
	mat.set_shader_parameter("glow_px", GLOW_PX)
	mat.set_shader_parameter("drum_center_colour", Palette.ACCENT_DON)
	mat.set_shader_parameter("drum_rim_colour", Palette.ACCENT_KAT)
	mat.set_shader_parameter("drum_base_colour", Palette.SURFACE_CARD)
	material = mat


static func shader() -> Shader:
	if _shader == null:
		_shader = load(SHADER_PATH) as Shader
	return _shader


## Quadrato unitario centrato nell'origine con UV 0..1 (y verso il basso come nel 2D).
static func unit_quad() -> ArrayMesh:
	if _mesh != null:
		return _mesh
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = PackedVector2Array([Vector2(-0.5, -0.5), Vector2(0.5, -0.5), Vector2(0.5, 0.5), Vector2(-0.5, 0.5)])
	arrays[Mesh.ARRAY_TEX_UV] = PackedVector2Array([Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)])
	arrays[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2, 0, 2, 3])
	_mesh = ArrayMesh.new()
	_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return _mesh


func begin() -> void:
	count = 0
	dropped = 0


## Tempo delle animazioni dello shader (secondi): dal tempo della canzone, non dall'orologio.
func set_anim_time(seconds: float) -> void:
	(material as ShaderMaterial).set_shader_parameter(&"anim_time", seconds)


## Forma centrata in centre, mezza dimensione half (pixel), colore e bagliore 0..1.
func add(shape: int, centre: Vector2, half: Vector2, colour: Color, glow: float = 0.0) -> void:
	if count >= capacity:
		dropped += 1
		return
	var o: int = count * STRIDE
	var qw: float = half.x * 2.0 + GLOW_PX * 2.0
	var qh: float = half.y * 2.0 + GLOW_PX * 2.0
	# trasformazione 2D: righe (x.x, y.x, -, origin.x) e (x.y, y.y, -, origin.y)
	_buf[o] = qw
	_buf[o + 1] = 0.0
	_buf[o + 2] = 0.0
	_buf[o + 3] = centre.x
	_buf[o + 4] = 0.0
	_buf[o + 5] = qh
	_buf[o + 6] = 0.0
	_buf[o + 7] = centre.y
	_buf[o + 8] = colour.r
	_buf[o + 9] = colour.g
	_buf[o + 10] = colour.b
	_buf[o + 11] = colour.a
	_buf[o + 12] = float(shape)
	_buf[o + 13] = glow
	_buf[o + 14] = half.x
	_buf[o + 15] = half.y
	count += 1


## Comodità: forma dentro un rettangolo.
func add_rect(shape: int, r: Rect2, colour: Color, glow: float = 0.0) -> void:
	add(shape, r.get_center(), r.size * 0.5, colour, glow)


## Carica le istanze del frame sulla GPU (una sola chiamata).
func commit() -> void:
	if count > 0:
		RenderingServer.multimesh_set_buffer(_mm_rid, _buf)
	multimesh.visible_instance_count = count
	# Frame pieno: si cresce per i frame successivi (potenze di due, quindi poche volte per
	# partita e mai per nota). Le forme scartate mancano solo in questo frame.
	if dropped > 0:
		_grow(count + dropped)


func _grow(needed: int) -> void:
	var new_capacity: int = maxi(1, capacity)
	while new_capacity < needed:
		new_capacity *= 2
	capacity = new_capacity
	_buf.resize(capacity * STRIDE)
	multimesh.instance_count = capacity
	# Cambiare instance_count svuota il MultiMesh: si ricarica subito il frame appena disegnato.
	RenderingServer.multimesh_set_buffer(_mm_rid, _buf)
	multimesh.visible_instance_count = count


## Valore del buffer (per i test): campo f dell'istanza i.
func buffer_value(i: int, f: int) -> float:
	return _buf[i * STRIDE + f]
