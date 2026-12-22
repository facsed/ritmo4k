## Regole 4K.
##
## Note lock per colonna (ppy/osu OrderedHitPolicy.cs):
## - un input va alla nota più vecchia ancora da giudicare della colonna, ma una nota smette
##   di accettare input appena inizia la nota successiva della stessa colonna;
## - quando una nota viene colpita, le note precedenti della colonna ancora in attesa vanno in MISS;
## - un input troppo in anticipo (fuori dalla finestra MISS) è ignorato: non rompe la combo.
##
## Note lunghe, due modalità (PlaySettings.scoring_mode):
## MODERN (lazer, DrawableHoldNote/DrawableHoldNoteTail.cs):
##   testa e coda hanno giudizi separati; la coda usa finestre ×1,5; rilasciare troppo presto
##   rompe la combo (evento TICK_MISS, vedi sotto) e la coda non può andare oltre MEH;
##   testa mancata -> la nota si può ancora riprendere, coda al massimo MEH;
##   coda non rilasciata entro la finestra -> MISS.
## CLASSIC (client classico, osu-wiki Gameplay/Judgement/osu!mania):
##   un solo giudizio combinato da errore testa H ed errore rilascio T (positivi):
##     MAX   se H <= MAX×1,2  e H+T <= MAX×2,4
##     300   se H <= 300×1,1  e H+T <= 300×2,2
##     200   se H <= 200      e H+T <= 200×2
##     100   se H <= 100      e H+T <= 100×2
##     50    altrimenti; MISS se il tasto non è mai premuto tra (fine - finestra 50) e (fine + finestra 100).
##   Testa mancata o rilascio durante il corpo: combo rotta subito (TICK_MISS) e giudizio massimo 50.
##   Il giudizio non è mai migliore di quello della testa (regola della specifica).
##   Tenuta oltre (fine + finestra 100): giudicata come rilascio a quel limite (scelta nostra, documentata).
##
## Evento di "combo rotta" senza giudizio: HitEvent con judgement TICK_MISS, lane = colonna,
## offset NAN. Non conta nell'accuracy né nella salute; ManiaScoreProcessor azzera la combo.
class_name ManiaRuleset
extends Ruleset

## Per ogni colonna, gli indici degli oggetti in ordine di tempo.
var _by_column: Array[PackedInt32Array] = []
## Per ogni colonna, i tempi di inizio degli stessi oggetti (per la ricerca binaria in on_seek).
var _col_times: Array[PackedInt32Array] = []
## Cursore monotono per colonna: posizione (nella colonna) del primo oggetto non ancora concluso.
## Durante la partita avanza soltanto; torna indietro solo con on_seek().
var _next: PackedInt32Array = PackedInt32Array()
## Oggetto tenuto in ogni colonna (-1 se nessuno).
var _holding: PackedInt32Array = PackedInt32Array()

# --- stato per oggetto (indice = HitObjectData.index)
## 1 = giudizio finale emesso.
var _done: PackedByteArray = PackedByteArray()
## Note lunghe: 1 = testa già giudicata (colpita o mancata).
var _head_done: PackedByteArray = PackedByteArray()
var _head_judgement: PackedInt32Array = PackedInt32Array()
var _head_offset: PackedFloat32Array = PackedFloat32Array()
## Note lunghe: 1 = testa mancata o rilascio anticipato (coda/giudizio al massimo MEH).
var _broken: PackedByteArray = PackedByteArray()
## Note lunghe: 1 = evento di combo rotta già emesso.
var _break_emitted: PackedByteArray = PackedByteArray()
var _classic: bool = false


func setup(b: BeatmapData, s: PlaySettings) -> void:
	super.setup(b, s)
	_classic = settings.scoring_mode == PlaySettings.ScoringMode.CLASSIC
	var keys: int = b.key_count()
	_by_column.clear()
	_col_times.clear()
	for c in keys:
		_by_column.append(PackedInt32Array())
		_col_times.append(PackedInt32Array())
	for o in b.hit_objects:
		var col: int = clampi(o.column, 0, keys - 1)
		_by_column[col].append(o.index)
		_col_times[col].append(o.time_ms)
	_next.resize(keys)
	_next.fill(0)
	_holding.resize(keys)
	_holding.fill(-1)
	var n: int = b.hit_objects.size()
	# (gli array "Packed" si copiano per valore: vanno ridimensionati uno per uno)
	_done.resize(n)
	_done.fill(0)
	_head_done.resize(n)
	_head_done.fill(0)
	_broken.resize(n)
	_broken.fill(0)
	_break_emitted.resize(n)
	_break_emitted.fill(0)
	_head_judgement.resize(n)
	_head_judgement.fill(Judgement.Type.NONE)
	_head_offset.resize(n)
	_head_offset.fill(0.0)


func lane_count() -> int:
	return beatmap.key_count()


## Quante note lunghe sono tenute adesso (per la rigenerazione della salute).
func holding_count() -> int:
	var n: int = 0
	for h in _holding:
		if h >= 0:
			n += 1
	return n


## True se la colonna sta tenendo una nota lunga.
func is_holding(lane: int) -> bool:
	return lane >= 0 and lane < _holding.size() and _holding[lane] >= 0


func judgeable_count() -> int:
	var n: int = 0
	for o in beatmap.hit_objects:
		n += 2 if (o.kind == HitObjectData.Kind.HOLD and not _classic) else 1
	return n


func is_finished() -> bool:
	return _finished_count >= _done.size()


func on_seek(time_ms: float) -> void:
	var first: int = first_index_at(time_ms)
	_holding.fill(-1)
	for i in _done.size():
		var skipped: bool = i < first
		_done[i] = 1 if skipped else 0
		_head_done[i] = 1 if skipped else 0
		_broken[i] = 0
		_break_emitted[i] = 0
		_head_judgement[i] = Judgement.Type.NONE
		_head_offset[i] = 0.0
		states[i] = ObjectState.HIT if skipped else ObjectState.PENDING
	_finished_count = first
	# Gli oggetti sono ordinati per tempo anche dentro ogni colonna: il primo da giudicare
	# della colonna è il primo che inizia a time_ms o dopo.
	var start: int = ceili(time_ms)
	for c in _next.size():
		_next[c] = _col_times[c].bsearch(start, true)


func press(lane: int, time_ms: float) -> void:
	if lane < 0 or lane >= _next.size():
		return
	# Prima si fa scadere ciò che all'istante dell'input è già oltre il limite: altrimenti una
	# nota scaduta prenderebbe il colpo della successiva a seconda di quando è girato l'ultimo
	# update (stesso esito di un update a frequenza infinita).
	update(time_ms)
	if _holding[lane] >= 0:
		return
	var idx: int = _find_target(lane, time_ms)
	if idx < 0:
		return
	var o: HitObjectData = beatmap.hit_objects[idx]
	if o.kind == HitObjectData.Kind.NOTE or _head_done[idx] == 0:
		var offset: float = time_ms - o.time_ms
		var j: Judgement.Type = windows.judge_offset(offset)
		if j == Judgement.Type.NONE:
			return  # troppo presto: ignorato, nessuna penalità
		if o.kind == HitObjectData.Kind.NOTE:
			_finish(idx, j, offset, time_ms, lane, false)
		else:
			_judge_head(idx, j, offset, time_ms, lane)
			_holding[lane] = idx
			states[idx] = ObjectState.HOLDING
		if j != Judgement.Type.MISS:
			_miss_earlier(lane, idx, time_ms)
		return
	# Nota lunga con la testa già giudicata (mancata o rilasciata): la si può riprendere
	# finché la coda è ancora giudicabile.
	if time_ms - o.end_time_ms > _tail_late_limit():
		return
	_holding[lane] = idx
	states[idx] = ObjectState.HOLDING


func release(lane: int, time_ms: float) -> void:
	if lane < 0 or lane >= _holding.size() or _holding[lane] < 0:
		return
	var idx: int = _holding[lane]
	_holding[lane] = -1
	var o: HitObjectData = beatmap.hit_objects[idx]
	var offset: float = time_ms - o.end_time_ms
	if _classic:
		if offset < -windows.window(Judgement.Type.MEH):
			_body_break(idx, time_ms, lane)
			return
		_classic_final(idx, minf(offset, windows.window(Judgement.Type.OK)), time_ms, lane)
		return
	# MODERN: finestre della coda ×1,5
	var lenience: float = ManiaHitWindows.RELEASE_WINDOW_LENIENCE
	var j: Judgement.Type = windows.judge(absf(offset) / lenience)
	if offset > _tail_late_limit():
		j = Judgement.Type.MISS
	if j == Judgement.Type.NONE:
		_body_break(idx, time_ms, lane)
		return
	if _broken[idx] == 1 and j != Judgement.Type.MISS and j < Judgement.Type.MEH:
		j = Judgement.Type.MEH
	_finish(idx, j, offset, time_ms, lane, true)


func update(time_ms: float) -> void:
	var late: float = windows.late_miss_limit()
	for c in _next.size():
		var h: int = _holding[c]
		if h >= 0:
			var ho: HitObjectData = beatmap.hit_objects[h]
			if time_ms - ho.end_time_ms > _tail_late_limit():
				_holding[c] = -1
				if _classic:
					# tenuta oltre il limite: rilascio al limite (T = finestra 100)
					_classic_final(h, windows.window(Judgement.Type.OK), ho.end_time_ms + _tail_late_limit(), c)
				else:
					_finish(h, Judgement.Type.MISS, NAN, ho.end_time_ms + _tail_late_limit(), c, true)
		var col: PackedInt32Array = _by_column[c]
		var k: int = _next[c]
		while k < col.size():
			var idx: int = col[k]
			if _done[idx] == 1:
				k += 1
				continue
			var o: HitObjectData = beatmap.hit_objects[idx]
			if o.kind == HitObjectData.Kind.NOTE:
				if time_ms - o.time_ms > late:
					_finish(idx, Judgement.Type.MISS, NAN, o.time_ms + late, c, false)
					k += 1
					continue
				break
			# nota lunga
			if _head_done[idx] == 0 and time_ms - o.time_ms > late:
				_judge_head(idx, Judgement.Type.MISS, NAN, o.time_ms + late, c)
				states[idx] = ObjectState.MISSED
			if _head_done[idx] == 1 and _holding[c] != idx and time_ms - o.end_time_ms > _tail_late_limit():
				_finish(idx, Judgement.Type.MISS, NAN, o.end_time_ms + _tail_late_limit(), c, not _classic)
				k += 1
				continue
			break
		_advance(c)


func autoplay_frames() -> Array:
	var frames: Array = []
	for c in _by_column.size():
		var col: PackedInt32Array = _by_column[c]
		for k in col.size():
			var o: HitObjectData = beatmap.hit_objects[col[k]]
			frames.append([float(o.time_ms), c, true])
			var up: float
			if o.kind == HitObjectData.Kind.HOLD:
				up = float(o.end_time_ms)
			else:
				# rilascio dopo 40 ms, o prima se la nota successiva della colonna è vicina
				up = o.time_ms + 40.0
				if k + 1 < col.size():
					var gap: float = beatmap.hit_objects[col[k + 1]].time_ms - o.time_ms
					up = o.time_ms + minf(40.0, gap / 2.0)
			frames.append([up, c, false])
	Ruleset._sort_frames(frames)
	return frames


# ------------------------------------------------------------------ interni

## Oggetto che riceve un input nella colonna (note lock). -1 se nessuno.
func _find_target(lane: int, time_ms: float) -> int:
	var col: PackedInt32Array = _by_column[lane]
	var k: int = _next[lane]
	while k < col.size():
		var idx: int = col[k]
		if _done[idx] == 1:
			k += 1
			continue
		# una nota non accetta input dall'inizio della successiva della stessa colonna
		if k + 1 < col.size() and time_ms >= beatmap.hit_objects[col[k + 1]].time_ms:
			k += 1
			continue
		return idx
	return -1


## Colpire idx manda in MISS le note precedenti della colonna ancora in attesa.
func _miss_earlier(lane: int, idx: int, time_ms: float) -> void:
	var col: PackedInt32Array = _by_column[lane]
	var target_time: int = beatmap.hit_objects[idx].time_ms
	for k in range(_next[lane], col.size()):
		var j: int = col[k]
		if j == idx:
			break
		if _done[j] == 1:
			continue
		var o: HitObjectData = beatmap.hit_objects[j]
		if maxi(o.time_ms, o.end_time_ms) >= target_time:
			break
		if o.kind == HitObjectData.Kind.HOLD and _head_done[j] == 0:
			_judge_head(j, Judgement.Type.MISS, NAN, time_ms, lane)
		_finish(j, Judgement.Type.MISS, NAN, time_ms, lane, o.kind == HitObjectData.Kind.HOLD and not _classic)
	_advance(lane)


## Giudica la testa di una nota lunga.
func _judge_head(idx: int, j: Judgement.Type, offset: float, time_ms: float, lane: int) -> void:
	_head_done[idx] = 1
	_head_judgement[idx] = j
	_head_offset[idx] = offset
	if j == Judgement.Type.MISS:
		_broken[idx] = 1
	if not _classic:
		_emit(HitEvent.make(idx, j, offset / _rate() if j != Judgement.Type.MISS else NAN, time_ms, lane))
	elif j == Judgement.Type.MISS:
		_emit_break(idx, time_ms, lane)


## Rilascio durante il corpo: combo rotta (una volta sola), giudizio finale al massimo MEH.
func _body_break(idx: int, time_ms: float, lane: int) -> void:
	_broken[idx] = 1
	states[idx] = ObjectState.MISSED
	_emit_break(idx, time_ms, lane)


func _emit_break(idx: int, time_ms: float, lane: int) -> void:
	if _break_emitted[idx] == 1:
		return
	_break_emitted[idx] = 1
	_emit(HitEvent.make(idx, Judgement.Type.TICK_MISS, NAN, time_ms, lane))


## Giudizio unico CLASSIC di una nota lunga (tail_offset = errore di rilascio con segno).
func _classic_final(idx: int, tail_offset: float, time_ms: float, lane: int) -> void:
	var j: Judgement.Type = Judgement.Type.MEH
	if _broken[idx] == 0:
		var h: float = absf(_head_offset[idx])
		var sum: float = h + absf(tail_offset)
		var w: HitWindows = windows
		if h <= w.window(Judgement.Type.PERFECT) * 1.2 and sum <= w.window(Judgement.Type.PERFECT) * 2.4:
			j = Judgement.Type.PERFECT
		elif h <= w.window(Judgement.Type.GREAT) * 1.1 and sum <= w.window(Judgement.Type.GREAT) * 2.2:
			j = Judgement.Type.GREAT
		elif h <= w.window(Judgement.Type.GOOD) and sum <= w.window(Judgement.Type.GOOD) * 2.0:
			j = Judgement.Type.GOOD
		elif h <= w.window(Judgement.Type.OK) and sum <= w.window(Judgement.Type.OK) * 2.0:
			j = Judgement.Type.OK
		# mai migliore della testa (enum: numero più alto = giudizio peggiore)
		j = maxi(j, _head_judgement[idx]) as Judgement.Type
	var head_off: float = _head_offset[idx]
	_finish(idx, j, head_off if _broken[idx] == 0 else NAN, time_ms, lane, false)


## Ritardo massimo del rilascio della coda.
func _tail_late_limit() -> float:
	if _classic:
		return windows.window(Judgement.Type.OK)
	return windows.late_miss_limit() * ManiaHitWindows.RELEASE_WINDOW_LENIENCE


## Emette il giudizio finale di un oggetto e lo segna come concluso.
func _finish(idx: int, j: Judgement.Type, offset: float, time_ms: float, lane: int, tail: bool) -> void:
	if _done[idx] == 0:
		_finished_count += 1
	_done[idx] = 1
	states[idx] = ObjectState.MISSED if j == Judgement.Type.MISS else ObjectState.HIT
	var real_offset: float = offset / _rate() if (j != Judgement.Type.MISS and not is_nan(offset)) else NAN
	_emit(HitEvent.make(idx, j, real_offset, time_ms, lane, tail))
	if lane >= 0 and lane < _holding.size() and _holding[lane] == idx:
		_holding[lane] = -1


func _advance(lane: int) -> void:
	var col: PackedInt32Array = _by_column[lane]
	while _next[lane] < col.size() and _done[col[_next[lane]]] == 1:
		_next[lane] += 1
