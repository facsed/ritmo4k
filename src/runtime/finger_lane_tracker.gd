## Mappa "dito -> corsia" del TouchInputRouter (logica pura, testabile senza eventi veri).
## Ogni dito (finger_index del tocco, oppure un tasto della tastiera trattato come dito
## virtuale) ricorda la corsia che ha premuto: il rilascio va sempre alla STESSA corsia,
## anche se nel frattempo il dito si è spostato. Così una nota lunga si chiude solo quando
## si alza il dito che l'ha iniziata.
##
## Le funzioni restituiscono gli eventi da emettere come Vector2i(corsia, 1 = premuta / 0 = rilasciata).
class_name FingerLaneTracker
extends RefCounted

## Dito virtuale dei tasti: KEY_FINGER_BASE + corsia.
const KEY_FINGER_BASE := 100000

## true (4K): una corsia resta premuta finché almeno un dito la tiene; un secondo dito sulla
## stessa corsia non genera una nuova pressione. false (Tamburo): ogni tocco è un colpo.
var count_based: bool = true
## true: trascinando il dito su un'altra corsia si rilascia la vecchia e si preme la nuova (4K).
var slide_switches_lanes: bool = true

var _finger_lane: Dictionary = {}       # dito (int) -> corsia (int)
var _lane_count: PackedInt32Array = PackedInt32Array()


func _init(lanes: int = 4, p_count_based: bool = true, p_slide: bool = true) -> void:
	_lane_count.resize(lanes)
	_lane_count.fill(0)
	count_based = p_count_based
	slide_switches_lanes = p_slide


func lane_count() -> int:
	return _lane_count.size()


## Il dito tocca lo schermo sulla corsia lane (-1 = fuori dalle zone: ignorato).
func touch_down(finger: int, lane: int) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	if _finger_lane.has(finger):
		out.append_array(touch_up(finger))  # evento di rilascio perso: lo ricostruiamo
	if lane < 0 or lane >= _lane_count.size():
		return out
	_finger_lane[finger] = lane
	_lane_count[lane] += 1
	if not count_based or _lane_count[lane] == 1:
		out.append(Vector2i(lane, 1))
	return out


## Il dito si alza: rilascia la corsia che aveva premuto.
func touch_up(finger: int) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	if not _finger_lane.has(finger):
		return out
	var lane: int = _finger_lane[finger]
	_finger_lane.erase(finger)
	_lane_count[lane] = maxi(0, _lane_count[lane] - 1)
	if _lane_count[lane] == 0:
		out.append(Vector2i(lane, 0))
	return out


## Il dito scivola sopra la corsia lane. Fuori dalle zone (-1) resta sulla corsia di prima
## (un dito che "deriva" un po' non deve interrompere una nota lunga).
func touch_move(finger: int, lane: int) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	if not slide_switches_lanes or not _finger_lane.has(finger):
		return out
	if lane < 0 or lane >= _lane_count.size() or lane == int(_finger_lane[finger]):
		return out
	out.append_array(touch_up(finger))
	out.append_array(touch_down(finger, lane))
	return out


## Tasti della tastiera: un dito virtuale per corsia (le ripetizioni automatiche sono ignorate).
func key_down(lane: int) -> Array[Vector2i]:
	if _finger_lane.has(KEY_FINGER_BASE + lane):
		var none: Array[Vector2i] = []
		return none
	return touch_down(KEY_FINGER_BASE + lane, lane)


func key_up(lane: int) -> Array[Vector2i]:
	return touch_up(KEY_FINGER_BASE + lane)


func is_lane_down(lane: int) -> bool:
	return lane >= 0 and lane < _lane_count.size() and _lane_count[lane] > 0


func finger_lane(finger: int) -> int:
	return int(_finger_lane.get(finger, -1))


## Alza tutte le dita (pausa, perdita del focus). Restituisce i rilasci da emettere.
func release_all() -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for l in _lane_count.size():
		if _lane_count[l] > 0:
			out.append(Vector2i(l, 0))
	_lane_count.fill(0)
	_finger_lane.clear()
	return out
