## Statistica robusta per la calibrazione dell'offset (logica pura, testata).
##
## Ingresso: gli scarti dei tocchi rispetto ai battiti (ms, positivo = tocco in ritardo).
## Procedura (scelta perché resiste ai tocchi sbagliati senza buttare via quelli buoni):
##  1. mediana m: il centro dei tocchi, non spostato da pochi valori assurdi;
##  2. σ_MAD = 1,4826 × mediana(|x − m|): la dispersione "robusta" (per dati gaussiani vale σ);
##  3. outlier = tocchi più lontani di max(2,5 σ_MAD, 15 ms) dalla mediana (tocco doppio, battito
##     saltato, distrazione); il minimo di 15 ms evita di scartare tutto quando i tocchi sono
##     quasi identici;
##  4. sugli inlier: media troncata al 10% (si tolgono il 10% più basso e il 10% più alto), più
##     precisa della mediana e quasi altrettanto robusta;
##  5. intervallo di confidenza al 95% della media troncata (Tukey–McLaughlin: varianza
##     winsorizzata e t di Student con n − 2g − 1 gradi di libertà);
##  6. affidabile se inlier ≥ 12, σ_MAD ≤ 18 ms e semi-ampiezza dell'IC ≤ 10 ms; altrimenti il
##     motivo (in italiano) dice al giocatore cosa non va e la calibrazione va ripetuta.
## Il valore da salvare è Estimate.offset_ms (media troncata degli inlier).
class_name CalibrationStats
extends RefCounted

const MAD_TO_SIGMA := 1.4826
const OUTLIER_SIGMAS := 2.5
const OUTLIER_MIN_MS := 15.0
const TRIM_FRACTION := 0.1
const MIN_INLIERS := 12
const MAX_SIGMA_MS := 18.0
const MAX_CI_MS := 10.0
## Un tocco appartiene al battito più vicino solo se lo scarto è in (−250, +250] ms.
const BEAT_WINDOW_MS := 250.0
## Battiti iniziali ignorati (servono per entrare nel ritmo).
const DEFAULT_DISCARD_BEATS := 4

## t di Student a due code al 95% per 1..30 gradi di libertà.
const _T95: Array[float] = [12.706, 4.303, 3.182, 2.776, 2.571, 2.447, 2.365, 2.306, 2.262, 2.228,
		2.201, 2.179, 2.160, 2.145, 2.131, 2.120, 2.110, 2.101, 2.093, 2.086,
		2.080, 2.074, 2.069, 2.064, 2.060, 2.056, 2.052, 2.048, 2.045, 2.042]


## Risultato della stima.
class Estimate:
	extends RefCounted
	## Valore consigliato (media troncata degli inlier), ms.
	var offset_ms: float = 0.0
	var median_ms: float = 0.0
	var mad_sigma_ms: float = 0.0
	## Semi-ampiezza dell'intervallo di confidenza al 95% (ms): offset_ms ± questo.
	var ci95_half_ms: float = INF
	var sample_count: int = 0
	var inlier_count: int = 0
	var outlier_count: int = 0
	var inliers: PackedFloat64Array = PackedFloat64Array()
	var is_reliable: bool = false
	## Spiegazione per il giocatore (italiano).
	var reason: String = ""


## Stima robusta dagli scarti (ms). NAN e infiniti vengono ignorati.
static func compute(deltas_ms: PackedFloat64Array) -> Estimate:
	var e := Estimate.new()
	var x := PackedFloat64Array()
	for d in deltas_ms:
		if is_finite(d):
			x.append(d)
	e.sample_count = x.size()
	if x.is_empty():
		e.reason = "Nessun tocco registrato: tocca a tempo con il battito."
		return e
	e.median_ms = median(x)
	e.mad_sigma_ms = mad_sigma(x, e.median_ms)
	var limit: float = maxf(OUTLIER_SIGMAS * e.mad_sigma_ms, OUTLIER_MIN_MS)
	for v in x:
		if absf(v - e.median_ms) <= limit:
			e.inliers.append(v)
	e.inlier_count = e.inliers.size()
	e.outlier_count = e.sample_count - e.inlier_count
	e.offset_ms = trimmed_mean(e.inliers, TRIM_FRACTION)
	e.ci95_half_ms = trimmed_mean_ci95(e.inliers, TRIM_FRACTION)
	if e.inlier_count < MIN_INLIERS:
		e.reason = "Troppo pochi tocchi validi (%d su %d, ne servono almeno %d): ripeti seguendo ogni battito." % [
				e.inlier_count, e.sample_count, MIN_INLIERS]
	elif e.mad_sigma_ms > MAX_SIGMA_MS:
		e.reason = "Tocchi troppo irregolari (dispersione %d ms, massimo %d): ripeti con calma, ascoltando il battito." % [
				roundi(e.mad_sigma_ms), roundi(MAX_SIGMA_MS)]
	elif e.ci95_half_ms > MAX_CI_MS:
		e.reason = "Stima poco precisa (±%d ms, massimo ±%d): ripeti la prova." % [roundi(e.ci95_half_ms), roundi(MAX_CI_MS)]
	else:
		e.is_reliable = true
		e.reason = "Stima affidabile: %+d ms (±%d ms), %d tocchi usati su %d." % [
				roundi(e.offset_ms), maxi(1, roundi(e.ci95_half_ms)), e.inlier_count, e.sample_count]
	return e


## Associa ogni tocco al battito più vicino (scarto in (−250, +250]) e restituisce gli scarti.
## I primi `discard_beats` battiti sono ignorati; ogni battito conta una volta sola (primo tocco).
## taps_ms e beats_ms nello stesso tempo (es. SongClock.raw_time_ms()); beats_ms ordinati.
static func taps_to_deltas(taps_ms: PackedFloat64Array, beats_ms: PackedFloat64Array,
		discard_beats: int = DEFAULT_DISCARD_BEATS) -> PackedFloat64Array:
	var out := PackedFloat64Array()
	if beats_ms.is_empty():
		return out
	var used: Dictionary = {}
	for tap in taps_ms:
		var best: int = _nearest_index(beats_ms, tap)
		var d: float = tap - beats_ms[best]
		if d <= -BEAT_WINDOW_MS or d > BEAT_WINDOW_MS:
			continue
		if best < discard_beats or used.has(best):
			continue
		used[best] = true
		out.append(d)
	return out


## Ritardo più piccolo ammesso per la fase d'ascolto: chi segue un battito lo anticipa un po'.
const LATENCY_MIN_MS := -100.0


## Scarti della fase d'ascolto, quando il ritardo può superare mezzo battito.
##
## Con un battito ogni 500 ms un ritardo di 250 cade a metà fra due battiti: «il più vicino» diventa
## un tiro a sorte e sopra 250 esce il valore meno 500 (260 diventava −240). Qui prima si trova la
## fase comune dei tocchi con la media circolare, che non ha un punto di taglio; poi la si legge come
## ritardo fra −100 e +400 ms, l'intervallo possibile per un telefono o delle cuffie Bluetooth.
static func latency_deltas(taps_ms: PackedFloat64Array, beats_ms: PackedFloat64Array,
		discard_beats: int = DEFAULT_DISCARD_BEATS) -> PackedFloat64Array:
	var out := PackedFloat64Array()
	if beats_ms.size() < 2 or taps_ms.is_empty():
		return out
	var period: float = beats_ms[1] - beats_ms[0]
	var sum := Vector2.ZERO
	for tap in taps_ms:
		sum += Vector2.from_angle((tap - beats_ms[0]) / period * TAU)
	var center: float = LATENCY_MIN_MS + fposmod(sum.angle() / TAU * period - LATENCY_MIN_MS, period)
	var shifted := PackedFloat64Array()
	for tap in taps_ms:
		shifted.append(tap - center)
	for d in taps_to_deltas(shifted, beats_ms, discard_beats):
		out.append(d + center)
	return out


# ------------------------------------------------------------------ statistiche di base

static func median(values: PackedFloat64Array) -> float:
	if values.is_empty():
		return 0.0
	var v: PackedFloat64Array = values.duplicate()
	v.sort()
	var n: int = v.size()
	return v[n / 2] if n % 2 == 1 else (v[n / 2 - 1] + v[n / 2]) * 0.5


## σ robusta: 1,4826 × mediana delle distanze dalla mediana.
static func mad_sigma(values: PackedFloat64Array, center: float) -> float:
	var dev := PackedFloat64Array()
	for v in values:
		dev.append(absf(v - center))
	return MAD_TO_SIGMA * median(dev)


## Numero di valori tolti da ciascuna coda per la media troncata.
static func trim_count(n: int, fraction: float) -> int:
	return int(floor(float(n) * fraction))


## Media dopo aver tolto la frazione più bassa e quella più alta.
static func trimmed_mean(values: PackedFloat64Array, fraction: float) -> float:
	if values.is_empty():
		return 0.0
	var v: PackedFloat64Array = values.duplicate()
	v.sort()
	var g: int = trim_count(v.size(), fraction)
	var s: float = 0.0
	for i in range(g, v.size() - g):
		s += v[i]
	return s / float(v.size() - 2 * g)


## Semi-ampiezza dell'IC al 95% della media troncata (Tukey–McLaughlin). INF se n < 3.
static func trimmed_mean_ci95(values: PackedFloat64Array, fraction: float) -> float:
	var n: int = values.size()
	if n < 3:
		return INF
	var v: PackedFloat64Array = values.duplicate()
	v.sort()
	var g: int = trim_count(n, fraction)
	# winsorizzazione: le code tolte vengono sostituite dal valore estremo rimasto
	var w: PackedFloat64Array = v.duplicate()
	for i in g:
		w[i] = v[g]
		w[n - 1 - i] = v[n - 1 - g]
	var mean: float = 0.0
	for x in w:
		mean += x / n
	var acc: float = 0.0
	for x in w:
		acc += (x - mean) * (x - mean)
	var s_w: float = sqrt(acc / float(n - 1))
	var se: float = s_w / ((1.0 - 2.0 * float(g) / float(n)) * sqrt(float(n)))
	return t_critical_95(n - 2 * g - 1) * se


## t di Student a due code al 95% (tabella fino a 30, poi interpolazione verso 1,96).
static func t_critical_95(df: int) -> float:
	if df < 1:
		return INF
	if df <= _T95.size():
		return _T95[df - 1]
	if df <= 40:
		return lerpf(2.042, 2.021, float(df - 30) / 10.0)
	if df <= 60:
		return lerpf(2.021, 2.000, float(df - 40) / 20.0)
	if df <= 120:
		return lerpf(2.000, 1.980, float(df - 60) / 60.0)
	return 1.960


static func _nearest_index(sorted_values: PackedFloat64Array, x: float) -> int:
	var i: int = sorted_values.bsearch(x)
	if i <= 0:
		return 0
	if i >= sorted_values.size():
		return sorted_values.size() - 1
	return i if absf(sorted_values[i] - x) < absf(x - sorted_values[i - 1]) else i - 1
