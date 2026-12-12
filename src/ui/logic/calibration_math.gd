## Calcoli del Wizard di Calibrazione (logica pura, testata).
##
## Procedura (docs/SPEC.md): il metronomo batte ogni 0,5 s, il giocatore tocca ~16 volte,
## si scartano i primi 4 tocchi (assestamento) e si usa la MEDIANA degli errori, che a
## differenza della media non si fa trascinare da un singolo tocco sbagliato.
##
## Segni (coerenti con PlaySettings: offset positivo = giudizi/note più tardi):
## - errore = istante del tocco − istante del battito (positivo = tocco in ritardo).
## - offset audio = mediana degli errori della fase audio: se tocchi sempre 30 ms dopo il
##   click, i giudizi si spostano 30 ms più tardi e i tuoi tocchi diventano "in tempo".
## - offset visivo = −mediana degli errori della fase visiva: il disegno delle note deriva
##   dall'orologio già corretto per l'audio, quindi se reagisci agli impulsi 20 ms in ritardo
##   le note vanno mostrate 20 ms PRIMA (offset visivo −20).
class_name CalibrationMath
extends RefCounted

const BEAT_INTERVAL_MS := 500.0
const TARGET_TAPS := 16
const DISCARD := 4
## Un tocco più lontano di così dal battito più vicino non è un tentativo valido.
const MAX_ERROR_MS := 240.0


## Errore di un tocco rispetto al battito più vicino (ms, positivo = in ritardo).
## `beats_ms` sono gli istanti dei battiti (ordinati); se è vuoto restituisce NAN.
static func nearest_error(tap_ms: float, beats_ms: PackedFloat64Array) -> float:
	if beats_ms.is_empty():
		return NAN
	var best: float = INF
	for b in beats_ms:
		var e: float = tap_ms - b
		if absf(e) < absf(best):
			best = e
	return best


static func median(values: PackedFloat64Array) -> float:
	if values.is_empty():
		return 0.0
	var v: PackedFloat64Array = values.duplicate()
	v.sort()
	var n: int = v.size()
	if n % 2 == 1:
		return v[n / 2]
	return (v[n / 2 - 1] + v[n / 2]) * 0.5


static func mean(values: PackedFloat64Array) -> float:
	if values.is_empty():
		return 0.0
	var s: float = 0.0
	for x in values:
		s += x
	return s / values.size()


## Deviazione standard (della popolazione) in ms: quanto sono sparsi i tocchi.
static func stdev(values: PackedFloat64Array) -> float:
	if values.size() < 2:
		return 0.0
	var m: float = mean(values)
	var acc: float = 0.0
	for x in values:
		acc += (x - m) * (x - m)
	return sqrt(acc / values.size())


## Analizza gli errori raccolti in ordine di tempo. Scarta i primi `discard` e quelli
## fuori da MAX_ERROR_MS. Restituisce:
## { "used": PackedFloat64Array, "median": float, "mean": float, "stdev": float,
##   "count": int (errori usati), "valid": bool (almeno 4 errori usabili) }.
static func analyze(errors_ms: PackedFloat64Array, discard: int = DISCARD) -> Dictionary:
	var used := PackedFloat64Array()
	for i in errors_ms.size():
		if i < discard:
			continue
		var e: float = errors_ms[i]
		if is_nan(e) or absf(e) > MAX_ERROR_MS:
			continue
		used.append(e)
	return {
		"used": used,
		"median": median(used),
		"mean": mean(used),
		"stdev": stdev(used),
		"count": used.size(),
		"valid": used.size() >= 4,
	}


## Scarto medio e Unstable Rate dei soli TOCCHI di una partita (schermata Risultati):
## esclusi MISS/tick senza scarto e le code delle note lunghe, il cui rilascio (spesso
## volutamente tardivo, con finestre 1,5×) falserebbe l'offset suggerito.
## { "mean": float, "ur": float, "count": int }; mean e ur = 0 se non ci sono tocchi.
static func press_offset_stats(events: Array[HitEvent]) -> Dictionary:
	var v := PackedFloat64Array()
	for e in events:
		if e.has_offset() and Judgement.is_basic(e.judgement) and not e.is_tail:
			v.append(e.offset_ms)
	return {"mean": mean(v), "ur": stdev(v) * 10.0, "count": v.size()}


## "Applica lo scarto medio" dei Risultati: nuovo offset della mappa in ms di BRANO.
## Lo scarto medio degli HitEvent è in ms REALI (già diviso per il rate); a rate r vale r volte
## tanto in tempo di brano (OffsetConfig.map_offset_after_mean). Scarto positivo = tocchi in
## ritardo = offset della mappa più alto (giudizi più tardi, convenzione unica del progetto).
static func map_offset_after_results(current_map_ms: float, events: Array[HitEvent], rate: float) -> float:
	var stats: Dictionary = press_offset_stats(events)
	if int(stats["count"]) == 0:
		return current_map_ms
	return OffsetConfig.map_offset_after_mean(current_map_ms, float(stats["mean"]), rate)


## Offset audio da salvare (Settings.audio_offset_ms), arrotondato al ms.
static func audio_offset_from(analysis: Dictionary) -> float:
	return roundf(float(analysis.get("median", 0.0)))


## Offset visivo da salvare (Settings.visual_offset_ms): vedi il commento in testa al file.
static func visual_offset_from(analysis: Dictionary) -> float:
	return -roundf(float(analysis.get("median", 0.0)))
