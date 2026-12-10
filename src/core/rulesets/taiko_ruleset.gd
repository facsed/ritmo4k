## Regole del Tamburo.
## Versione MINIMA dell'Orchestrator: solo colpi singoli (centro/bordo, colore sbagliato = MISS).
## Agent A implementa: note grandi con doppio colpo, rulli (tick), girandole (colpi alternati,
## max 1 tick per frame, cooldown 30 ms sullo stesso colore), regola rosso+blu insieme = MISS.
class_name TaikoRuleset
extends Ruleset

## Corsie di input: le stesse per tastiera e touch (il TouchInputRouter mappa i layout KDDK/DDKK/KKDD).
enum Lane { KAT_LEFT = 0, DON_LEFT = 1, DON_RIGHT = 2, KAT_RIGHT = 3 }

var _next: int = 0


static func lane_is_kat(lane: int) -> bool:
	return lane == Lane.KAT_LEFT or lane == Lane.KAT_RIGHT


func setup(b: BeatmapData, s: PlaySettings) -> void:
	super.setup(b, s)
	_next = 0


func press(lane: int, time_ms: float) -> void:
	_skip_non_hits(time_ms)
	if _next >= beatmap.hit_objects.size():
		return
	var o: HitObjectData = beatmap.hit_objects[_next]
	if o.kind != HitObjectData.Kind.TAIKO_HIT:
		return  # TODO Agent A: rulli e girandole
	var offset: float = time_ms - o.time_ms
	var j: Judgement.Type = windows.judge(absf(offset))
	if j == Judgement.Type.NONE:
		return
	if lane_is_kat(lane) != o.is_kat:
		j = Judgement.Type.MISS
	states[_next] = ObjectState.MISSED if j == Judgement.Type.MISS else ObjectState.HIT
	_emit(HitEvent.make(_next, j, offset / _rate() if j != Judgement.Type.MISS else NAN, time_ms, lane))
	_next += 1


func update(time_ms: float) -> void:
	_skip_non_hits(time_ms)
	while _next < beatmap.hit_objects.size():
		var o: HitObjectData = beatmap.hit_objects[_next]
		if o.kind != HitObjectData.Kind.TAIKO_HIT:
			_skip_non_hits(time_ms)
			if _next < beatmap.hit_objects.size() and beatmap.hit_objects[_next].kind != HitObjectData.Kind.TAIKO_HIT:
				break
			continue
		if time_ms - o.time_ms <= windows.miss_window():
			break
		states[_next] = ObjectState.MISSED
		_emit(HitEvent.make(_next, Judgement.Type.MISS, NAN, time_ms))
		_next += 1


func judgeable_count() -> int:
	return beatmap.count_kind(HitObjectData.Kind.TAIKO_HIT)


func autoplay_frames() -> Array:
	var frames: Array = []
	for o in beatmap.hit_objects:
		if o.kind == HitObjectData.Kind.TAIKO_HIT:
			var lane: int = Lane.KAT_LEFT if o.is_kat else Lane.DON_LEFT
			frames.append([float(o.time_ms), lane, true])
			frames.append([o.time_ms + 30.0, lane, false])
	frames.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	return frames


## Versione minima: rulli e girandole si chiudono da soli quando finiscono.
func _skip_non_hits(time_ms: float) -> void:
	while _next < beatmap.hit_objects.size():
		var o: HitObjectData = beatmap.hit_objects[_next]
		if o.kind == HitObjectData.Kind.TAIKO_HIT:
			return
		if time_ms < o.end_time_ms:
			states[_next] = ObjectState.HOLDING if time_ms >= o.time_ms else ObjectState.PENDING
			return
		states[_next] = ObjectState.HIT
		_next += 1
