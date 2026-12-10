## Calcola il grafico di densità (NPS per bucket, diviso per dimensione dell'accordo).
## Interfaccia CONGELATA. Versione base dell'Orchestrator; Agent A rifinisce (Tamburo: cambi
## colore, kiai, rulli/girandole) e scrive i test.
class_name ChartDensityCalculator
extends RefCounted

const DEFAULT_BUCKETS := 160


static func compute(b: BeatmapData, bucket_count: int = DEFAULT_BUCKETS) -> ChartDensityData:
	var d := ChartDensityData.new()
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

	if is_taiko:
		var prev_kat: int = -1
		for o in b.hit_objects:
			var i: int = d.bucket_at(o.time_ms)
			if o.kind == HitObjectData.Kind.TAIKO_HIT:
				d.layers[0][i] += 1.0 / seconds_per_bucket
				var k: int = 1 if o.is_kat else 0
				if prev_kat >= 0 and k != prev_kat:
					d.layers[1][i] += 1.0 / seconds_per_bucket
				prev_kat = k
			else:
				for j in range(i, d.bucket_at(o.end_time_ms) + 1):
					d.specials[j] = 1.0
		for i in bucket_count:
			d.kiai[i] = 1.0 if b.is_kiai_at(d.start_ms + (i + 0.5) * d.bucket_ms()) else 0.0
	else:
		# raggruppo gli onset con lo stesso tempo: la dimensione dell'accordo decide lo strato
		var i0: int = 0
		var objs: Array[HitObjectData] = b.hit_objects
		while i0 < objs.size():
			var i1: int = i0
			while i1 < objs.size() and objs[i1].time_ms == objs[i0].time_ms:
				i1 += 1
			var size: int = clampi(i1 - i0, 1, 4)
			d.layers[size - 1][d.bucket_at(objs[i0].time_ms)] += size / seconds_per_bucket
			i0 = i1

	var total: float = 0.0
	for i in bucket_count:
		var v: float = d.total_nps(i, is_taiko)
		d.peak_nps = maxf(d.peak_nps, v)
		total += v
	d.average_nps = total / maxi(1, bucket_count)
	return d
