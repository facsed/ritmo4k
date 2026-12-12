## Autoplay leggero per l'anteprima del Song Select (4K e Tamburo).
##
## PERCHÉ NON UN RULESET COMPLETO
## Nell'anteprima non servono finestre di giudizio, punteggio o salute: ogni oggetto è colpito
## esattamente al suo tempo con giudizio massimo. Questa classe avanza due cursori (teste e
## code, entrambi in ordine di tempo) e aggiorna:
## - states: stato di ogni oggetto (Ruleset.ObjectState), da passare al playfield così le note
##   colpite spariscono e le note lunghe tenute restano agganciate alla linea;
## - combo (riparte da 0 a ogni seek, quindi a ogni giro del loop dell'anteprima);
## - per corsia: ultimo colpo e nota lunga tenuta (recettori accesi);
## - gli eventi dell'ultimo step (per gli effetti: lampi, burst, giudizio "MAX").
## Deterministico: il risultato dipende solo dai tempi passati a step(), non da quanti step
## servono per arrivarci (60 Hz o 120 Hz danno la stessa sequenza).
## Nessuna allocazione in step(): tutti gli array si preparano in bind().
class_name PreviewAutoplayController
extends RefCounted

## Quanto resta acceso un recettore dopo un colpo (ms di mappa).
const RECEPTOR_MS := 85.0
## Massimo di eventi registrati in uno step (gli altri aggiornano lo stato ma non fanno effetti).
const EVENT_CAPACITY := 64
const LANES := 8

const PENDING := 0
const HOLDING := 1
const HIT := 2

## Stato di ogni oggetto (indici di beatmap.hit_objects). Lo stesso array per tutta la mappa.
var states: PackedByteArray = PackedByteArray()
var combo: int = 0

var _n: int = 0
var _time := PackedInt32Array()
var _end := PackedInt32Array()          # -1 = oggetto istantaneo
var _lane := PackedInt32Array()
var _combo_head := PackedByteArray()    # 1 = la testa conta nella combo
var _combo_tail := PackedByteArray()    # 1 = la coda conta nella combo
var _tail_order := PackedInt32Array()   # oggetti lunghi ordinati per fine
var _tail_time := PackedInt32Array()    # fine degli oggetti in _tail_order (per la ricerca binaria)
var _next_head: int = 0
var _next_tail: int = 0
var _last_t: float = -INF
var _last_hit := PackedFloat32Array()
var _holding := PackedInt32Array()      # per corsia: oggetto tenuto o -1

var _ev_obj := PackedInt32Array()
var _ev_tail := PackedByteArray()
var _ev_count: int = 0


func _init() -> void:
	_ev_obj.resize(EVENT_CAPACITY)
	_ev_tail.resize(EVENT_CAPACITY)
	_last_hit.resize(LANES)
	_holding.resize(LANES)
	_clear_lanes()


## Prepara la mappa (allocazioni solo qui). Gli oggetti devono essere in ordine di tempo,
## come li restituisce il parser.
func bind(b: BeatmapData) -> void:
	_n = b.hit_objects.size() if b != null else 0
	states.resize(_n)
	_time.resize(_n)
	_end.resize(_n)
	_lane.resize(_n)
	_combo_head.resize(_n)
	_combo_tail.resize(_n)
	var longs: Array[Vector2i] = []
	for i in _n:
		var o: HitObjectData = b.hit_objects[i]
		_time[i] = o.time_ms
		var is_long: bool = o.kind == HitObjectData.Kind.HOLD or o.kind == HitObjectData.Kind.DRUMROLL or o.kind == HitObjectData.Kind.SWELL
		_end[i] = maxi(o.end_time_ms, o.time_ms) if is_long and o.end_time_ms >= 0 else -1
		_lane[i] = clampi(o.column, 0, LANES - 1) if o.column >= 0 else 0
		# 4K: testa e coda della nota lunga valgono un punto di combo ciascuna; Tamburo: i colpi
		# valgono uno, rulli e girandole non toccano la combo
		_combo_head[i] = 1 if o.kind == HitObjectData.Kind.NOTE or o.kind == HitObjectData.Kind.HOLD or o.kind == HitObjectData.Kind.TAIKO_HIT else 0
		_combo_tail[i] = 1 if o.kind == HitObjectData.Kind.HOLD else 0
		if _end[i] >= 0:
			longs.append(Vector2i(_end[i], i))
	longs.sort()
	_tail_order.resize(longs.size())
	_tail_time.resize(longs.size())
	for k in longs.size():
		_tail_time[k] = longs[k].x
		_tail_order[k] = longs[k].y
	seek(-INF if _n == 0 else float(_time[0]) - 1.0)


## Riposiziona all'istante t (salto, ripartenza del loop): tutto ciò che è prima di t è già
## colpito, le note lunghe in corso sono tenute, la combo riparte da 0. Nessun evento.
func seek(t: float) -> void:
	combo = 0
	_ev_count = 0
	_clear_lanes()
	var ti: int = int(floorf(t)) if t > -1.0e15 else -2147483647
	_next_head = _time.bsearch(ti, false) if _n > 0 else 0
	_next_tail = _tail_time.bsearch(ti, false) if _tail_time.size() > 0 else 0
	for i in _n:
		if i >= _next_head:
			states[i] = PENDING
		elif _end[i] > ti:
			states[i] = HOLDING
			_holding[_lane[i]] = i
		else:
			states[i] = HIT
	_last_t = t


## Avanza fino all'istante t (ms di mappa). Un salto indietro equivale a un seek.
func step(t: float) -> void:
	_ev_count = 0
	if t < _last_t:
		seek(t)
		return
	_last_t = t
	while true:
		var th: int = _time[_next_head] if _next_head < _n else 2147483647
		var tt: int = _tail_time[_next_tail] if _next_tail < _tail_time.size() else 2147483647
		var e: int = mini(th, tt)
		if e == 2147483647 or float(e) > t:
			break
		# a parità di tempo prima la coda (libera la corsia), poi la testa
		if tt <= th:
			_tail_event(_tail_order[_next_tail], float(tt))
			_next_tail += 1
		else:
			_head_event(_next_head, float(th))
			_next_head += 1


func _head_event(i: int, at: float) -> void:
	var lane: int = _lane[i]
	_last_hit[lane] = at
	if _end[i] >= 0:
		states[i] = HOLDING
		_holding[lane] = i
	else:
		states[i] = HIT
	combo += _combo_head[i]
	_record(i, false)


func _tail_event(i: int, at: float) -> void:
	# coda di un oggetto la cui testa è prima del punto di seek: già tenuto, va solo chiuso
	var lane: int = _lane[i]
	states[i] = HIT
	if _holding[lane] == i:
		_holding[lane] = -1
	_last_hit[lane] = at
	combo += _combo_tail[i]
	_record(i, true)


func _record(i: int, tail: bool) -> void:
	if _ev_count >= EVENT_CAPACITY:
		return
	_ev_obj[_ev_count] = i
	_ev_tail[_ev_count] = 1 if tail else 0
	_ev_count += 1


func _clear_lanes() -> void:
	_last_hit.fill(-1.0e9)
	_holding.fill(-1)


# ------------------------------------------------------------------ lettura

## Eventi (colpi) dell'ultimo step, nell'ordine in cui sono avvenuti.
func event_count() -> int:
	return _ev_count


func event_object(k: int) -> int:
	return _ev_obj[k]


func event_is_tail(k: int) -> bool:
	return _ev_tail[k] == 1


func event_lane(k: int) -> int:
	return _lane[_ev_obj[k]]


## True se la corsia ha il recettore acceso all'istante t (colpo recente o nota tenuta).
func lane_lit(lane: int, t: float) -> bool:
	if lane < 0 or lane >= LANES:
		return false
	return _holding[lane] >= 0 or (t - _last_hit[lane] >= 0.0 and t - _last_hit[lane] < RECEPTOR_MS)


func lane_holding(lane: int) -> bool:
	return lane >= 0 and lane < LANES and _holding[lane] >= 0
