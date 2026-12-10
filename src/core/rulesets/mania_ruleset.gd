## Regole 4K.
## Versione base dell'Orchestrator: note lock per colonna, note lunghe con testa e coda
## separate (stile MODERN). Agent A completa: modalità CLASSIC (un giudizio combinato
## non migliore della testa), regola "colpire la nota successiva manda in MISS le precedenti",
## finestre di rilascio ×1,5, tetto a MEH sulla coda dopo ri-presa o testa mancata.
class_name ManiaRuleset
extends Ruleset

## Per ogni colonna, gli indici degli oggetti in ordine di tempo.
var _by_column: Array[PackedInt32Array] = []
## Puntatore al primo oggetto ancora aperto in ogni colonna.
var _next: PackedInt32Array = PackedInt32Array()
## Oggetto tenuto in ogni colonna (-1 se nessuno).
var _holding: PackedInt32Array = PackedInt32Array()


func setup(b: BeatmapData, s: PlaySettings) -> void:
	super.setup(b, s)
	var keys: int = b.key_count()
	_by_column.clear()
	for c in keys:
		_by_column.append(PackedInt32Array())
	for o in b.hit_objects:
		_by_column[o.column].append(o.index)
	_next.resize(keys)
	_next.fill(0)
	_holding.resize(keys)
	_holding.fill(-1)


func lane_count() -> int:
	return beatmap.key_count()


## Quante note lunghe sono tenute adesso (per la rigenerazione della salute).
func holding_count() -> int:
	var n: int = 0
	for h in _holding:
		if h >= 0:
			n += 1
	return n


func judgeable_count() -> int:
	var n: int = 0
	for o in beatmap.hit_objects:
		n += 2 if (o.kind == HitObjectData.Kind.HOLD and settings.scoring_mode == PlaySettings.ScoringMode.MODERN) else 1
	return n


func press(lane: int, time_ms: float) -> void:
	if lane < 0 or lane >= _next.size() or _holding[lane] >= 0:
		return
	var idx: int = _first_open(lane)
	if idx < 0:
		return
	var o: HitObjectData = beatmap.hit_objects[idx]
	var offset: float = time_ms - o.time_ms
	var j: Judgement.Type = windows.judge(absf(offset))
	if j == Judgement.Type.NONE:
		return  # troppo presto: ignorato, nessuna penalità
	_next[lane] += 1
	var real_offset: float = offset / _rate()
	if o.kind == HitObjectData.Kind.HOLD and j != Judgement.Type.MISS:
		states[idx] = ObjectState.HOLDING
		_holding[lane] = idx
	else:
		states[idx] = ObjectState.MISSED if j == Judgement.Type.MISS else ObjectState.HIT
	_emit(HitEvent.make(idx, j, real_offset if j != Judgement.Type.MISS else NAN, time_ms, lane))


func release(lane: int, time_ms: float) -> void:
	if lane < 0 or lane >= _holding.size() or _holding[lane] < 0:
		return
	var idx: int = _holding[lane]
	_holding[lane] = -1
	var o: HitObjectData = beatmap.hit_objects[idx]
	var offset: float = time_ms - o.end_time_ms
	var j: Judgement.Type = windows.judge(absf(offset) / 1.5)  # rilascio: finestre ×1,5
	if j == Judgement.Type.NONE or (offset < 0.0 and j == Judgement.Type.MISS):
		j = Judgement.Type.MISS
	states[idx] = ObjectState.MISSED if j == Judgement.Type.MISS else ObjectState.HIT
	if settings.scoring_mode == PlaySettings.ScoringMode.MODERN:
		_emit(HitEvent.make(idx, j, offset / _rate() if j != Judgement.Type.MISS else NAN, time_ms, lane, true))


func update(time_ms: float) -> void:
	var miss_w: float = windows.miss_window()
	for c in _next.size():
		var col: PackedInt32Array = _by_column[c]
		while _next[c] < col.size():
			var idx: int = col[_next[c]]
			var o: HitObjectData = beatmap.hit_objects[idx]
			if time_ms - o.time_ms <= miss_w:
				break
			_next[c] += 1
			states[idx] = ObjectState.MISSED
			_emit(HitEvent.make(idx, Judgement.Type.MISS, NAN, time_ms, c))
			if o.kind == HitObjectData.Kind.HOLD and settings.scoring_mode == PlaySettings.ScoringMode.MODERN:
				_emit(HitEvent.make(idx, Judgement.Type.MISS, NAN, time_ms, c, true))
		# nota lunga tenuta oltre la fine + finestra: coda giudicata come perfetta al limite
		var h: int = _holding[c]
		if h >= 0:
			var ho: HitObjectData = beatmap.hit_objects[h]
			if time_ms - ho.end_time_ms > windows.window(Judgement.Type.MEH) * 1.5:
				_holding[c] = -1
				states[h] = ObjectState.HIT
				if settings.scoring_mode == PlaySettings.ScoringMode.MODERN:
					_emit(HitEvent.make(h, Judgement.Type.MEH, NAN, time_ms, c, true))


func autoplay_frames() -> Array:
	var frames: Array = []
	for o in beatmap.hit_objects:
		frames.append([float(o.time_ms), o.column, true])
		var up: float = float(o.end_time_ms) if o.kind == HitObjectData.Kind.HOLD else o.time_ms + 40.0
		frames.append([up, o.column, false])
	frames.sort_custom(func(a: Array, b: Array) -> bool:
		if a[0] != b[0]:
			return a[0] < b[0]
		return (not a[2]) and b[2])  # a parità di tempo prima i rilasci
	return frames


func _first_open(lane: int) -> int:
	var col: PackedInt32Array = _by_column[lane]
	return col[_next[lane]] if _next[lane] < col.size() else -1
