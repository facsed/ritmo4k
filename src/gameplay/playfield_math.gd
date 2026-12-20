## Matematica pura dei playfield (nessun nodo, testabile): geometria dei fotogrammi dell'atlas,
## ripetizione dei corpi delle note lunghe, finestre attive sugli indici ordinati, fotogrammi
## delle animazioni.
##
## FOTOGRAMMI DELL'ATLAS
## Nell'atlas ogni immagine è salvata "rifilata" (senza i bordi trasparenti) e, per i corpi LN
## altissimi, anche senza la fascia trasparente in alto (taglio Percy). Il layout però ragiona
## sull'immagine INTERA (com'era nel file). Per disegnare serve quindi sapere quale frazione
## dell'immagine intera occupano i pixel salvati: content_frac(). Esempio: un'immagine 100×50 con
## 10 px trasparenti a sinistra e in alto, salvata come 80×30 → frazione (0,1; 0,2; 0,8; 0,6).
class_name PlayfieldMath
extends RefCounted

## Modulazione del corpo LN per stato (ObjectState): in arrivo, tenuto (più chiaro), mancato o
## rilasciato in anticipo (scurito e semitrasparente, così si capisce subito che è "perso").
const BODY_TINT_PENDING := Color(1.0, 1.0, 1.0, 1.0)
const BODY_TINT_HOLDING := Color(1.12, 1.12, 1.12, 1.0)
const BODY_TINT_MISSED := Color(0.45, 0.45, 0.45, 0.65)
## Skin importata (LegacyBodyPiece.cs / LegacyHoldNoteTailPiece.cs): nessuna tinta mentre si
## tiene; mancata o rilasciata in anticipo = grigio scuro opaco (169/255), senza trasparenza.
const BODY_TINT_LEGACY_MISSED := Color(169.0 / 255.0, 169.0 / 255.0, 169.0 / 255.0, 1.0)
## Larghezza del corpo a capsula della skin integrata rispetto alla testa.
const BUILTIN_BODY_RATIO := 0.6


## Colore con cui modulare corpo e coda di una LN nello stato dato (Ruleset.ObjectState).
static func ln_body_tint(state: int) -> Color:
	match state:
		1:  # HOLDING
			return BODY_TINT_HOLDING
		3:  # MISSED (anche rilascio anticipato)
			return BODY_TINT_MISSED
	return BODY_TINT_PENDING


## Tinta di corpo e coda per le skin importate (vedi BODY_TINT_LEGACY_MISSED).
static func ln_body_tint_legacy(state: int) -> Color:
	return BODY_TINT_LEGACY_MISSED if state == 3 else Color.WHITE


## Estremi verticali del corpo di una LN: dal CENTRO della testa al CENTRO della coda.
## y_head / y_tail sono le quote dei due estremi (dove la nota "tocca" la linea); head_off e
## tail_off sono le distanze tra quota e centro del disegno (metà altezza per le immagini
## appoggiate sulla quota, 0 per forme già centrate o per code vuote/assenti).
## La testa sta dal lato della linea rispetto alla sua quota, la coda dal lato OPPOSTO (oltre la
## quota del rilascio, come DrawableHoldNote.cs: il corpo è alto "distanza − metà testa + metà
## coda"). Così le due estremità rettangolari del corpo restano sotto testa e coda e non
## spuntano dalla loro sagoma. Restituisce (y lato testa, y lato coda); il corpo va disegnato
## solo se ln_body_visible() (una LN cortissima ha i due centri "invertiti").
static func ln_body_span(y_head: float, head_off: float, y_tail: float, tail_off: float, upscroll: bool) -> Vector2:
	if upscroll:
		return Vector2(y_head + head_off, y_tail + tail_off)
	return Vector2(y_head - head_off, y_tail - tail_off)


## Rettangolo (immagine intera) della coda di una LN alta h: parte dalla quota del rilascio e si
## estende ALLONTANANDOSI dalla linea (verso l'alto con lo scorrimento verso il basso).
static func ln_tail_rect(x: float, w: float, y_tail: float, h: float, upscroll: bool) -> Rect2:
	return Rect2(x, y_tail if upscroll else y_tail - h, w, h)


## True se il corpo ha lunghezza positiva (la testa sta più vicina alla linea della coda).
static func ln_body_visible(span: Vector2, upscroll: bool) -> bool:
	return span.y - span.x > 0.5 if upscroll else span.x - span.y > 0.5


## Dimensione logica (pixel SD) dell'immagine INTERA di un fotogramma, Percy compreso.
## Per un corpo Percy l'altezza è quella del file originale (fascia trasparente inclusa):
## i pixel originali valgono texel_scale / y_scale unità SD in verticale.
static func full_size(f: SkinFrame) -> Vector2:
	if f == null:
		return Vector2.ZERO
	if not f.percy.is_empty():
		var ys: float = maxf(0.0001, float(f.percy.get("y_scale", 1.0)))
		return Vector2(f.source_size.x * f.texel_scale, float(f.percy.get("orig_h", f.source_size.y)) * f.texel_scale / ys)
	return Vector2(f.source_size) * f.texel_scale


## Frazione (0..1) dell'immagine intera coperta dai pixel salvati nella regione dell'atlas.
static func content_frac(f: SkinFrame) -> Rect2:
	if f == null or f.source_size.x <= 0 or f.source_size.y <= 0:
		return Rect2(0, 0, 1, 1)
	var sw: float = float(f.source_size.x)
	var sh: float = float(f.source_size.y)
	var fx: float = f.offset.x / sw
	var fw: float = f.region.size.x / sw
	var fy: float = f.offset.y / sh
	var fh: float = f.region.size.y / sh
	if not f.percy.is_empty():
		# righe salvate = righe originali [cut_px, orig_h], ciascuna vale y_scale righe originali
		var oh: float = maxf(1.0, float(f.percy.get("orig_h", sh)))
		var ys: float = float(f.percy.get("y_scale", 1.0))
		var cut: float = float(f.percy.get("cut_px", 0))
		fy = (cut + f.offset.y * ys) / oh
		fh = (f.region.size.y * ys) / oh
	return Rect2(fx, fy, fw, fh)


## Frazione ribaltata (specchio dentro 0..1) in orizzontale e/o verticale.
static func flip_frac(r: Rect2, flip_h: bool, flip_v: bool) -> Rect2:
	var out: Rect2 = r
	if flip_h:
		out.position.x = 1.0 - r.position.x - r.size.x
	if flip_v:
		out.position.y = 1.0 - r.position.y - r.size.y
	return out


## Rettangolo di destinazione dei soli pixel salvati, dato il rettangolo dell'immagine intera.
## Con flip la frazione viene specchiata (il ribaltamento dei pixel lo fa il chiamante con le
## dimensioni negative: vedi flipped()).
static func content_dest(f: SkinFrame, full_dst: Rect2, flip_h: bool = false, flip_v: bool = false) -> Rect2:
	var fr: Rect2 = flip_frac(content_frac(f), flip_h, flip_v)
	return Rect2(full_dst.position + fr.position * full_dst.size, fr.size * full_dst.size)


## Regione sorgente per una fascia verticale [v0, v1] (frazioni dell'immagine INTERA, 0 = in
## alto nel file). Restituisce la regione in pixel della pagina e, in dst_frac_out (x = inizio,
## y = fine), quale parte della fascia è effettivamente coperta da pixel salvati.
## Regione vuota (size.y <= 0) se nella fascia non ci sono pixel salvati.
static func band_source(f: SkinFrame, v0: float, v1: float, dst_frac_out: PackedFloat32Array) -> Rect2:
	var c: Rect2 = content_frac(f)
	var a: float = maxf(v0, c.position.y)
	var b: float = minf(v1, c.end.y)
	if dst_frac_out.size() < 2:
		dst_frac_out.resize(2)
	if b <= a or v1 <= v0 or c.size.y <= 0.0:
		dst_frac_out[0] = 0.0
		dst_frac_out[1] = 0.0
		return Rect2(0, 0, 0, 0)
	dst_frac_out[0] = (a - v0) / (v1 - v0)
	dst_frac_out[1] = (b - v0) / (v1 - v0)
	var rh: float = float(f.region.size.y)
	var y0: float = f.region.position.y + (a - c.position.y) / c.size.y * rh
	var y1: float = f.region.position.y + (b - c.position.y) / c.size.y * rh
	return Rect2(f.region.position.x, y0, f.region.size.x, y1 - y0)


## Rettangolo con larghezza/altezza negative = disegno ribaltato in draw_texture_rect_region.
## Il renderer di Godot, con una dimensione negativa, attiva il flag di ribaltamento e usa il
## valore assoluto partendo dalla stessa posizione: quindi la posizione resta quella del bordo
## sinistro/alto e cambia solo il segno.
static func flipped(r: Rect2, flip_h: bool, flip_v: bool) -> Rect2:
	var out: Rect2 = r
	if flip_h:
		out.size.x = -r.size.x
	if flip_v:
		out.size.y = -r.size.y
	return out


# ------------------------------------------------------------------ corpi LN ripetuti

## Divide il corpo [top, bottom] in pezzi alti tile_h. anchor_top = true: un pezzo intero parte
## dal bordo alto e l'ultimo (in basso) è tagliato; false: il pezzo intero è in basso.
## Scrive in out quattro numeri per pezzo: y0, y1 (schermo) e v0, v1 (frazione dell'immagine,
## 0 = riga alta del file). Restituisce il numero di pezzi. Nessuna allocazione se out ha già
## abbastanza spazio. max_tiles limita i casi estremi (corpo lunghissimo, immagine bassissima).
## clip_top / clip_bottom: parte visibile dello schermo. I pezzi fuori non si generano, ma la
## "fase" della ripetizione resta ancorata al bordo scelto (con NoteBodyStyle 1 il disegno resta
## solidale alla coda anche mentre la testa ferma sulla linea accorcia il corpo). Senza questo
## taglio una LN di parecchi secondi supererebbe max_tiles e il corpo finirebbe "mozzato".
static func tile_segments(top: float, bottom: float, tile_h: float, anchor_top: bool,
		out: PackedFloat32Array, max_tiles: int = 256, clip_top: float = -INF, clip_bottom: float = INF) -> int:
	if bottom <= top or tile_h <= 0.01:
		return 0
	# indice del primo pezzo che tocca la zona visibile, contato dal bordo di ancoraggio
	var first: int = 0
	if anchor_top and clip_top > top:
		first = int(floor((clip_top - top) / tile_h))
	elif not anchor_top and clip_bottom < bottom:
		first = int(floor((bottom - clip_bottom) / tile_h))
	var vis_top: float = maxf(top, clip_top)
	var vis_bottom: float = minf(bottom, clip_bottom)
	if vis_bottom <= vis_top:
		return 0
	var total: int = int(ceil((bottom - top) / tile_h - 0.0001))
	var last: int = total
	if anchor_top:
		last = mini(total, int(ceil((vis_bottom - top) / tile_h - 0.0001)))
	else:
		last = mini(total, int(ceil((bottom - vis_top) / tile_h - 0.0001)))
	var n: int = clampi(last - first, 0, max_tiles)
	if out.size() < n * 4:
		out.resize(n * 4)
	for k in n:
		var i: int = first + k
		var y0: float
		var y1: float
		var v0: float = 0.0
		var v1: float = 1.0
		if anchor_top:
			y0 = top + i * tile_h
			y1 = minf(bottom, y0 + tile_h)
			v1 = (y1 - y0) / tile_h
		else:
			y1 = bottom - i * tile_h
			y0 = maxf(top, y1 - tile_h)
			v0 = 1.0 - (y1 - y0) / tile_h
		out[k * 4] = y0
		out[k * 4 + 1] = y1
		out[k * 4 + 2] = v0
		out[k * 4 + 3] = v1
	return n


## Il corpo va ripetuto partendo dal bordo alto dello schermo? NoteBodyStyle 1 = la ripetizione
## parte dalla coda, 2 = dalla testa; la coda sta in alto con lo scorrimento verso il basso.
static func body_anchor_top(style: int, upscroll: bool) -> bool:
	var from_tail: bool = style == ManiaSkinSpec.BodyStyle.REPEAT_TOP
	var tail_on_top: bool = not upscroll
	return from_tail == tail_on_top


# ------------------------------------------------------------------ finestre attive

## Massimo progressivo: out[i] = max(values[0..i]). Serve per la finestra sulle fini degli
## oggetti (una nota lunga iniziata prima può finire dopo una nota breve successiva).
static func prefix_max(values: PackedFloat64Array) -> PackedFloat64Array:
	var out := PackedFloat64Array()
	out.resize(values.size())
	var m: float = -INF
	for i in values.size():
		m = maxf(m, values[i])
		out[i] = m
	return out


## Indici [x, y) degli oggetti che possono essere visibili fra from e to: inizio <= to e fine
## (massimo progressivo) >= from. starts deve essere crescente. Due ricerche binarie, nessuno
## stato: funziona allo stesso modo dopo un salto indietro (seek, loop A–B) o in avanti.
## Conservativa come Ruleset.get_visible_range: dentro possono esserci oggetti brevi già finiti.
static func visible_range(starts: PackedFloat64Array, end_prefix: PackedFloat64Array, from: float, to: float) -> Vector2i:
	var lo: int = end_prefix.bsearch(from, true)   # primo con fine-max >= from
	var hi: int = starts.bsearch(to, false)        # primo con inizio > to
	return Vector2i(lo, maxi(lo, hi))


# ------------------------------------------------------------------ animazioni

## Fotogramma di un elemento dopo elapsed_ms dall'inizio della sua animazione (0 se statico o assente).
static func frame_at(e: SkinElement, elapsed_ms: float) -> int:
	if e == null:
		return 0
	return e.frame_index_at(elapsed_ms)


## Tempi delle skin importate, verificati sul sorgente di riferimento (ppy/osu, riscritti):
## - LegacyKeyArea.cs: l'immagine del tasto premuto resta 80 ms dopo il rilascio (FADE_IN_DURATION
##   di LegacyHitExplosion.cs);
## - LegacyHitExplosion.cs: lampo LightingN additivo, compare da 0 in 80 ms e sparisce in 120 ms;
## - LegacyManiaJudgementPiece.cs: giudizio 20 ms di comparsa, 160 fermo, 40 di uscita; scala
##   0,8→1 (40 ms), poi 0,85→0,7 (40 ms), ferma, infine →0,4 negli ultimi 40 ms; il "mancato"
##   parte da 1,2 e torna a 1 in 100 ms con una piccola rotazione casuale (±5,73°).
const KEY_RELEASE_HOLD_MS := 80.0
const LIGHTING_FADE_IN_MS := 80.0
const LIGHTING_FADE_OUT_MS := 120.0
const LEGACY_JUDGEMENT_MS := 220.0
const LEGACY_MISS_TILT_DEG := 5.73


## Il tasto va disegnato "premuto"? Sì se è giù o se è stato rilasciato da meno di 80 ms.
static func key_down_visible(down: bool, since_release_ms: float) -> bool:
	return down or (since_release_ms >= 0.0 and since_release_ms < KEY_RELEASE_HOLD_MS)


## Alfa del lampo LightingN dopo age_ms dal colpo (0 dopo 200 ms).
static func lighting_n_alpha(age_ms: float) -> float:
	if age_ms < 0.0:
		return 0.0
	if age_ms < LIGHTING_FADE_IN_MS:
		return age_ms / LIGHTING_FADE_IN_MS
	return clampf(1.0 - (age_ms - LIGHTING_FADE_IN_MS) / LIGHTING_FADE_OUT_MS, 0.0, 1.0)


## Alfa di un giudizio della skin importata dopo age_ms.
static func legacy_judgement_alpha(age_ms: float) -> float:
	if age_ms < 0.0 or age_ms >= LEGACY_JUDGEMENT_MS:
		return 0.0
	if age_ms < 20.0:
		return 1.0 - pow(1.0 - age_ms / 20.0, 2.0)   # uscita morbida (Easing.Out)
	if age_ms < 180.0:
		return 1.0
	var t: float = (age_ms - 180.0) / 40.0
	return 1.0 - t * t                               # Easing.In


## Scala di un giudizio della skin importata dopo age_ms (miss: rimbalzo da 1,2).
static func legacy_judgement_scale(age_ms: float, miss: bool) -> float:
	if miss:
		var tm: float = clampf(age_ms / 100.0, 0.0, 1.0)
		return lerpf(1.2, 1.0, 1.0 - pow(1.0 - tm, 2.0))
	if age_ms < 40.0:
		return lerpf(0.8, 1.0, maxf(0.0, age_ms) / 40.0)
	if age_ms < 80.0:
		return lerpf(0.85, 0.7, (age_ms - 40.0) / 40.0)
	if age_ms < 180.0:
		return 0.7
	var t: float = clampf((age_ms - 180.0) / 40.0, 0.0, 1.0)
	return lerpf(0.7, 0.4, t * t)


## Rotazione (gradi) di un "mancato": angolo pseudo-casuale ma riproducibile dal seme, raggiunto
## in 100 ms.
static func legacy_miss_rotation(age_ms: float, seed_value: int) -> float:
	var r: float = float(absi(seed_value * 1103515245 + 12345) % 10000) / 10000.0
	var target: float = lerpf(-LEGACY_MISS_TILT_DEG, LEGACY_MISS_TILT_DEG, r)
	var t: float = clampf(age_ms / 100.0, 0.0, 1.0)
	return target * (1.0 - pow(1.0 - t, 2.0))


## Alfa di un effetto che sfuma in uscita negli ultimi fade_ms della durata (1 prima).
static func fade_out(elapsed_ms: float, duration_ms: float, fade_ms: float) -> float:
	if elapsed_ms >= duration_ms:
		return 0.0
	var left: float = duration_ms - elapsed_ms
	return clampf(left / maxf(0.001, fade_ms), 0.0, 1.0)


static func has_body_cap(f: SkinFrame) -> bool:
	return f.percy.get("flat", false)


static func intro_target(first: float, now: float, rate: float) -> float:
	if rate <= 0 or first < 4000 * rate or first - now < 3500 * rate:
		return -1
	return first - 2200 * rate
