## Mappa sintetica per la calibrazione: una nota per battito del metronomo (logica pura).
## Va data ai playfield veri (ManiaPlayfield / TaikoPlayfield) insieme alla traccia di
## CalibrationTrack: i battiti della traccia e le note di questa mappa cadono negli STESSI istanti
## (beat_times_ms), così audio, note e tocchi si confrontano sullo stesso SongClock.
class_name CalibrationChart
extends RefCounted

const BPM := 120.0
## 120 BPM = un battito ogni 500 ms.
const BEAT_INTERVAL_MS := 500.0
## Primo battito a 1 s: il player che parte non taglia mai l'attacco del primo click.
const FIRST_BEAT_MS := 1000.0
const DURATION_MS := 60000.0
const BEATS_PER_BAR := 4


## Istanti dei battiti (ms di brano) da first_ms a duration_ms escluso.
static func beat_times_ms(duration_ms: float = DURATION_MS, interval_ms: float = BEAT_INTERVAL_MS,
		first_ms: float = FIRST_BEAT_MS) -> PackedFloat64Array:
	var out := PackedFloat64Array()
	var t: float = first_ms
	var i: int = 0
	while t < duration_ms:
		out.append(t)
		i += 1
		t = first_ms + float(i) * interval_ms  # niente somme ripetute: nessun errore accumulato
	return out


## BeatmapData con una nota per battito.
##  mode: BeatmapData.Mode.MANIA (4K) o BeatmapData.Mode.TAIKO (Tamburo, colpi al centro)
##  column: 4K, colonna fissa 0..lanes−1, oppure −1 = colonne a giro (0, 1, 2, 3, 0, ...)
static func make_beatmap(mode: int, duration_ms: float = DURATION_MS, interval_ms: float = BEAT_INTERVAL_MS,
		first_ms: float = FIRST_BEAT_MS, lanes: int = 4, column: int = -1) -> BeatmapData:
	var b := BeatmapData.new()
	b.mode = BeatmapData.Mode.TAIKO if mode == BeatmapData.Mode.TAIKO else BeatmapData.Mode.MANIA
	b.title = "Calibrazione"
	b.artist = "Ritmo4K"
	b.creator = "Ritmo4K"
	b.version = "Metronomo %d BPM" % roundi(60000.0 / interval_ms)
	b.circle_size = float(lanes)
	b.overall_difficulty = 5.0
	b.hp_drain = 0.0
	var tp := TimingPointData.new()
	tp.time_ms = first_ms
	tp.beat_length = interval_ms
	tp.meter = BEATS_PER_BAR
	tp.uninherited = true
	b.timing_points.append(tp)
	var beats: PackedFloat64Array = beat_times_ms(duration_ms, interval_ms, first_ms)
	for i in beats.size():
		var o := HitObjectData.new()
		o.time_ms = roundi(beats[i])
		if b.mode == BeatmapData.Mode.TAIKO:
			o.kind = HitObjectData.Kind.TAIKO_HIT
			o.column = -1
			o.is_kat = false  # centro
		else:
			o.kind = HitObjectData.Kind.NOTE
			o.column = (i % lanes) if column < 0 else clampi(column, 0, lanes - 1)
		b.hit_objects.append(o)
	b.sort_and_reindex()
	return b
