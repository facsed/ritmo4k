## Layout del playfield 4K per una skin: data la dimensione del playfield restituisce colonne,
## quote (linea di giudizio, luci, giudizi, combo) e la lista degli elementi statici con
## rettangolo, ancora, scala e colore. Le note (che si muovono) hanno funzioni dedicate.
##
## SPAZI DI MISURA
## - skin.ini misura in unità di uno schermo alto 480: px_per_unit = altezza / 480.
## - Le immagini sono pensate per uno schermo alto 768 (1 pixel SD = 1/1,6 unità 480, il
##   "fattore magico" 1,6 di LegacySkin.cs); un pixel @2x vale mezzo pixel SD.
##   Quindi: pixel playfield = pixel SD × altezza / 768.
## - Le dimensioni delle texture passate a compute() (sizes) sono già in pixel SD
##   (SkinElement.logical_size(): @2x dimezzato).
##
## ORDINE DI DISEGNO (z) e regole, dal codice di riferimento ppy/osu
## osu.Game.Rulesets.Mania/Skinning/Legacy/* (riscritte con parole nostre):
##  10 sfondo colonne (Colour#, alfa "raddoppiata") e linee (ColumnLineWidth × 0,74, ColourColumnLine);
##     la linea destra di una colonna c'è solo dalla Version 2.4 (o per l'ultima colonna)
##  20 mania-stage-left / right: alti quanto il playfield, larghi quanto l'immagine, fuori dallo stage
##  25 mania-stage-bottom: in basso al centro, scala 1,6
##  30 mania-stage-light: per colonna, larga come la colonna, bordo inferiore a LightPosition,
##     tinta ColourLight#, visibile quando il tasto è premuto
##  40 mania-stage-hint: larga come lo stage, centrata sulla linea di giudizio, altezza × 0,9 × 1,6025
##  41 linea di giudizio (JudgementLine): spessa 1 pixel SD, ColourJudgementLine, alfa 0,9
##  50 tasti se KeysUnderNotes = 1 (sotto le note)
##  60 corpi LN, 65 code LN, 70 note e teste LN (funzioni note_rect / body_rect / tail_rect)
##  80 tasti se KeysUnderNotes = 0 (sopra le note): larghi come la colonna, alti quanto l'immagine,
##     appoggiati al fondo
##  90 LightingN / LightingL: centrati sulla linea di giudizio, fusione additiva,
##     scala = (LightingNWidth o ColumnWidth) / 30 dalla Version 2.5
## 100 giudizi (mania-hit*) centrati in orizzontale sullo stage a ScorePosition; combo a ComboPosition
## Con lo stage capovolto (UpsideDown o scorrimento verso l'alto) le quote si specchiano
## (y -> altezza - y) e gli elementi con FlipWhenUpsideDown attivo si ribaltano in verticale.
class_name ManiaLayout
extends RefCounted

const KEYS := ManiaSkinSpec.KEYS
const REFERENCE_HEIGHT := 480.0
## Altezza dello schermo per cui sono disegnate le immagini SD.
const SPRITE_REFERENCE_HEIGHT := 768.0
const DEFAULT_COLUMN_WIDTH := 30.0
const LINE_WIDTH_FACTOR := 0.74
const STAGE_BOTTOM_SCALE := 1.6
const STAGE_HINT_Y_SCALE := 0.9 * 1.6025
const JUDGEMENT_LINE_ALPHA := 0.9

var size: Vector2 = Vector2.ZERO
## Pixel del playfield per unità 480 (verticale) e per unità delle larghezze delle colonne.
var px_per_unit: float = 1.0
var px_per_unit_x: float = 1.0
## Pixel del playfield per pixel SD delle immagini.
var px_per_sd: float = 1.0
var upscroll: bool = false
var col_x: PackedFloat32Array = PackedFloat32Array()
var col_w: PackedFloat32Array = PackedFloat32Array()
var stage_rect: Rect2 = Rect2()
## Quote già specchiate se upscroll.
var hit_y: float = 0.0
var light_y: float = 0.0
var score_y: float = 0.0
var combo_y: float = 0.0
## Larghezza (px) usata per calcolare l'altezza delle note.
var note_height_width_px: float = 0.0
## Elementi statici ordinati per z.
var items: Array[SkinDrawItem] = []

var _spec: SkinSpec
var _sizes: Dictionary = {}


## size: dimensione del playfield. sizes: chiave elemento -> dimensione in pixel SD (Vector2);
## un elemento assente significa "disegno procedurale".
## center: true = stage centrato (scelta del gioco), false = parte da ColumnStart.
## width_scale: allarga le colonne (es. 1,5 per il touch) senza cambiare le quote verticali.
## upscroll_mode: -1 = come dice la skin (UpsideDown), 0 = verso il basso, 1 = verso l'alto.
static func compute(spec: SkinSpec, p_size: Vector2, sizes: Dictionary, center: bool = true,
		width_scale: float = 1.0, upscroll_mode: int = -1) -> ManiaLayout:
	var L := ManiaLayout.new()
	L._spec = spec
	L._sizes = sizes
	L.size = p_size
	var m: ManiaSkinSpec = spec.mania
	L.upscroll = m.upside_down if upscroll_mode < 0 else upscroll_mode == 1
	L.px_per_unit = p_size.y / REFERENCE_HEIGHT
	L.px_per_unit_x = L.px_per_unit * maxf(0.01, width_scale)
	L.px_per_sd = p_size.y / SPRITE_REFERENCE_HEIGHT
	# Colonne
	L.col_x.resize(KEYS)
	L.col_w.resize(KEYS)
	var total: float = 0.0
	for c in KEYS:
		total += m.column_width[c] * L.px_per_unit_x
		if c < KEYS - 1:
			total += m.column_spacing[c] * L.px_per_unit_x
	var x: float = (p_size.x - total) * 0.5 if center else m.column_start * L.px_per_unit_x
	for c in KEYS:
		L.col_x[c] = x
		L.col_w[c] = m.column_width[c] * L.px_per_unit_x
		x += L.col_w[c] + (m.column_spacing[c] * L.px_per_unit_x if c < KEYS - 1 else 0.0)
	L.stage_rect = Rect2(L.col_x[0], 0.0, L.col_x[KEYS - 1] + L.col_w[KEYS - 1] - L.col_x[0], p_size.y)
	L.hit_y = L.mirror_y(m.hit_position * L.px_per_unit)
	L.light_y = L.mirror_y(m.light_position * L.px_per_unit)
	L.score_y = L.mirror_y(m.score_position * L.px_per_unit)
	L.combo_y = m.combo_position * L.px_per_unit  # il combo resta misurato dall'alto
	L.note_height_width_px = m.note_height_width() * L.px_per_unit_x
	L._build_items()
	return L


## Specchia una quota se lo stage è capovolto.
func mirror_y(y: float) -> float:
	return size.y - y if upscroll else y


func has(key: String) -> bool:
	return _sizes.has(key) and (_sizes[key] as Vector2).x > 0.0


## Stato tri-valore (ManiaSkinSpec.SkinAssetState) di un elemento opzionale in questo layout.
func asset_state(key: String) -> int:
	return _spec.mania.asset_state(key, has(key))


func sd_size(key: String) -> Vector2:
	return _sizes.get(key, Vector2.ZERO)


func column_centre(c: int) -> float:
	return col_x[c] + col_w[c] * 0.5


## Prima chiave disponibile fra key e le sue alternative (es. coda -> testa -> nota).
func resolve(keys: Array) -> String:
	for k in keys:
		if has(str(k)):
			return str(k)
	return ""


# ------------------------------------------------------------------ note (dinamiche)

## Rettangolo di una nota / testa LN della colonna c il cui tempo cade alla quota y.
## Larga quanto la colonna; altezza = altezza immagine × larghezza-per-altezza / larghezza immagine;
## appoggiata con il bordo INFERIORE su y (superiore se upscroll, e ribaltata se previsto).
## key: "note%d" o "noteH%d" (con ripiego automatico sulla nota). Restituisce un SkinDrawItem.
func note_item(c: int, y: float, head: bool = false) -> SkinDrawItem:
	var key: String = resolve(["noteH%d" % c, "note%d" % c] if head else ["note%d" % c])
	var h: float = note_height(c, key)
	var anchor := Vector2(0.5, 0.0) if upscroll else Vector2(0.5, 1.0)
	var it := SkinDrawItem.make("note_head" if head else "note", key,
			SkinDrawItem.anchored_rect(Vector2(column_centre(c), y), Vector2(col_w[c], h), anchor), anchor, 70)
	it.column = c
	var flip: bool = _spec.mania.note_flip_head[c] if head else _spec.mania.note_flip_column[c]
	it.flip_v = upscroll and flip
	_set_scale(it, key)
	return it


## Coda LN: si cerca noteT, poi noteH, poi note (come il riferimento). L'immagine parte dalla quota
## del rilascio e si estende OLTRE, lontano dalla testa (DrawableHoldNote.cs allarga l'area della
## nota di un'altezza di coda oltre la sua fine); con lo scorrimento verso il basso è ribaltata in
## verticale (LegacyHoldNoteTailPiece.cs inverte la direzione).
func tail_item(c: int, y: float) -> SkinDrawItem:
	var key: String = resolve(["noteT%d" % c, "noteH%d" % c, "note%d" % c])
	var h: float = note_height(c, key)
	var anchor := Vector2(0.5, 0.0) if upscroll else Vector2(0.5, 1.0)
	var it := SkinDrawItem.make("note_tail", key,
			SkinDrawItem.anchored_rect(Vector2(column_centre(c), y), Vector2(col_w[c], h), anchor), anchor, 65)
	it.column = c
	it.flip_v = not upscroll
	_set_scale(it, key)
	return it


## Corpo LN fra la quota della testa e quella della coda. Lo stile (stirato / ripetuto) è in
## body_style(c); tile_height è l'altezza di una ripetizione (immagine scalata alla colonna).
func body_item(c: int, y_head: float, y_tail: float) -> SkinDrawItem:
	var key: String = "noteL%d" % c if has("noteL%d" % c) else ""
	var top: float = minf(y_head, y_tail)
	var it := SkinDrawItem.make("note_body", key, Rect2(col_x[c], top, col_w[c], absf(y_head - y_tail)), Vector2(0.5, 0.0), 60)
	it.column = c
	it.flip_v = upscroll and _spec.mania.note_flip_body[c]
	_set_scale(it, key)
	return it


func body_style(c: int) -> int:
	return _spec.mania.body_style(c)


## Altezza (px) di una ripetizione del corpo LN: immagine scalata alla larghezza della colonna.
func body_tile_height(c: int) -> float:
	var s: Vector2 = sd_size("noteL%d" % c)
	if s.x <= 0.0:
		return 0.0
	return s.y * col_w[c] / s.x


## Altezza (px) di una nota con immagine key nella colonna c (0 se l'immagine manca).
func note_height(c: int, key: String) -> float:
	var s: Vector2 = sd_size(key)
	if s.x <= 0.0:
		return 0.0
	return s.y * note_height_width_px / s.x


## Pressione di un tasto: rettangolo del tasto premuto (keyD), con ripiego sul tasto normale.
func key_item(c: int, pressed: bool) -> SkinDrawItem:
	var key: String = resolve(["keyD%d" % c, "key%d" % c] if pressed else ["key%d" % c])
	var s: Vector2 = sd_size(key)
	var h: float = s.y * px_per_sd if s.y > 0.0 else size.y - (size.y - hit_y if upscroll else hit_y)
	var anchor := Vector2(0.5, 0.0) if upscroll else Vector2(0.5, 1.0)
	var pos := Vector2(column_centre(c), 0.0 if upscroll else size.y)
	var z: int = 50 if _spec.mania.keys_under_notes else 80
	var it := SkinDrawItem.make("key_down" if pressed else "key", key,
			SkinDrawItem.anchored_rect(pos, Vector2(col_w[c], h), anchor), anchor, z)
	it.column = c
	it.visible_when = "pressed" if pressed else "released"
	var flip: bool = _spec.mania.key_flip_column_down[c] if pressed else _spec.mania.key_flip_column[c]
	it.flip_v = upscroll and flip
	_set_scale(it, key)
	return it


# ------------------------------------------------------------------ elementi statici

func _build_items() -> void:
	var m: ManiaSkinSpec = _spec.mania
	items.clear()
	# z 10: sfondi e linee delle colonne
	for c in KEYS:
		var bg := SkinDrawItem.make("column_bg", "", Rect2(col_x[c], 0, col_w[c], size.y), Vector2.ZERO, 10)
		bg.column = c
		bg.colour = doubled_alpha(m.colour_column[c])
		items.append(bg)
	for c in KEYS:
		var lw: float = m.column_line_width[c] * px_per_unit_x * LINE_WIDTH_FACTOR
		if lw > 0.0:
			items.append(_line(c, col_x[c], lw))
		var last: bool = c == KEYS - 1
		var spaced: bool = not last and m.column_spacing[c] > 0.0
		var rw: float = m.column_line_width[c + 1] * px_per_unit_x * LINE_WIDTH_FACTOR
		if rw > 0.0 and (last or (spaced and _spec.version >= 2.4)):
			items.append(_line(c, col_x[c] + col_w[c] - rw, rw))
	# z 20: bordi dello stage
	if has("stage_left"):
		var w: float = sd_size("stage_left").x * px_per_sd
		var it := SkinDrawItem.make("stage_left", "stage_left", Rect2(stage_rect.position.x - w, 0, w, size.y), Vector2(1, 0), 20)
		_set_scale(it, "stage_left")
		items.append(it)
	if has("stage_right"):
		var w2: float = sd_size("stage_right").x * px_per_sd
		var it2 := SkinDrawItem.make("stage_right", "stage_right", Rect2(stage_rect.end.x, 0, w2, size.y), Vector2(0, 0), 20)
		_set_scale(it2, "stage_right")
		items.append(it2)
	if has("stage_bottom"):
		var bs: Vector2 = sd_size("stage_bottom") * px_per_sd * STAGE_BOTTOM_SCALE
		var banchor := Vector2(0.5, 0.0) if upscroll else Vector2(0.5, 1.0)
		var bpos := Vector2(stage_rect.get_center().x, 0.0 if upscroll else size.y)
		var b := SkinDrawItem.make("stage_bottom", "stage_bottom", SkinDrawItem.anchored_rect(bpos, bs, banchor), banchor, 25)
		_set_scale(b, "stage_bottom")
		items.append(b)
	# z 30: luci delle colonne premute. v0.6: solo se la skin ha davvero mania-stage-light.
	# Prima, senza immagine, si disegnava una luce procedurale col colore ColourLight#: con le
	# skin che scrivono "StageLight: _blank" comparivano rettangoli luminosi estranei.
	if has("stage_light"):
		for c in KEYS:
			var lh: float = sd_size("stage_light").y * px_per_sd
			var lanchor := Vector2(0.5, 0.0) if upscroll else Vector2(0.5, 1.0)
			var li := SkinDrawItem.make("stage_light", "stage_light",
					SkinDrawItem.anchored_rect(Vector2(column_centre(c), light_y), Vector2(col_w[c], lh), lanchor), lanchor, 30)
			li.column = c
			li.source_key = "stage_light"
			# quirk del client storico: alpha 0 in ColourLight# diventa opaco (solo con l'immagine vera)
			li.colour = disallow_zero_alpha(m.colour_light[c])
			li.flip_v = upscroll
			li.visible_when = "pressed"
			_set_scale(li, "stage_light")
			items.append(li)
	# z 40-41: hint e linea di giudizio
	if has("stage_hint"):
		var hh: float = sd_size("stage_hint").y * px_per_sd * STAGE_HINT_Y_SCALE
		var hint := SkinDrawItem.make("stage_hint", "stage_hint",
				SkinDrawItem.anchored_rect(Vector2(stage_rect.get_center().x, hit_y), Vector2(stage_rect.size.x, hh), Vector2(0.5, 0.5)),
				Vector2(0.5, 0.5), 40)
		hint.flip_v = upscroll
		_set_scale(hint, "stage_hint")
		items.append(hint)
	if m.judgement_line:
		var lh2: float = maxf(1.0, px_per_sd)
		var jl := SkinDrawItem.make("judgement_line", "",
				SkinDrawItem.anchored_rect(Vector2(stage_rect.get_center().x, hit_y), Vector2(stage_rect.size.x, lh2), Vector2(0.5, 0.5)),
				Vector2(0.5, 0.5), 41)
		jl.colour = Color(disallow_zero_alpha(m.colour_judgement_line), JUDGEMENT_LINE_ALPHA)
		items.append(jl)
	# z 50/80: tasti a riposo e premuti
	for c in KEYS:
		items.append(key_item(c, false))
		items.append(key_item(c, true))
	# z 90: lampi alla linea di giudizio. v0.6: solo con l'immagine della skin (niente bagliore
	# procedurale su una skin esterna, né quando LightingN/LightingL sono soppressi).
	for c in KEYS:
		if has("lighting_n"):
			items.append(_lighting(c, "lighting_n", m.lighting_n_width, "event"))
		if has("lighting_l"):
			items.append(_lighting(c, "lighting_l", m.lighting_l_width, "holding"))
	# z 100: giudizio e combo
	for h in ["hit0", "hit50", "hit100", "hit200", "hit300", "hit300g"]:
		var hs: Vector2 = sd_size(h) * px_per_sd
		var j := SkinDrawItem.make("judgement", h if has(h) else "",
				SkinDrawItem.anchored_rect(Vector2(stage_rect.get_center().x, score_y), hs, Vector2(0.5, 0.5)), Vector2(0.5, 0.5), 100)
		j.visible_when = "event"
		j.source_key = h
		# Hit300g: "_blank" in skin.ini = nessun giudizio MAX visibile (né sprite né testo).
		j.suppressed = m.asset_state(h, has(h)) == ManiaSkinSpec.SkinAssetState.SUPPRESSED
		_set_scale(j, h)
		items.append(j)
	var combo := SkinDrawItem.make("combo", "", Rect2(stage_rect.get_center().x, combo_y, 0, 0), Vector2(0.5, 0.5), 100)
	combo.position = Vector2(stage_rect.get_center().x, combo_y)
	items.append(combo)
	items.sort_custom(func(a: SkinDrawItem, b: SkinDrawItem) -> bool: return a.z < b.z)


func _line(c: int, x: float, w: float) -> SkinDrawItem:
	var it := SkinDrawItem.make("column_line", "", Rect2(x, 0, w, size.y), Vector2.ZERO, 10)
	it.column = c
	it.colour = doubled_alpha(_spec.mania.colour_column_line)
	return it


func _lighting(c: int, key: String, widths: PackedFloat32Array, when: String) -> SkinDrawItem:
	# Dalla Version 2.5 la dimensione segue LightingNWidth/LightingLWidth (o la colonna) / 30.
	var scale: float = 1.0
	if _spec.version >= 2.5:
		var w: float = widths[c] if c < widths.size() and widths[c] > 0.0 else _spec.mania.column_width[c]
		scale = w / DEFAULT_COLUMN_WIDTH
	var s: Vector2 = sd_size(key) * px_per_sd * scale
	var real_key: String = key if has(key) else ""
	var it := SkinDrawItem.make(key, real_key,
			SkinDrawItem.anchored_rect(Vector2(column_centre(c), hit_y), s, Vector2(0.5, 0.5)), Vector2(0.5, 0.5), 90)
	it.column = c
	it.blend = SkinDrawItem.Blend.ADD
	it.visible_when = when
	_set_scale(it, real_key)
	return it


## Scala = pixel di destinazione per pixel SD dell'immagine (negativa se ribaltata).
func _set_scale(it: SkinDrawItem, key: String) -> void:
	var s: Vector2 = sd_size(key)
	if s.x > 0.0 and s.y > 0.0:
		it.scale = Vector2(it.rect.size.x / s.x, it.rect.size.y / s.y)
	else:
		it.scale = Vector2.ONE
	if it.flip_h:
		it.scale.x = -it.scale.x
	if it.flip_v:
		it.scale.y = -it.scale.y


## Alfa "raddoppiata" usata per sfondi e linee delle colonne: il riferimento li disegna in modo
## che l'opacità risultante sia quella di due strati sovrapposti (1 - (1 - a)²).
static func doubled_alpha(c: Color) -> Color:
	return Color(c.r, c.g, c.b, 1.0 - (1.0 - c.a) * (1.0 - c.a))


## Un colore con alfa 0 diventa opaco (le skin vecchie scrivono spesso "r,g,b,0" per errore).
static func disallow_zero_alpha(c: Color) -> Color:
	return Color(c.r, c.g, c.b, 1.0) if c.a <= 0.0 else c
