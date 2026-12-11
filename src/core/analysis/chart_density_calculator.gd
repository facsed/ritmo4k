## Calcola il grafico di densità (stile "chord density graph").
## Interfaccia CONGELATA: compute(b, buckets). Proprietario: Agent A.
##
## L'intervallo prima nota -> fine ultima nota è diviso in bucket_count colonne uguali.
## 4K: ogni accordo (note con lo stesso istante, tolleranza CHORD_TOLERANCE_MS) finisce nello strato
##     della sua dimensione (0 = singole/stream, 1 = jump, 2 = hand, 3 = quad) e aggiunge le sue note
##     agli NPS (note al secondo) del bucket. Impilando gli strati si ottiene l'NPS totale.
## Tamburo: layers[0] = NPS dei colpi, layers[1] = NPS dei cambi colore centro<->bordo;
##     kiai[i] = 1 nei bucket in Kiai; specials[i] = 1 dove c'è un rullo o una girandola.
## Rate: scaled_for_rate() cambia asse e NPS senza ricalcolare (NPS_eff = NPS × rate).
class_name ChartDensityCalculator
extends RefCounted

const DEFAULT_BUCKETS := 160
## Note più vicine di così sono considerate lo stesso accordo.
const CHORD_TOLERANCE_MS := 1


static func compute(b: BeatmapData, bucket_count: int = DEFAULT_BUCKETS) -> ChartDensityData:
	var d := ChartDensityData.new()
	bucket_count = maxi(1, bucket_count)
	d.bucket_count = bucket_count
	d.start_ms = b.first_object_time_ms()
	d.end_ms = maxi(d.start_ms + 1, b.last_object_end_ms())
	var is_taiko: bool = b.mode == BeatmapData.Mode.TAIKO
	var n_layers: int = 2 if is_taiko else 4
	for k in n_layers:
		var l := PackedFloat32Array()
		l.resize(bucket_count)
		d.layers.append(l)
	d.kiai.resize(bucket_count)
	d.specials.resize(bucket_count)
	var seconds_per_bucket: float = d.bucket_ms() / 1000.0
	var unit: float = 1.0 / seconds_per_bucket  # una nota in un bucket = questo NPS

	if is_taiko:
		var prev_kat: int = -1
		for o in b.hit_objects:
			var i: int = d.bucket_at(o.time_ms)
			if o.kind == HitObjectData.Kind.TAIKO_HIT:
				d.layers[0][i] += unit
				var k: int = 1 if o.is_kat else 0
				if prev_kat >= 0 and k != prev_kat:
					d.layers[1][i] += unit
				prev_kat = k
			else:
				for j in range(i, d.bucket_at(o.end_time_ms) + 1):
					d.specials[j] = 1.0
	else:
		var objs: Array[HitObjectData] = b.hit_objects
		var i0: int = 0
		while i0 < objs.size():
			var i1: int = i0 + 1
			while i1 < objs.size() and objs[i1].time_ms - objs[i0].time_ms <= CHORD_TOLERANCE_MS:
				i1 += 1
			var size: int = clampi(i1 - i0, 1, 4)
			d.layers[size - 1][d.bucket_at(objs[i0].time_ms)] += (i1 - i0) * unit
			i0 = i1
	# Kiai per entrambe le modalità (in 4K il grafico può ignorarlo)
	for i in bucket_count:
		d.kiai[i] = 1.0 if b.is_kiai_at(d.start_ms + (i + 0.5) * d.bucket_ms()) else 0.0

	_compute_stats(d, is_taiko)
	return d


## Copia del grafico come appare giocando a un certo rate: tempi divisi per il rate (tempo reale),
## NPS moltiplicati per il rate. Nessun ricalcolo sugli oggetti.
static func scaled_for_rate(d: ChartDensityData, rate: float, is_taiko: bool = false) -> ChartDensityData:
	rate = maxf(0.01, rate)
	var c := ChartDensityData.new()
	c.bucket_count = d.bucket_count
	c.start_ms = roundi(d.start_ms / rate)
	c.end_ms = maxi(c.start_ms + 1, roundi(d.end_ms / rate))
	for l in d.layers:
		var nl := PackedFloat32Array()
		nl.resize(l.size())
		for i in l.size():
			nl[i] = l[i] * rate
		c.layers.append(nl)
	c.kiai = d.kiai.duplicate()
	c.specials = d.specials.duplicate()
	_compute_stats(c, is_taiko)
	return c


## NPS totale al tempo t (ms nella scala del grafico).
static func nps_at(d: ChartDensityData, t_ms: float, is_taiko: bool = false) -> float:
	if d.bucket_count <= 0 or t_ms < d.start_ms or t_ms > d.end_ms:
		return 0.0
	return d.total_nps(d.bucket_at(t_ms), is_taiko)


## Bucket con l'NPS più alto (utile come punto di anteprima alternativo).
static func peak_bucket(d: ChartDensityData, is_taiko: bool = false) -> int:
	var best: int = 0
	var best_v: float = -1.0
	for i in d.bucket_count:
		var v: float = d.total_nps(i, is_taiko)
		if v > best_v:
			best_v = v
			best = i
	return best


static func _compute_stats(d: ChartDensityData, is_taiko: bool) -> void:
	var total: float = 0.0
	d.peak_nps = 0.0
	for i in d.bucket_count:
		var v: float = d.total_nps(i, is_taiko)
		d.peak_nps = maxf(d.peak_nps, v)
		total += v
	d.average_nps = total / maxi(1, d.bucket_count)
