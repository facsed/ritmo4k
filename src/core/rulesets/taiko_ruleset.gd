## Regole del Tamburo.
##
## Colpi (ppy/osu DrawableHit.cs, osu-wiki Gameplay/Judgement/osu!taiko):
## - colore sbagliato dentro la finestra = MISS; colpo troppo presto = ignorato (niente penalità);
## - centro e bordo premuti insieme (entro SIMULTANEOUS_MS nello stesso frame) = MISS (regola classica);
## - nota grande: se entro SECOND_HIT_WINDOW (30 ms, DrawableHit.StrongNestedHit.SECOND_HIT_WINDOW)
##   arriva un secondo colpo dello stesso colore con l'altra mano (altra corsia), HitEvent.is_strong = true.
##   Per saperlo il giudizio della nota grande viene emesso dopo il secondo colpo o allo scadere dei 30 ms.
## Rulli (DrumRoll.cs / DrawableDrumRollTick.cs): ogni tick si prende con un colpo qualsiasi entro
##   ±metà della distanza tra i tick -> TICK_HIT; tick non presi -> TICK_MISS (nessun effetto su combo e salute).
##   Il rullo in sé non ha giudizio: ignorarlo non costa nulla.
## Girandole (Swell.cs / DrawableSwell.cs): colpi alternati centro/bordo; al massimo 1 colpo contato per frame;
##   ripetere lo stesso colore non conta e fa partire un cooldown di 30 ms (issue ppy/osu #24780);
##   ogni colpo = TICK_HIT; al completamento TICK_HIT con is_tail = true (bonus);
##   se finisce prima del completamento TICK_MISS con is_tail = true (penalità di salute). Niente combo.
##
## Gli input si accumulano e vengono elaborati in update() (a ogni frame): così si possono riconoscere
## i colpi "contemporanei". Chiama sempre update() dopo press() (il gameplay lo fa a ogni frame).
class_name TaikoRuleset
extends Ruleset

## Corsie di input: le stesse per tastiera e touch (il TouchInputRouter mappa i layout KDDK/DDKK/KKDD).
enum Lane { KAT_LEFT = 0, DON_LEFT = 1, DON_RIGHT = 2, KAT_RIGHT = 3 }

## Finestra del secondo colpo di una nota grande (ms, ppy/osu StrongNestedHit.SECOND_HIT_WINDOW).
const SECOND_HIT_WINDOW := 30.0
## Due colpi di colore diverso più vicini di così (nello stesso frame) sono "contemporanei".
const SIMULTANEOUS_MS := 3.0
## Cooldown della girandola dopo un colpo dello stesso colore (issue ppy/osu #24780).
const SWELL_SAME_COLOUR_COOLDOWN := 30.0

## Indici degli oggetti per tipo, in ordine di tempo, e i loro tempi di inizio (per on_seek).
var _hits: PackedInt32Array = PackedInt32Array()
var _rolls: PackedInt32Array = PackedInt32Array()
var _swells: PackedInt32Array = PackedInt32Array()
var _hit_times: PackedInt32Array = PackedInt32Array()
var _roll_times: PackedInt32Array = PackedInt32Array()
var _swell_times: PackedInt32Array = PackedInt32Array()
## Cursori monotoni: primo oggetto del tipo non ancora concluso (tornano indietro solo con on_seek).
var _hit_cursor: int = 0
var _roll_cursor: int = 0
var _swell_cursor: int = 0

var _done: PackedByteArray = PackedByteArray()
## Rulli: prossimo tick da giudicare; girandole: colpi contati.
var _progress: PackedInt32Array = PackedInt32Array()
## Rulli: metà della distanza tra i tick (finestra di ogni tick), calcolata una volta in setup:
## tick_spacing() cerca il timing point rosso scorrendo la lista, troppo per farlo a ogni frame.
var _roll_half: PackedFloat32Array = PackedFloat32Array()

## Input in attesa di elaborazione: tempi e corsie in due array "Packed" riusati.
## _pending_n = quanti sono validi (gli array crescono ma non si accorciano mai:
## così durante la partita non si alloca memoria a ogni colpo).
var _pending_t: PackedFloat64Array = PackedFloat64Array()
var _pending_lane: PackedInt32Array = PackedInt32Array()
var _pending_n: int = 0
## Copia di lavoro degli input del frame (riusata), ordinata per tempo, e segni "già usato".
var _batch_t: PackedFloat64Array = PackedFloat64Array()
var _batch_lane: PackedInt32Array = PackedInt32Array()
var _batch_used: PackedByteArray = PackedByteArray()

## Nota grande colpita in attesa del secondo colpo.
var _big_idx: int = -1
var _big_time: float = 0.0
var _big_lane: int = -1
var _big_judgement: Judgement.Type = Judgement.Type.NONE
var _big_offset: float = 0.0

## Girandola: colore dell'ultimo colpo contato (-1 nessuno, 0 centro, 1 bordo) e cooldown.
var _swell_last_kat: int = -1
var _swell_cooldown_until: float = -INF
var _swell_ticked_this_frame: bool = false


static func lane_is_kat(lane: int) -> bool:
	return lane == Lane.KAT_LEFT or lane == Lane.KAT_RIGHT


func setup(b: BeatmapData, s: PlaySettings) -> void:
	super.setup(b, s)
	_hits.clear()
	_rolls.clear()
	_swells.clear()
	_hit_times.clear()
	_roll_times.clear()
	_swell_times.clear()
	_roll_half.resize(b.hit_objects.size())
	_roll_half.fill(0.0)
	for o in b.hit_objects:
		match o.kind:
			HitObjectData.Kind.TAIKO_HIT:
				_hits.append(o.index)
				_hit_times.append(o.time_ms)
			HitObjectData.Kind.DRUMROLL:
				_rolls.append(o.index)
				_roll_times.append(o.time_ms)
				_roll_half[o.index] = tick_spacing(o.index) / 2.0
			HitObjectData.Kind.SWELL:
				_swells.append(o.index)
				_swell_times.append(o.time_ms)
	_hit_cursor = 0
	_roll_cursor = 0
	_swell_cursor = 0
	_done.resize(b.hit_objects.size())
	_done.fill(0)
	_progress.resize(b.hit_objects.size())
	_progress.fill(0)
	_pending_n = 0
	_big_idx = -1
	_swell_last_kat = -1
	_swell_cooldown_until = -INF


func judgeable_count() -> int:
	return _hits.size()


func is_finished() -> bool:
	if _big_idx >= 0 or _pending_n > 0:
		return false
	return _finished_count >= _done.size()


func on_seek(time_ms: float) -> void:
	var first: int = first_index_at(time_ms)
	for i in _done.size():
		var skipped: bool = i < first
		_done[i] = 1 if skipped else 0
		_progress[i] = 0
		states[i] = ObjectState.HIT if skipped else ObjectState.PENDING
	_finished_count = first
	var start: int = ceili(time_ms)
	_hit_cursor = _hit_times.bsearch(start, true)
	_roll_cursor = _roll_times.bsearch(start, true)
	_swell_cursor = _swell_times.bsearch(start, true)
	_pending_n = 0
	_big_idx = -1
	_swell_last_kat = -1
	_swell_cooldown_until = -INF
	_swell_ticked_this_frame = false


func press(lane: int, time_ms: float) -> void:
	if lane < 0 or lane > 3:
		return
	if _pending_n >= _pending_t.size():
		# cresce raramente (a raddoppi): dopo i primi frame non alloca più
		var cap: int = maxi(8, _pending_t.size() * 2)
		_pending_t.resize(cap)
		_pending_lane.resize(cap)
	_pending_t[_pending_n] = time_ms
	_pending_lane[_pending_n] = lane
	_pending_n += 1


func release(_lane: int, _time_ms: float) -> void:
	pass  # nel Tamburo conta solo la pressione


func update(time_ms: float) -> void:
	_process_pending()
	_expire(time_ms)


## Distanza tra i tick del rullo idx (la metà è la finestra di ogni tick).
func tick_spacing(idx: int) -> float:
	var o: HitObjectData = beatmap.hit_objects[idx]
	var red: TimingPointData = beatmap.red_point_at(o.time_ms)
	return OsuParser.drumroll_tick_spacing(red.beat_length if red != null else 500.0, beatmap.slider_tick_rate)


## Colpi già contati della girandola idx (per l'HUD).
func swell_progress(idx: int) -> int:
	return _progress[idx] if idx >= 0 and idx < _progress.size() else 0


func autoplay_frames() -> Array:
	var frames: Array = []
	var alt: bool = false
	for o in beatmap.hit_objects:
		match o.kind:
			HitObjectData.Kind.TAIKO_HIT:
				var t: float = o.time_ms
				if o.is_big:
					var l1: int = Lane.KAT_LEFT if o.is_kat else Lane.DON_LEFT
					var l2: int = Lane.KAT_RIGHT if o.is_kat else Lane.DON_RIGHT
					frames.append([t, l1, true])
					frames.append([t, l2, true])
					frames.append([t + 20.0, l1, false])
					frames.append([t + 20.0, l2, false])
				else:
					var lane: int
					if o.is_kat:
						lane = Lane.KAT_RIGHT if alt else Lane.KAT_LEFT
					else:
						lane = Lane.DON_RIGHT if alt else Lane.DON_LEFT
					alt = not alt
					frames.append([t, lane, true])
					frames.append([t + 20.0, lane, false])
			HitObjectData.Kind.DRUMROLL:
				var k: int = 0
				for tick in o.ticks_ms:
					var l: int = Lane.DON_RIGHT if k % 2 == 1 else Lane.DON_LEFT
					frames.append([float(tick), l, true])
					frames.append([tick + 10.0, l, false])
					k += 1
			HitObjectData.Kind.SWELL:
				var n: int = maxi(1, o.required_hits)
				var step: float = float(o.end_time_ms - o.time_ms) / (n + 1)
				for i in n:
					var ts: float = o.time_ms + step * (i + 0.5)
					var ls: int = Lane.KAT_LEFT if i % 2 == 1 else Lane.DON_LEFT
					frames.append([ts, ls, true])
					frames.append([ts + minf(10.0, step / 4.0), ls, false])
	Ruleset._sort_frames(frames)
	return frames


# ------------------------------------------------------------------ elaborazione input

func _process_pending() -> void:
	if _pending_n == 0:
		return
	# Copio gli input del frame nella copia di lavoro e svuoto la coda PRIMA di elaborarli:
	# se un giudizio facesse arrivare nuovi input (segnali), finirebbero nel frame successivo.
	var n: int = _pending_n
	if _batch_t.size() < n:
		_batch_t.resize(_pending_t.size())
		_batch_lane.resize(_pending_t.size())
		_batch_used.resize(_pending_t.size())
	for i in n:
		# ordinamento per inserimento (pochi elementi, stabile: a parità di tempo resta l'ordine di arrivo)
		var t_new: float = _pending_t[i]
		var lane_new: int = _pending_lane[i]
		var k: int = i
		while k > 0 and _batch_t[k - 1] > t_new:
			_batch_t[k] = _batch_t[k - 1]
			_batch_lane[k] = _batch_lane[k - 1]
			k -= 1
		_batch_t[k] = t_new
		_batch_lane[k] = lane_new
		_batch_used[i] = 0
	_pending_n = 0
	_swell_ticked_this_frame = false
	for i in n:
		if _batch_used[i] == 1:
			continue
		var t: float = _batch_t[i]
		var lane: int = _batch_lane[i]
		# Centro e bordo insieme: cerco un colpo dell'altro colore praticamente contemporaneo.
		var conflict: int = -1
		for k in range(i + 1, n):
			if _batch_t[k] - t > SIMULTANEOUS_MS:
				break
			if _batch_used[k] == 0 and lane_is_kat(_batch_lane[k]) != lane_is_kat(lane):
				conflict = k
				break
		if conflict >= 0 and _conflict_miss(t):
			_batch_used[conflict] = 1
			# anche le altre pressioni contemporanee sono assorbite dal MISS
			for k in range(i + 1, n):
				if _batch_t[k] - t <= SIMULTANEOUS_MS:
					_batch_used[k] = 1
			continue
		_handle_press(t, lane)


## Gestisce un colpo centro+bordo contemporaneo: se c'è una nota giudicabile la manda in MISS.
func _conflict_miss(t: float) -> bool:
	_expire(t)
	if _big_idx >= 0:
		_flush_big()
	if _active_swell(t) >= 0:
		return false  # nella girandola i due colori si gestiscono con l'alternanza
	var idx: int = _next_hit()
	if idx < 0:
		return false
	var o: HitObjectData = beatmap.hit_objects[idx]
	if windows.judge_offset(t - o.time_ms) == Judgement.Type.NONE:
		return false
	_finish_hit(idx, Judgement.Type.MISS, NAN, t, -1, false)
	return true


func _handle_press(t: float, lane: int) -> void:
	_expire(t)
	var kat: bool = lane_is_kat(lane)
	# 1) secondo colpo di una nota grande
	if _big_idx >= 0:
		var bo: HitObjectData = beatmap.hit_objects[_big_idx]
		if kat == bo.is_kat and lane != _big_lane and t - _big_time <= SECOND_HIT_WINDOW:
			_emit_big(true)
			return
		_flush_big()
	# 2) girandola in corso: assorbe tutti i colpi
	var sw: int = _active_swell(t)
	if sw >= 0:
		_swell_press(sw, kat, t, lane)
		return
	# 3) tick di un rullo in corso
	if _roll_press(t, lane):
		return
	# 4) prossima nota
	var idx: int = _next_hit()
	if idx < 0:
		return
	var o: HitObjectData = beatmap.hit_objects[idx]
	var offset: float = t - o.time_ms
	var j: Judgement.Type = windows.judge_offset(offset)
	if j == Judgement.Type.NONE:
		return  # troppo presto: ignorato
	if kat != o.is_kat:
		j = Judgement.Type.MISS
	if j == Judgement.Type.MISS:
		_finish_hit(idx, Judgement.Type.MISS, NAN, t, lane, false)
		return
	if o.is_big:
		# aspetto il secondo colpo prima di emettere il giudizio
		_set_done(idx)
		states[idx] = ObjectState.HIT
		_big_idx = idx
		_big_time = t
		_big_lane = lane
		_big_judgement = j
		_big_offset = offset
		_advance_hits()
		return
	_finish_hit(idx, j, offset, t, lane, false)


func _swell_press(sw: int, kat: bool, t: float, lane: int) -> void:
	var colour: int = 1 if kat else 0
	if _swell_last_kat == colour:
		# stesso colore senza alternare: non conta e blocca per 30 ms
		_swell_cooldown_until = t + SWELL_SAME_COLOUR_COOLDOWN
		return
	if t < _swell_cooldown_until:
		return
	if _swell_ticked_this_frame:
		return  # massimo un colpo contato per frame
	_swell_ticked_this_frame = true
	_swell_last_kat = colour
	_progress[sw] += 1
	var o: HitObjectData = beatmap.hit_objects[sw]
	states[sw] = ObjectState.HOLDING
	_emit(HitEvent.make(sw, Judgement.Type.TICK_HIT, NAN, t, lane))
	if _progress[sw] >= o.required_hits:
		_set_done(sw)
		states[sw] = ObjectState.HIT
		_emit(HitEvent.make(sw, Judgement.Type.TICK_HIT, NAN, t, lane, true))
		_swell_last_kat = -1
		_advance_swells()


## True se la prossima nota normale, non successiva all'inizio del rullo (roll_start), riceverebbe
## all'istante t un giudizio vero (non MISS): solo allora il tick in anticipo le cede il colpo.
func _regular_judgeable(t: float, roll_start: float) -> bool:
	var idx: int = _next_hit()
	if idx < 0 or beatmap.hit_objects[idx].time_ms > roll_start:
		return false
	var j: Judgement.Type = windows.judge_offset(t - beatmap.hit_objects[idx].time_ms)
	return j != Judgement.Type.NONE and j != Judgement.Type.MISS


## Prova a prendere un tick di un rullo in corso. True se il colpo è stato usato.
func _roll_press(t: float, lane: int) -> bool:
	for k in range(_roll_cursor, _rolls.size()):
		var idx: int = _rolls[k]
		if _done[idx] == 1:
			continue
		var o: HitObjectData = beatmap.hit_objects[idx]
		var half: float = _roll_half[idx]
		if t < o.time_ms - half:
			return false
		# Prima dell'inizio del rullo il tick in anticipo cede il colpo a una nota normale
		# ancora giudicabile: altrimenti la nota subito prima del rullo resterebbe senza colpo.
		if t < o.time_ms and _regular_judgeable(t, o.time_ms):
			return false
		var p: int = _progress[idx]
		if p < o.ticks_ms.size() and absf(t - o.ticks_ms[p]) <= half:
			_progress[idx] = p + 1
			states[idx] = ObjectState.HOLDING
			_emit(HitEvent.make(idx, Judgement.Type.TICK_HIT, NAN, t, lane))
			if _progress[idx] >= o.ticks_ms.size():
				_set_done(idx)
				states[idx] = ObjectState.HIT
				_advance_rolls()
			return true
	return false


# ------------------------------------------------------------------ scadenze

## Tutto ciò che scade entro t: note non colpite, tick persi, girandole finite, seconda mano.
func _expire(t: float) -> void:
	if _big_idx >= 0 and t - _big_time > SECOND_HIT_WINDOW:
		_flush_big()
	var late: float = windows.late_miss_limit()
	while _hit_cursor < _hits.size():
		var idx: int = _hits[_hit_cursor]
		if _done[idx] == 1:
			_hit_cursor += 1
			continue
		var o: HitObjectData = beatmap.hit_objects[idx]
		if t - o.time_ms <= late:
			break
		if _big_idx >= 0:
			_flush_big()
		_finish_hit(idx, Judgement.Type.MISS, NAN, o.time_ms + late, -1, false)
	for k in range(_roll_cursor, _rolls.size()):
		var ridx: int = _rolls[k]
		if _done[ridx] == 1:
			continue
		var ro: HitObjectData = beatmap.hit_objects[ridx]
		if t < ro.time_ms:
			break
		states[ridx] = ObjectState.HOLDING
		var half: float = _roll_half[ridx]
		while _progress[ridx] < ro.ticks_ms.size() and t - ro.ticks_ms[_progress[ridx]] > half:
			_emit(HitEvent.make(ridx, Judgement.Type.TICK_MISS, NAN, ro.ticks_ms[_progress[ridx]] + half, -1))
			_progress[ridx] += 1
		if _progress[ridx] >= ro.ticks_ms.size() and t >= ro.end_time_ms:
			_set_done(ridx)
			states[ridx] = ObjectState.HIT
	_advance_rolls()
	for k in range(_swell_cursor, _swells.size()):
		var sidx: int = _swells[k]
		if _done[sidx] == 1:
			continue
		var so: HitObjectData = beatmap.hit_objects[sidx]
		if t < so.time_ms:
			break
		states[sidx] = ObjectState.HOLDING
		if t >= so.end_time_ms:
			_set_done(sidx)
			states[sidx] = ObjectState.MISSED
			_emit(HitEvent.make(sidx, Judgement.Type.TICK_MISS, NAN, so.end_time_ms, -1, true))
			_swell_last_kat = -1
	_advance_swells()


func _active_swell(t: float) -> int:
	for k in range(_swell_cursor, _swells.size()):
		var idx: int = _swells[k]
		if _done[idx] == 1:
			continue
		var o: HitObjectData = beatmap.hit_objects[idx]
		if t < o.time_ms:
			return -1
		if t < o.end_time_ms:
			return idx
	return -1


func _next_hit() -> int:
	_advance_hits()
	return _hits[_hit_cursor] if _hit_cursor < _hits.size() else -1


func _finish_hit(idx: int, j: Judgement.Type, offset: float, t: float, lane: int, strong: bool) -> void:
	_set_done(idx)
	states[idx] = ObjectState.MISSED if j == Judgement.Type.MISS else ObjectState.HIT
	var e := HitEvent.make(idx, j, offset / _rate() if not is_nan(offset) else NAN, t, lane)
	e.is_strong = strong
	_emit(e)
	_advance_hits()


## Nota grande senza secondo colpo: giudizio normale (punteggio singolo).
func _flush_big() -> void:
	if _big_idx >= 0:
		_emit_big(false)


func _emit_big(strong: bool) -> void:
	var idx: int = _big_idx
	_big_idx = -1
	var e := HitEvent.make(idx, _big_judgement, _big_offset / _rate(), _big_time, _big_lane)
	e.is_strong = strong
	_emit(e)


## Segna un oggetto come concluso (una volta sola) e aggiorna il contatore di is_finished().
func _set_done(idx: int) -> void:
	if _done[idx] == 0:
		_finished_count += 1
		_done[idx] = 1


func _advance_hits() -> void:
	while _hit_cursor < _hits.size() and _done[_hits[_hit_cursor]] == 1:
		_hit_cursor += 1


func _advance_rolls() -> void:
	while _roll_cursor < _rolls.size() and _done[_rolls[_roll_cursor]] == 1:
		_roll_cursor += 1


func _advance_swells() -> void:
	while _swell_cursor < _swells.size() and _done[_swells[_swell_cursor]] == 1:
		_swell_cursor += 1
