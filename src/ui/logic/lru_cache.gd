## Cache LRU ("usata meno di recente") a capacità fissa, logica pura e testata.
## Il Song Select la usa per tenere in memoria solo le ultime N mappe (BeatmapData + audio):
## scorrendo velocemente la lista non si accumulano stream audio (niente memory leak) e
## tornando su una mappa appena vista l'anteprima riparte subito (niente sfarfallio).
class_name LruCache
extends RefCounted

var capacity: int = 15
## Budget stimato delle voci inattive. Una singola voce attiva può superarlo.
var max_bytes: int
var bytes_used := 0
var _costs: Dictionary = {}
var _values: Dictionary = {}
## Chiavi dalla meno recente (indice 0) alla più recente (ultima).
var _order: Array = []


func _init(p_capacity: int = 15, budget: int = 0) -> void:
	max_bytes = maxi(0, budget)
	capacity = maxi(1, p_capacity)


func has(key: Variant) -> bool:
	return _values.has(key)


## Valore per la chiave (e la segna come usata ora). `fallback` se assente.
func get_value(key: Variant, fallback: Variant = null) -> Variant:
	if not _values.has(key):
		return fallback
	_touch(key)
	return _values[key]


## Inserisce o aggiorna. Restituisce le chiavi scartate per fare spazio (vuoto se nessuna),
## così chi chiama può liberare risorse collegate.
func put(key: Variant, value: Variant, cost: int = 0) -> Array:
	bytes_used -= int(_costs.get(key, 0))
	_costs[key] = maxi(0, cost)
	bytes_used += int(_costs[key])
	_values[key] = value
	_touch(key)
	var evicted: Array = []
	while _order.size() > capacity or (_order.size() > 1 and max_bytes > 0 and bytes_used > max_bytes):
		var old: Variant = _order.front()
		erase(old)
		evicted.append(old)
	return evicted


func erase(key: Variant) -> void:
	bytes_used -= int(_costs.get(key, 0))
	_costs.erase(key)
	_values.erase(key)
	_order.erase(key)


func clear() -> void:
	bytes_used = 0
	_costs.clear()
	_values.clear()
	_order.clear()


func size() -> int:
	return _order.size()


## Chiavi dalla meno recente alla più recente.
func keys() -> Array:
	return _order.duplicate()


func _touch(key: Variant) -> void:
	_order.erase(key)
	_order.append(key)
