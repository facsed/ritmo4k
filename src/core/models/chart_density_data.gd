## Dati del grafico di densità (stile "Chord Density Graph"), calcolati da
## ChartDensityCalculator. Leggeri e serializzabili nella cache della libreria.
## CONTRATTO CONGELATO.
class_name ChartDensityData
extends RefCounted

## Inizio/fine dell'intervallo coperto (ms, rate 1.0): prima nota → fine ultima nota.
var start_ms: int = 0
var end_ms: int = 0
var bucket_count: int = 0

## 4K: layers[k][i] = NPS nel bucket i dovuti ad accordi di dimensione k+1
## (0 = singole/stream, 1 = jump, 2 = hand, 3 = quad). Impilati danno l'NPS totale.
## Tamburo: layers[0] = NPS totale, layers[1] = NPS dei cambi colore centro/bordo.
var layers: Array[PackedFloat32Array] = []
## Tamburo: 1.0 nei bucket in Kiai Time, 0.0 altrove (4K: vuoto o tutti 0).
var kiai: PackedFloat32Array = PackedFloat32Array()
## Tamburo: 1.0 nei bucket con rullo o girandola.
var specials: PackedFloat32Array = PackedFloat32Array()

var peak_nps: float = 0.0
var average_nps: float = 0.0


func bucket_ms() -> float:
	return float(end_ms - start_ms) / maxi(1, bucket_count)


## NPS totale del bucket i (somma degli strati per 4K, strato 0 per il Tamburo).
func total_nps(i: int, is_taiko: bool = false) -> float:
	if layers.is_empty() or i < 0 or i >= bucket_count:
		return 0.0
	if is_taiko:
		return layers[0][i]
	var s: float = 0.0
	for l in layers:
		s += l[i]
	return s


## Bucket che contiene il tempo t (clampato).
func bucket_at(t_ms: float) -> int:
	if bucket_count <= 0:
		return 0
	return clampi(floori((t_ms - start_ms) / bucket_ms()), 0, bucket_count - 1)


func to_dict() -> Dictionary:
	var ls: Array = []
	for l in layers:
		ls.append(Array(l))
	return {"start": start_ms, "end": end_ms, "n": bucket_count, "layers": ls,
			"kiai": Array(kiai), "specials": Array(specials), "peak": peak_nps, "avg": average_nps}


static func from_dict(d: Dictionary) -> ChartDensityData:
	var c := ChartDensityData.new()
	c.start_ms = int(d.get("start", 0))
	c.end_ms = int(d.get("end", 0))
	c.bucket_count = int(d.get("n", 0))
	for l in d.get("layers", []):
		c.layers.append(PackedFloat32Array(l))
	c.kiai = PackedFloat32Array(d.get("kiai", []))
	c.specials = PackedFloat32Array(d.get("specials", []))
	c.peak_nps = float(d.get("peak", 0.0))
	c.average_nps = float(d.get("avg", 0.0))
	return c
