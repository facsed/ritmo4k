## Particelle leggere per i colpi: pool CPU a capacità fissa (logica pura, testabile).
##
## Perché non GPUParticles2D: per poche decine di scintille per colpo un array preallocato
## aggiornato in GDScript costa meno di un nodo particellare per colonna, è deterministico
## (seed fisso: stesso risultato nei test) e si disegna nello stesso batch additivo degli altri
## effetti (una texture morbida condivisa). Nessuna allocazione dopo la creazione: le particelle
## nuove sovrascrivono le più vecchie (buffer circolare).
class_name ParticlePool
extends RefCounted

var capacity: int = 0
var px := PackedFloat32Array()
var py := PackedFloat32Array()
var vx := PackedFloat32Array()
var vy := PackedFloat32Array()
## Età e durata in ms (age >= life = morta).
var age := PackedFloat32Array()
var life := PackedFloat32Array()
var size := PackedFloat32Array()
var colour := PackedColorArray()
## Accelerazione (px/s²) e smorzamento della velocità (frazione persa al secondo).
var gravity: Vector2 = Vector2.ZERO
var drag: float = 2.5
var _next: int = 0
var _alive: int = 0
var _rng := RandomNumberGenerator.new()


func _init(p_capacity: int = 128, seed_value: int = 1234) -> void:
	capacity = maxi(1, p_capacity)
	# (un ciclo su [px, py, ...] ridimensionerebbe delle COPIE: gli array "packed" si copiano in scrittura)
	px.resize(capacity)
	py.resize(capacity)
	vx.resize(capacity)
	vy.resize(capacity)
	age.resize(capacity)
	life.resize(capacity)
	size.resize(capacity)
	colour.resize(capacity)
	age.fill(1.0)
	life.fill(0.0)
	_rng.seed = seed_value


## Emette n particelle da origin, a ventaglio attorno a direction (radianti) con apertura spread.
func emit(n: int, origin: Vector2, direction: float, spread: float, speed: float, p_life_ms: float,
		p_size: float, c: Color) -> void:
	for k in n:
		var i: int = _next
		_next = (_next + 1) % capacity
		var a: float = direction + (_rng.randf() - 0.5) * spread
		var s: float = speed * (0.45 + 0.55 * _rng.randf())
		px[i] = origin.x
		py[i] = origin.y
		vx[i] = cos(a) * s
		vy[i] = sin(a) * s
		age[i] = 0.0
		life[i] = p_life_ms * (0.6 + 0.4 * _rng.randf())
		size[i] = p_size * (0.6 + 0.4 * _rng.randf())
		colour[i] = c
	_alive = capacity  # ricalcolato al prossimo update


## Avanza di dt_ms. Restituisce quante particelle sono ancora vive.
func update(dt_ms: float) -> int:
	if _alive == 0:
		return 0
	var dt: float = clampf(dt_ms, 0.0, 100.0) / 1000.0
	var damp: float = maxf(0.0, 1.0 - drag * dt)
	var n: int = 0
	for i in capacity:
		if age[i] >= life[i]:
			continue
		age[i] += dt_ms
		vx[i] = (vx[i] + gravity.x * dt) * damp
		vy[i] = (vy[i] + gravity.y * dt) * damp
		px[i] += vx[i] * dt
		py[i] += vy[i] * dt
		if age[i] < life[i]:
			n += 1
	_alive = n
	return n


func alive_count() -> int:
	return _alive


func is_alive(i: int) -> bool:
	return age[i] < life[i]


## 1 appena nata, 0 alla fine della vita.
func strength(i: int) -> float:
	return clampf(1.0 - age[i] / maxf(1.0, life[i]), 0.0, 1.0)


func clear() -> void:
	age.fill(1.0)
	life.fill(0.0)
	_alive = 0
