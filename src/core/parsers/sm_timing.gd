## Conversione battito -> tempo per i file .sm / .ssc (BPM, stop, delay, warp).
##
## Modello (tutti i tempi in SECONDI dal battito 0; l'offset del file si applica fuori di qui):
## - BPM: il tempo avanza di 60/bpm secondi per battito.
## - DELAY a un battito B: la nota su B si giudica DOPO il delay (il tempo di B lo include).
## - STOP a un battito B: il tempo si ferma DOPO la nota su B (il tempo di B non lo include,
##   quello dei battiti successivi sì).
## - WARP (B, L): da B a B+L il tempo non avanza; gli oggetti in [B, B+L) non sono giudicabili.
## - Sullo stesso battito l'ordine è: delay, nota, stop, warp.
## - BPM negativi e STOP negativi (vecchi .sm) fanno "tornare indietro" il tempo: si convertono
##   in un warp equivalente, cioè i battiti che andrebbero prima del punto già raggiunto sono
##   saltati e il tempo riprende da dove era (si somma l'effetto di stop e warp sulla stessa riga).
##
## Tutti gli elenchi di ingresso sono Array di PackedFloat64Array [battito, valore].
class_name SmTiming
extends RefCounted

const EPS := 1e-6
const FAR_BEATS := 1.0e9

var _beats: PackedFloat64Array = PackedFloat64Array()
var _t_judge: PackedFloat64Array = PackedFloat64Array()
var _t_depart: PackedFloat64Array = PackedFloat64Array()
var _bpm: PackedFloat64Array = PackedFloat64Array()
## Battito da cui il tempo riprende ad avanzare dopo il punto k (>= battito del punto: warp).
var _resume: PackedFloat64Array = PackedFloat64Array()
## BPM positivi normalizzati [battito, bpm] (per i punti rossi del modello).
var bpm_changes: Array = []
## Warp risultanti [battito, lunghezza] (dichiarati + ricavati da BPM/stop negativi).
var warps: Array = []


static func build(bpms: Array, stops: Array, delays: Array, declared_warps: Array) -> SmTiming:
	var t := SmTiming.new()
	var sorted_bpms: Array = _sorted(bpms)
	var pos: Array = []
	var neg_runs: Array = []  # [inizio, fine, secondi_da_recuperare]
	var in_run: bool = false
	var run_start: float = 0.0
	var run_deficit: float = 0.0
	for k in sorted_bpms.size():
		var e: PackedFloat64Array = sorted_bpms[k]
		var beat: float = e[0]
		var bpm: float = e[1]
		if bpm > 0.0:
			if in_run:
				neg_runs.append([run_start, beat, run_deficit])
				in_run = false
			pos.append(PackedFloat64Array([beat, bpm]))
		elif bpm < 0.0:
			if not in_run:
				in_run = true
				run_start = beat
				run_deficit = 0.0
			if k + 1 < sorted_bpms.size():
				run_deficit += (float((sorted_bpms[k + 1] as PackedFloat64Array)[0]) - beat) * 60.0 / -bpm
		# bpm == 0 si ignora
	if in_run:
		neg_runs.append([run_start, INF, 0.0])
	if pos.is_empty():
		pos.append(PackedFloat64Array([0.0, 120.0]))
	elif float((pos[0] as PackedFloat64Array)[0]) > 0.0:
		pos.push_front(PackedFloat64Array([0.0, (pos[0] as PackedFloat64Array)[1]]))
	elif float((pos[0] as PackedFloat64Array)[0]) < 0.0:
		pos[0] = PackedFloat64Array([0.0, (pos[0] as PackedFloat64Array)[1]])
	t.bpm_changes = pos

	var all_warps: Array = []
	for w in declared_warps:
		if float((w as PackedFloat64Array)[1]) > 0.0:
			all_warps.append(w)
	for r: Array in neg_runs:
		var end_beat: float = float(r[1])
		var len_beats: float = FAR_BEATS if end_beat == INF else _walk(pos, end_beat, float(r[2])) - float(r[0])
		all_warps.append(PackedFloat64Array([float(r[0]), len_beats]))

	# stop e delay sullo stesso battito si sommano; uno stop totale negativo diventa un warp
	var stop_sum: Dictionary = {}
	for s in stops:
		stop_sum[snappedf((s as PackedFloat64Array)[0], EPS)] = float(stop_sum.get(snappedf((s as PackedFloat64Array)[0], EPS), 0.0)) + float((s as PackedFloat64Array)[1])
	var pos_stops: Dictionary = {}
	for b: float in stop_sum:
		var v: float = stop_sum[b]
		if v > 0.0:
			pos_stops[b] = v
		elif v < 0.0:
			all_warps.append(PackedFloat64Array([b, _walk(pos, b, -v) - b]))
	var delay_sum: Dictionary = {}
	for d in delays:
		var key: float = snappedf((d as PackedFloat64Array)[0], EPS)
		delay_sum[key] = float(delay_sum.get(key, 0.0)) + float((d as PackedFloat64Array)[1])
	var warp_len: Dictionary = {}
	for w in all_warps:
		var wk: float = snappedf(maxf(0.0, (w as PackedFloat64Array)[0]), EPS)
		warp_len[wk] = maxf(float(warp_len.get(wk, 0.0)), (w as PackedFloat64Array)[1])
	t.warps = []
	for wk: float in warp_len:
		t.warps.append(PackedFloat64Array([wk, warp_len[wk]]))

	# punti di rottura ordinati
	var keys: Dictionary = {0.0: true}
	for p in pos:
		keys[snappedf((p as PackedFloat64Array)[0], EPS)] = true
	for b: float in pos_stops:
		keys[b] = true
	for b: float in delay_sum:
		if float(delay_sum[b]) > 0.0:
			keys[maxf(0.0, b)] = true
	for b: float in warp_len:
		keys[b] = true
	var beats: Array = keys.keys()
	beats.sort()

	var time: float = 0.0
	var prev_beat: float = 0.0
	var prev_bpm: float = float((pos[0] as PackedFloat64Array)[1])
	var warp_until: float = 0.0
	var pi: int = 0
	for beat: float in beats:
		var from_b: float = maxf(prev_beat, warp_until)
		if beat > from_b:
			time += (beat - from_b) * 60.0 / prev_bpm
		while pi + 1 < pos.size() and float((pos[pi + 1] as PackedFloat64Array)[0]) <= beat + EPS:
			pi += 1
		var bpm_here: float = float((pos[pi] as PackedFloat64Array)[1])
		var judge: float = time + maxf(0.0, float(delay_sum.get(beat, 0.0)))
		var depart: float = judge + float(pos_stops.get(beat, 0.0))
		time = depart
		if warp_len.has(beat):
			warp_until = maxf(warp_until, beat + float(warp_len[beat]))
		t._beats.append(beat)
		t._t_judge.append(judge)
		t._t_depart.append(depart)
		t._bpm.append(bpm_here)
		t._resume.append(maxf(beat, warp_until))
		prev_beat = beat
		prev_bpm = bpm_here
	return t


## Secondi (dal battito 0) a cui si giudica un oggetto sul battito b.
func beat_to_sec(b: float) -> float:
	var k: int = _index_at(b)
	if k < 0:
		return (b - _beats[0]) * 60.0 / _bpm[0]
	if absf(b - _beats[k]) <= EPS:
		return _t_judge[k]
	if b <= _resume[k]:
		return _t_depart[k]
	return _t_depart[k] + (b - _resume[k]) * 60.0 / _bpm[k]


func beat_to_ms(b: float) -> float:
	return beat_to_sec(b) * 1000.0


## True se il battito cade in un warp: l'oggetto non è giudicabile.
func is_warped(b: float) -> bool:
	var k: int = _index_at(b)
	return k >= 0 and b < _resume[k] - EPS


## BPM in vigore al battito b (dopo la normalizzazione).
func bpm_at(b: float) -> float:
	var k: int = _index_at(b)
	return _bpm[maxi(k, 0)]


## Ultimo punto di rottura con battito <= b (-1 se b è prima del primo).
func _index_at(b: float) -> int:
	var lo: int = 0
	var hi: int = _beats.size() - 1
	var found: int = -1
	while lo <= hi:
		var mid: int = (lo + hi) >> 1
		if _beats[mid] <= b + EPS:
			found = mid
			lo = mid + 1
		else:
			hi = mid - 1
	return found


## Battito che si raggiunge partendo da from_beat e lasciando scorrere "seconds" secondi
## con i BPM positivi indicati (serve per trasformare BPM/stop negativi in warp).
static func _walk(pos: Array, from_beat: float, seconds: float) -> float:
	var remaining: float = seconds
	var b: float = maxf(from_beat, 0.0)
	var k: int = 0
	while k + 1 < pos.size() and float((pos[k + 1] as PackedFloat64Array)[0]) <= b + EPS:
		k += 1
	while true:
		var bpm: float = float((pos[k] as PackedFloat64Array)[1])
		if k + 1 >= pos.size():
			return b + remaining * bpm / 60.0
		var seg_end: float = float((pos[k + 1] as PackedFloat64Array)[0])
		var seg_sec: float = (seg_end - b) * 60.0 / bpm
		if remaining <= seg_sec:
			return b + remaining * bpm / 60.0
		remaining -= seg_sec
		b = seg_end
		k += 1
	return b


## Copia ordinata per battito (stabile).
static func _sorted(list: Array) -> Array:
	var out: Array = list.duplicate()
	out.sort_custom(func(a: PackedFloat64Array, c: PackedFloat64Array) -> bool: return a[0] < c[0])
	return out
