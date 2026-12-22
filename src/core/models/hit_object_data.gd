## Un oggetto da colpire (nota singola o nota lunga).
## CONTRATTO CONGELATO: lo modifica solo l'Orchestrator (vedi docs/CONTRATTI.md).
class_name HitObjectData
extends RefCounted

enum Kind {
	NOTE,  ## nota singola
	HOLD,  ## nota lunga (end_time_ms valido)
}

## Posizione nella lista BeatmapData.hit_objects (assegnata dal parser dopo l'ordinamento).
var index: int = -1
var kind: Kind = Kind.NOTE
## Istante dell'oggetto in ms dall'inizio dell'audio (rate 1.0).
var time_ms: int = 0
## Fine per HOLD, altrimenti -1.
var end_time_ms: int = -1
## Colonna 0..key_count-1.
var column: int = -1

## Campo hitSound grezzo dal file (per gli hitsound).
var hitsound: int = 0


func is_long() -> bool:
	return end_time_ms >= 0


func duration_ms() -> int:
	return maxi(0, end_time_ms - time_ms) if end_time_ms >= 0 else 0


## Copia indipendente (usata dalle mod che trasformano la mappa).
func duplicate_object() -> HitObjectData:
	var o := HitObjectData.new()
	o.index = index
	o.kind = kind
	o.time_ms = time_ms
	o.end_time_ms = end_time_ms
	o.column = column
	o.hitsound = hitsound
	return o


func _to_string() -> String:
	return "HitObject(%s t=%d end=%d col=%d)" % [
		Kind.keys()[kind], time_ms, end_time_ms, column]
