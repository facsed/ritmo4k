## Cache LRU ("usata meno di recente") a capacità fissa, logica pura e testata.
## Il Song Select la usa per tenere in memoria solo le ultime N mappe (BeatmapData + audio):
## scorrendo velocemente la lista non si accumulano stream audio (niente memory leak) e
## tornando su una mappa appena vista l'anteprima riparte subito (niente sfarfallio).
class_name LruCache
extends RefCounted

var capacity: int = 15
var _values: Dictionary = {}
## Chiavi dalla meno recente (indice 0) alla più recente (ultima).
var _order: Array = []


func _init(p_capacity: int = 15) -> void:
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
func put(key: Variant, value: Variant) -> Array:
	_values[key] = value
	_touch(key)
	var evicted: Array = []
	while _order.size() > capacity:
		var old: Variant = _order.pop_front()
		_values.erase(old)
		evicted.append(old)
	return evicted


func erase(key: Variant) -> void:
	_values.erase(key)
	_order.erase(key)


func clear() -> void:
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
