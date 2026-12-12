## Andamento di punteggio e accuratezza di una partita salvata nel tempo della mappa, ricostruito
## dagli eventi del replay. Serve alla classifica "live": a ogni istante t della nostra partita si
## confronta il nostro punteggio con quello che il record aveva ALLO STESSO t.
##
## Un campione per evento (funzione a gradini: il punteggio cambia solo quando arriva un giudizio),
## in tre PackedInt32Array: ~2.000 eventi = 24 KB. La lettura avanza un cursore intero: O(1)
## ammortizzato, nessuna allocazione (si chiama a ogni aggiornamento della classifica).
class_name ScoreTimeline
extends RefCounted

## Tempo (ms di mappa) di ogni campione, crescente.
var times_ms := PackedInt32Array()
## Punteggio DOPO il giudizio di quel tempo.
var scores := PackedInt32Array()
## Accuratezza × 10000 (98,40% = 9840) dopo quel giudizio.
var acc_x10000 := PackedInt32Array()

var _cursor: int = -1
var _last_t: float = -INF


## Ricostruisce l'andamento passando gli eventi (ordinati per tempo) a un ScoreProcessor nuovo
## con le impostazioni di quella partita. Il punteggio ricostruito può scostarsi da quello salvato
## (moltiplicatori, versioni diverse): si scala in modo che l'ultimo campione sia final_score.
static func from_events(events: Array[HitEvent], beatmap: BeatmapData, settings: PlaySettings,
		judgeable: int, final_score: int) -> ScoreTimeline:
	var tl := ScoreTimeline.new()
	if events.is_empty() or beatmap == null:
		return tl
	var sorted: Array[HitEvent] = events.duplicate()
	sorted.sort_custom(func(a: HitEvent, b: HitEvent) -> bool: return a.time_ms < b.time_ms)
	var sp: ScoreProcessor = ScoreProcessor.create(beatmap, settings, maxi(1, judgeable))
	var n: int = sorted.size()
	tl.times_ms.resize(n)
	tl.scores.resize(n)
	tl.acc_x10000.resize(n)
	for i in n:
		sp.apply(sorted[i])
		tl.times_ms[i] = int(round(sorted[i].time_ms))
		tl.scores[i] = sp.score
		tl.acc_x10000[i] = int(round(clampf(sp.accuracy(), 0.0, 1.0) * 10000.0))
	var rebuilt: int = tl.scores[n - 1]
	if rebuilt > 0 and final_score > 0 and rebuilt != final_score:
		var k: float = float(final_score) / float(rebuilt)
		for i in n:
			tl.scores[i] = int(round(tl.scores[i] * k))
	return tl


## Costruzione diretta (test, dati già campionati).
static func from_samples(times: PackedInt32Array, p_scores: PackedInt32Array, accs: PackedInt32Array) -> ScoreTimeline:
	var tl := ScoreTimeline.new()
	tl.times_ms = times
	tl.scores = p_scores
	tl.acc_x10000 = accs
	return tl


func is_empty() -> bool:
	return times_ms.is_empty()


func size() -> int:
	return times_ms.size()


## Indice dell'ultimo campione con tempo <= t (-1 = nessun giudizio ancora). Il cursore avanza
## con il tempo; se t torna indietro (pratica, seek) riparte con una ricerca binaria.
func index_at(t_ms: float) -> int:
	var n: int = times_ms.size()
	if n == 0:
		return -1
	if t_ms < _last_t:
		_cursor = times_ms.bsearch(int(floor(t_ms)), false) - 1
	while _cursor + 1 < n and float(times_ms[_cursor + 1]) <= t_ms:
		_cursor += 1
	_last_t = t_ms
	return _cursor


func score_at(t_ms: float) -> int:
	var i: int = index_at(t_ms)
	return 0 if i < 0 else scores[i]


## Accuratezza 0..1 al tempo t (1,0 prima del primo giudizio, come l'HUD).
func accuracy_at(t_ms: float) -> float:
	var i: int = index_at(t_ms)
	return 1.0 if i < 0 else acc_x10000[i] / 10000.0


## Dopo un salto all'indietro (pratica) il cursore riparte da capo.
func reset_cursor() -> void:
	_cursor = -1
	_last_t = -INF
