## Matematica del grafico di densità scorribile (logica pura, testata):
## conversione posizione orizzontale ↔ tempo della mappa e NPS locale scalato dal rate.
## I tempi restano nella scala della MAPPA (rate 1,0): il rate cambia solo i numeri mostrati
## (NPS × rate, durata ÷ rate), senza riparsare niente.
class_name DensityGraphMath
extends RefCounted


## Posizione x (0..width) → tempo in ms, limitato all'intervallo [start_ms, end_ms].
static func x_to_time(x: float, width: float, start_ms: float, end_ms: float) -> float:
	if width <= 0.0:
		return start_ms
	var f: float = clampf(x / width, 0.0, 1.0)
	return start_ms + f * (end_ms - start_ms)


## Tempo in ms → posizione x (0..width), limitata ai bordi.
static func time_to_x(t_ms: float, width: float, start_ms: float, end_ms: float) -> float:
	var span: float = end_ms - start_ms
	if span <= 0.0:
		return 0.0
	return clampf((t_ms - start_ms) / span, 0.0, 1.0) * width


## NPS mostrato al tempo t: NPS del bucket × rate (a 1,5× le note arrivano 1,5 volte più fitte).
static func nps_at(d: ChartDensityData, t_ms: float, rate: float, is_taiko: bool) -> float:
	if d == null or d.bucket_count <= 0:
		return 0.0
	return d.total_nps(d.bucket_at(t_ms), is_taiko) * rate


## Tempo reale (quello che sente il giocatore) di un istante della mappa al rate dato.
static func real_time(t_ms: float, rate: float) -> float:
	return t_ms / maxf(0.01, rate)


## Colore del gradiente di intensità: da accento 4K (calmo) a oro e rosso (picco).
## f = 0..1 (NPS / picco).
static func intensity_color(f: float) -> Color:
	f = clampf(f, 0.0, 1.0)
	if f < 0.5:
		return Palette.ACCENT_MANIA.lerp(Palette.ACCENT_GOLD, f * 2.0)
	return Palette.ACCENT_GOLD.lerp(Palette.ACCENT_DON, (f - 0.5) * 2.0)
