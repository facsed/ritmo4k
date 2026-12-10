## Un oggetto da colpire, per entrambe le modalità (4K e Tamburo).
## CONTRATTO CONGELATO: lo modifica solo l'Orchestrator (vedi docs/CONTRATTI.md).
class_name HitObjectData
extends RefCounted

enum Kind {
	NOTE,       ## 4K: nota singola
	HOLD,       ## 4K: nota lunga (end_time_ms valido)
	TAIKO_HIT,  ## Tamburo: colpo singolo (centro o bordo, piccolo o grande)
	DRUMROLL,   ## Tamburo: rullo (end_time_ms + ticks_ms)
	SWELL,      ## Tamburo: "girandola" da colpire N volte (end_time_ms + required_hits)
}

## Posizione nella lista BeatmapData.hit_objects (assegnata dal parser dopo l'ordinamento).
var index: int = -1
var kind: Kind = Kind.NOTE
## Istante dell'oggetto in ms dall'inizio dell'audio (rate 1.0).
var time_ms: int = 0
## Fine per HOLD / DRUMROLL / SWELL, altrimenti -1.
var end_time_ms: int = -1
## 4K: colonna 0..key_count-1. Tamburo: -1.
var column: int = -1

## Tamburo: true = bordo (blu), false = centro (rosso). Derivato da hitSound (bit 2 clap / bit 3 whistle).
var is_kat: bool = false
## Tamburo: nota grande (finisher). Derivato da hitSound bit 2 (finish).
var is_big: bool = false
## Tamburo DRUMROLL: istanti dei tick (ms).
var ticks_ms: PackedInt32Array = PackedInt32Array()
## Tamburo SWELL: colpi alternati richiesti.
var required_hits: int = 0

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
	o.is_kat = is_kat
	o.is_big = is_big
	o.ticks_ms = ticks_ms.duplicate()
	o.required_hits = required_hits
	o.hitsound = hitsound
	return o


func _to_string() -> String:
	return "HitObject(%s t=%d end=%d col=%d kat=%s big=%s)" % [
		Kind.keys()[kind], time_ms, end_time_ms, column, is_kat, is_big]
