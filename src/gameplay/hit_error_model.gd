## Dati della barra degli errori (logica pura): ultimi N scarti in un buffer circolare fisso
## (nessuna allocazione durante la partita) e media mobile esponenziale (EWMA) degli scarti.
## Scarti in ms reali (HitEvent.offset_ms, già divisi per il rate): negativi = in anticipo.
class_name HitErrorModel
extends RefCounted

const CAPACITY := 48

## Peso del nuovo scarto nella media mobile: 0,1 = media "lenta" e stabile.
var ewma_weight: float = 0.1
## Media mobile attuale (valida se has_mean).
var mean_ms: float = 0.0
var has_mean: bool = false

var _offset := PackedFloat32Array()
var _judgement := PackedInt32Array()
var _usec := PackedInt64Array()
var _next: int = 0
var _count: int = 0


func _init() -> void:
	_offset.resize(CAPACITY)
	_judgement.resize(CAPACITY)
	_usec.resize(CAPACITY)


## Eventi da mostrare sulla barra: giudizi base con scarto, escluse le code delle note lunghe
## (il rilascio ha finestre 1,5× più larghe di quelle disegnate sulla barra e chi rilascia
## tardi sposterebbe la media come se toccasse tardi).
static func accepts(e: HitEvent) -> bool:
	return e != null and e.has_offset() and Judgement.is_basic(e.judgement) and not e.is_tail


func add(offset_ms: float, judgement: int, now_usec: int) -> void:
	if is_nan(offset_ms):
		return
	_offset[_next] = offset_ms
	_judgement[_next] = judgement
	_usec[_next] = now_usec
	_next = (_next + 1) % CAPACITY
	_count = mini(_count + 1, CAPACITY)
	if has_mean:
		mean_ms += (offset_ms - mean_ms) * ewma_weight
	else:
		mean_ms = offset_ms
		has_mean = true


func clear() -> void:
	_next = 0
	_count = 0
	mean_ms = 0.0
	has_mean = false


func count() -> int:
	return _count


## i = 0 è il più vecchio ancora nel buffer, count()-1 il più recente.
func offset_at(i: int) -> float:
	return _offset[_slot(i)]


func judgement_at(i: int) -> int:
	return _judgement[_slot(i)]


func usec_at(i: int) -> int:
	return _usec[_slot(i)]


func _slot(i: int) -> int:
	return (_next - _count + i + CAPACITY * 2) % CAPACITY
