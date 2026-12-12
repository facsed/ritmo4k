## Battuta e Kiai della mappa nel tempo, precalcolati (logica pura, nessuna scansione dei timing
## point a ogni frame). Usato dal gameplay per i parametri globali degli shader (beat_pulse,
## kiai_amount) e dal Tamburo per il bagliore della corsia e l'overlay animato delle note.
class_name BeatTracker
extends RefCounted

## Durata della "scossa" sul battito: beat_pulse va da 1 a 0 in questa frazione di battuta.
const PULSE_FRACTION := 0.6

var _red_t := PackedFloat64Array()
var _red_len := PackedFloat64Array()
## Cambi di stato del Kiai (tempo): dentro un tratto Kiai se il numero di cambi <= t è dispari.
var _kiai := PackedFloat64Array()


static func from_beatmap(b: BeatmapData) -> BeatTracker:
	var bt := BeatTracker.new()
	if b == null:
		return bt
	var in_kiai: bool = false
	for tp in b.timing_points:
		if tp.uninherited and tp.beat_length > 0.0:
			bt._red_t.append(tp.time_ms)
			bt._red_len.append(tp.beat_length)
		if tp.kiai != in_kiai:
			bt._kiai.append(tp.time_ms)
			in_kiai = tp.kiai
	if in_kiai:
		bt._kiai.append(INF)
	return bt


func is_kiai(t: float) -> bool:
	if _kiai.is_empty():
		return false
	return _kiai.bsearch(t, false) % 2 == 1


## Durata della battuta (ms) al tempo t (500 se la mappa non ha punti rossi).
func beat_ms(t: float) -> float:
	var i: int = _red_index(t)
	return maxf(1.0, _red_len[i]) if i >= 0 else 500.0


## Tempo trascorso (ms) dall'ultimo punto rosso, negativo prima del primo.
func time_since_red(t: float) -> float:
	var i: int = _red_index(t)
	return t - _red_t[i] if i >= 0 else t


## Frazione 0..1 della battuta corrente.
func beat_fraction(t: float) -> float:
	var bl: float = beat_ms(t)
	return fposmod(time_since_red(t), bl) / bl


## Impulso sul battito: 1 esattamente sul battito, scende a 0 (curva quadratica) entro PULSE_FRACTION.
func pulse(t: float) -> float:
	var f: float = beat_fraction(t)
	if f >= PULSE_FRACTION:
		return 0.0
	var x: float = 1.0 - f / PULSE_FRACTION
	return x * x


func _red_index(t: float) -> int:
	if _red_t.is_empty():
		return -1
	return clampi(_red_t.bsearch(t, false) - 1, 0, _red_t.size() - 1)
