## Un lavoro attivo, un solo successore sostituibile. Solo il thread UI
## manipola la coda. Ogni job è autonomo e non cattura la schermata.
extends RefCounted

var active: Variant
var pending: Variant
var generation := 0
var _running_generation := -1


func invalidate() -> void:
	generation += 1
	pending = null


func submit(job: RefCounted) -> void:
	invalidate()
	pending = job
	_start_next()


func _start_next() -> void:
	if active == null and pending != null:
		active = pending
		pending = null
		_running_generation = generation
		active.start()


func poll() -> Variant:
	if active == null or not active.is_done():
		return null
	var completed: Variant = active
	completed.collect()
	active = null
	var accepted := _running_generation == generation
	_start_next()
	return completed if accepted else null


func detach() -> RefCounted:
	invalidate()
	var unfinished: RefCounted = active
	active = null
	return unfinished
