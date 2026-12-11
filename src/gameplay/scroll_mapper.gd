## Matematica dello scorrimento (logica pura, testabile).
##
## 4K: la posizione di una nota sullo schermo non dipende direttamente dal suo tempo ma dalla
## "distanza percorsa" fino a quel tempo: integrale nel tempo del moltiplicatore di velocità
## (SV dei timing point verdi; un punto rosso riporta a 1,0). Con SV 1 la posizione coincide
## col tempo in ms; dove SV = 2 la posizione cresce il doppio (le note sono più distanziate e
## scorrono più veloci). La mod CONSTANT_SPEED usa sempre 1,0.
## Tamburo: ogni oggetto ha la sua velocità fissa (quella al suo tempo), in unità dello spazio
## 800×600 per ms: 175 × SliderMultiplier × SV / beat_length (245 px/beat con SliderMultiplier 1,4).
class_name ScrollMapper
extends RefCounted

## Costante del tempo a schermo 4K: tempo = 13720 × (HitPosition/480) / ScrollSpeed (ms reali).
const MANIA_SCROLL_CONSTANT := 13720.0
## Velocità base del Tamburo per SliderMultiplier 1 (unità 800×600 per beat).
const TAIKO_BASE_PER_BEAT := 175.0

# Segmenti a velocità costante: dal tempo _seg_time[i] in poi la posizione cresce di _seg_mult[i] per ms.
var _seg_time := PackedFloat64Array()
var _seg_pos := PackedFloat64Array()
var _seg_mult := PackedFloat64Array()


## Tempo (scala mappa) usato per disegnare le note. L'offset visivo è in ms reali
## (calibrazione: negativo = note mostrate prima), quindi nella scala della mappa vale offset × rate.
static func visual_time(t: float, visual_offset_ms: float, rate: float) -> float:
	return t - visual_offset_ms * rate


## Mapper 4K per la mappa b. constant_speed = true ignora gli SV.
static func for_mania(b: BeatmapData, constant_speed: bool = false) -> ScrollMapper:
	var m := ScrollMapper.new()
	var times := PackedFloat64Array([0.0])
	var mults := PackedFloat64Array([1.0])
	if not constant_speed and b != null:
		for tp in b.timing_points:
			var mult: float = 1.0 if tp.uninherited else maxf(tp.sv, 0.0001)
			if tp.time_ms <= times[times.size() - 1]:
				# stesso istante (o punto prima di 0): l'ultimo letto vince (il verde dopo il rosso)
				if tp.time_ms <= 0.0 and times.size() == 1:
					mults[0] = mult
				else:
					mults[mults.size() - 1] = mult
				continue
			times.append(tp.time_ms)
			mults.append(mult)
	m._build(times, mults)
	return m


## Mapper da segmenti espliciti (tempo d'inizio, moltiplicatore), usato nei test.
static func from_segments(times: PackedFloat64Array, mults: PackedFloat64Array) -> ScrollMapper:
	var m := ScrollMapper.new()
	m._build(times, mults)
	return m


func _build(times: PackedFloat64Array, mults: PackedFloat64Array) -> void:
	_seg_time = times
	_seg_mult = mults
	_seg_pos.resize(times.size())
	var pos: float = 0.0
	for i in times.size():
		if i > 0:
			pos += (times[i] - times[i - 1]) * mults[i - 1]
		_seg_pos[i] = pos


## Distanza percorsa (in "ms a SV 1") al tempo t. Prima del primo segmento si estrapola.
func position_at(t: float) -> float:
	var i: int = _segment(t)
	return _seg_pos[i] + (t - _seg_time[i]) * _seg_mult[i]


## Moltiplicatore di velocità attivo al tempo t.
func multiplier_at(t: float) -> float:
	return _seg_mult[_segment(t)]


func segment_count() -> int:
	return _seg_time.size()


func _segment(t: float) -> int:
	# bsearch(t, false) = numero di segmenti che iniziano a tempo <= t
	return clampi(_seg_time.bsearch(t, false) - 1, 0, _seg_time.size() - 1)


## Tempo a schermo 4K in ms reali (dalla cima alla linea di giudizio) a SV 1.
static func mania_time_on_screen(scroll_speed: float, hit_position: float = 402.0) -> float:
	return MANIA_SCROLL_CONSTANT * (hit_position / 480.0) / clampf(scroll_speed, 1.0, 40.0)


## Velocità del Tamburo (unità 800×600 per ms) al tempo t.
## constant_speed: niente SV e BPM dominante al posto di quello locale.
static func taiko_velocity(b: BeatmapData, t: float, multiplier: float = 1.0, constant_speed: bool = false) -> float:
	var beat_len: float = 500.0
	var sv: float = 1.0
	if constant_speed:
		beat_len = 60000.0 / maxf(1.0, b.dominant_bpm())
	else:
		var red: TimingPointData = b.red_point_at(t)
		if red != null:
			beat_len = red.beat_length
		sv = b.sv_at(t)
	return TAIKO_BASE_PER_BEAT * b.slider_multiplier * sv * multiplier / maxf(1.0, beat_len)


## Tempi delle barline: dai punti rossi, una ogni beat_length × meter fino al punto rosso
## successivo (o a end_ms). Sezioni con battute più corte di 50 ms vengono saltate.
static func barline_times(b: BeatmapData, end_ms: float, max_count: int = 20000) -> PackedFloat64Array:
	var out := PackedFloat64Array()
	var reds: Array[TimingPointData] = []
	for tp in b.timing_points:
		if tp.uninherited and tp.beat_length > 0.0:
			reds.append(tp)
	for i in reds.size():
		var start: float = reds[i].time_ms
		var stop: float = reds[i + 1].time_ms if i + 1 < reds.size() else end_ms
		var step: float = reds[i].beat_length * maxi(1, reds[i].meter)
		if step < 50.0:
			continue
		var t: float = start
		while t < stop - 1.0 and out.size() < max_count:
			out.append(t)
			t += step
	return out
