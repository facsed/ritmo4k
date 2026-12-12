## Numero della combo animato, disegnato su un CanvasItem qualunque (playfield, HUD, anteprima).
## Tre passate leggere: ombra morbida, contorno spesso, riempimento col colore a soglie
## (GameTypography). Al colpo il numero fa un "pop" di scala (1 -> 1,28 -> 1 in 120 ms, senza
## rimbalzo); alla rottura di una combo >= 10 il vecchio valore cade di 18 px virando al rosso e
## sparisce in 240 ms.
## Niente allocazioni per frame: la stringa (e la sua larghezza) si rifà solo quando cambia il
## numero; i tempi sono in microsecondi passati dal chiamante (così i test sono deterministici).
## Se la skin ha le cifre bitmap (combo_d0..9) si disegnano quelle al posto del font.
##
## MODO FEDELE (skin importata, `legacy = true`): niente pop né caduta nostri, ma il
## comportamento del contatore delle skin, verificato su ppy/osu
## osu.Game.Rulesets.Mania/Skinning/Legacy/LegacyManiaComboCounter.cs (riscritto):
## - +1: il numero si allunga in verticale a 1,4 e torna a 1 in 300 ms (uscita morbida), e
##   ricompare in 120 ms se era sbiadito;
## - rottura (combo -> 0): il vecchio numero "esplode" (alfa 0,8 -> 0 e scala 1 -> 4 in 200 ms,
##   colore ColourBreak della skin); il numero principale sbiadisce a 0,5 in 300 ms e scende
##   contando fino a 0 (20 ms per unità), poi sparisce;
## - altri salti (seek, riprova): valore impostato subito, senza animazioni;
## - il numero si vede da 1 in su; colore bianco (le cifre della skin hanno già i loro colori).
class_name ComboText
extends RefCounted

const LEGACY_STRETCH := 0.4
const LEGACY_STRETCH_USEC := 300000
const LEGACY_FADE_IN_USEC := 120000
const LEGACY_DIM_USEC := 300000
const LEGACY_DIM_ALPHA := 0.5
const LEGACY_POP_USEC := 200000
const LEGACY_POP_SCALE := 4.0
const LEGACY_POP_ALPHA := 0.8
const LEGACY_ROLL_USEC_PER_STEP := 20000

## Modo fedele alla skin (vedi sopra). Lo imposta use_skin_digits() per le skin importate.
var legacy: bool = false
## Colore del numero che esplode alla rottura nel modo fedele (ColourBreak della skin).
var break_colour: Color = Color.RED

const POP_USEC := 120000
const POP_SCALE := 0.28
const BREAK_USEC := 240000
const BREAK_FALL_PX := 18.0
const BREAK_MIN := 10
const BREAK_COLOUR := Color(1.0, 0.32, 0.36)

## Testo dopo il numero (es. "×" nell'HUD del Tamburo); cambiarlo rifà la stringa.
var suffix: String = ""
## Combo minima per mostrare il numero.
var min_visible: int = 2

var _combo: int = 0
var _text: String = ""
var _pop_usec: int = -1
var _broken_text: String = ""
var _broken_combo: int = 0
var _break_usec: int = -1

# cifre bitmap della skin (null = font)
var _digits: Array[SkinElement] = []
var _pages: Array[Texture2D] = []
var _digit_overlap: float = 0.0

# stato del modo fedele
var _stretch_usec: int = -1
var _alpha_from: float = 0.0
var _alpha_to: float = 0.0
var _alpha_usec: int = -1
var _alpha_dur: int = 1
var _roll_from: int = 0
var _roll_usec: int = -1
var _burst_text: String = ""
var _burst_usec: int = -1
var _shown_n: int = 0
var _shown_text: String = ""


## Aggiorna il valore; now_usec = istante dell'evento (Time.get_ticks_usec() o sintetico).
func set_combo(combo: int, now_usec: int) -> void:
	if combo == _combo:
		return
	if legacy:
		_set_combo_legacy(combo, now_usec)
		return
	if combo > _combo:
		_pop_usec = now_usec
	elif _combo >= BREAK_MIN:
		_broken_text = _text
		_broken_combo = _combo
		_break_usec = now_usec
	_combo = combo
	_text = str(combo) + suffix if combo >= min_visible else ""


func get_combo() -> int:
	return _combo


## Azzera tutto senza animazioni (seek, loop dell'anteprima, nuova partita).
func reset() -> void:
	_combo = 0
	_text = ""
	_pop_usec = -1
	_break_usec = -1
	_broken_text = ""
	_stretch_usec = -1
	_alpha_usec = -1
	_alpha_from = 0.0
	_alpha_to = 0.0
	_roll_usec = -1
	_shown_n = 0
	_shown_text = ""


## Usa le cifre bitmap della skin se ci sono tutte e dieci; altrimenti il font.
## Una skin importata (s con manifest) attiva anche il modo fedele.
func use_skin_digits(s: SkinConfig) -> void:
	_digits.clear()
	# nuovo array, non clear(): _pages può essere lo STESSO array della skin (s.pages)
	_pages = []
	legacy = s != null and s.manifest != null
	if s == null or s.manifest == null:
		return
	if s.spec != null and s.spec.mania != null:
		break_colour = s.spec.mania.colour_break
	var found: Array[SkinElement] = []
	for d in 10:
		var e: SkinElement = s.element("combo_d%d" % d)
		if e == null or e.frames.is_empty():
			return
		found.append(e)
	_digits = found
	_pages = s.pages
	_digit_overlap = s.spec.combo_overlap if s.spec != null else 0.0


func has_skin_digits() -> bool:
	return _digits.size() == 10


## Scala del pop all'istante dato (1 = a riposo). Curva sin(πt): sale e torna, senza overshoot.
func pop_scale(now_usec: int) -> float:
	if _pop_usec < 0:
		return 1.0
	var age: int = now_usec - _pop_usec
	if age < 0 or age >= POP_USEC:
		return 1.0
	return 1.0 + POP_SCALE * sin(PI * float(age) / POP_USEC)


## True se c'è ancora qualcosa da animare (il chiamante continua a ridisegnare).
func is_animating(now_usec: int) -> bool:
	if legacy:
		return (_stretch_usec >= 0 and now_usec - _stretch_usec < LEGACY_STRETCH_USEC) \
				or (_alpha_usec >= 0 and now_usec - _alpha_usec < _alpha_dur) \
				or (_burst_usec >= 0 and now_usec - _burst_usec < LEGACY_POP_USEC) \
				or (_roll_usec >= 0 and legacy_shown_count(now_usec) > 0)
	return (_pop_usec >= 0 and now_usec - _pop_usec < POP_USEC) or (_break_usec >= 0 and now_usec - _break_usec < BREAK_USEC)


# ------------------------------------------------------------------ modo fedele

func _set_combo_legacy(combo: int, now_usec: int) -> void:
	var prev: int = _combo
	var alpha_now: float = legacy_alpha(now_usec)
	_combo = combo
	if combo == prev + 1:
		# colpo: allungamento verticale e ricomparsa
		_roll_usec = -1
		_burst_usec = -1
		_stretch_usec = now_usec
		_start_alpha(alpha_now, 1.0, now_usec, LEGACY_FADE_IN_USEC)
	elif combo == 0 and prev > 0:
		# rottura: esplosione del vecchio numero, sbiadimento e conto alla rovescia
		_burst_text = str(prev)
		_burst_usec = now_usec
		_roll_from = legacy_shown_count(now_usec) if _roll_usec >= 0 else prev
		_roll_usec = now_usec
		_stretch_usec = -1
		_start_alpha(alpha_now, LEGACY_DIM_ALPHA, now_usec, LEGACY_DIM_USEC)
	else:
		# salto qualsiasi: subito, senza animazioni
		_roll_usec = -1
		_burst_usec = -1
		_stretch_usec = -1
		_start_alpha(1.0 if combo > 0 else 0.0, 1.0 if combo > 0 else 0.0, now_usec, 1)


func _start_alpha(from: float, to: float, now_usec: int, dur_usec: int) -> void:
	_alpha_from = from
	_alpha_to = to
	_alpha_usec = now_usec
	_alpha_dur = maxi(1, dur_usec)


## Alfa del numero principale nel modo fedele.
func legacy_alpha(now_usec: int) -> float:
	if _alpha_usec < 0:
		return _alpha_to
	var t: float = clampf(float(now_usec - _alpha_usec) / _alpha_dur, 0.0, 1.0)
	return lerpf(_alpha_from, _alpha_to, t)


## Numero mostrato nel modo fedele (durante il conto alla rovescia scende di 1 ogni 20 ms).
func legacy_shown_count(now_usec: int) -> int:
	if _roll_usec < 0:
		return _combo
	var dur: int = maxi(1, _roll_from * LEGACY_ROLL_USEC_PER_STEP)
	var t: float = clampf(float(now_usec - _roll_usec) / dur, 0.0, 1.0)
	return roundi(lerpf(float(_roll_from), float(_combo), t))


## Allungamento verticale del numero (1 = a riposo): da 1,4 a 1 in 300 ms con uscita morbida.
func legacy_stretch(now_usec: int) -> float:
	if _stretch_usec < 0:
		return 1.0
	var t: float = clampf(float(now_usec - _stretch_usec) / LEGACY_STRETCH_USEC, 0.0, 1.0)
	return 1.0 + LEGACY_STRETCH * pow(1.0 - t, 2.0)


func _draw_legacy(ci: CanvasItem, centre: Vector2, glyph_h: int, now_usec: int, alpha: float) -> void:
	if _burst_usec >= 0:
		var age: int = now_usec - _burst_usec
		if age >= 0 and age < LEGACY_POP_USEC:
			var t: float = float(age) / LEGACY_POP_USEC
			var s: float = lerpf(1.0, LEGACY_POP_SCALE, t)
			_draw_text(ci, _burst_text, centre, glyph_h, Vector2(s, s), Color(break_colour, LEGACY_POP_ALPHA * (1.0 - t) * alpha))
	var n: int = legacy_shown_count(now_usec)
	if n <= 0:
		return
	if n != _shown_n or _shown_text == "":
		_shown_n = n
		_shown_text = str(n)
	_draw_text(ci, _shown_text, centre, glyph_h, Vector2(1.0, legacy_stretch(now_usec)), Color(1, 1, 1, legacy_alpha(now_usec) * alpha))


## Disegna centrato su centre (centro verticale del numero), altezza dei caratteri font_size.
## Nel modo fedele font_size è l'altezza delle cifre della skin già scalata allo schermo.
func draw(ci: CanvasItem, centre: Vector2, font_size: int, now_usec: int, alpha: float = 1.0) -> void:
	if legacy:
		_draw_legacy(ci, centre, font_size, now_usec, alpha)
		return
	# numero spezzato che cade (sotto quello nuovo)
	if _break_usec >= 0:
		var age: int = now_usec - _break_usec
		if age >= 0 and age < BREAK_USEC:
			var t: float = float(age) / BREAK_USEC
			var col: Color = GameTypography.combo_color_for(_broken_combo).lerp(BREAK_COLOUR, minf(1.0, t * 2.0))
			_draw_text(ci, _broken_text, centre + Vector2(0.0, BREAK_FALL_PX * t), font_size, Vector2.ONE, Color(col, (1.0 - t) * alpha))
	if _text == "":
		return
	var ps: float = pop_scale(now_usec)
	_draw_text(ci, _text, centre, font_size, Vector2(ps, ps), Color(GameTypography.combo_color_for(_combo), alpha))


func _draw_text(ci: CanvasItem, text: String, centre: Vector2, fs: int, scale: Vector2, fill: Color) -> void:
	if text == "":
		return
	ci.draw_set_transform(centre, 0.0, scale)
	if has_skin_digits():
		_draw_digits(ci, text, fs, fill)
	else:
		var font: Font = GameTypography.get_combo_font()
		# larghezza "grande" e allineamento al centro: nessuna misura della stringa per frame
		var w: float = 4.0 * fs * maxf(1.0, float(text.length()))
		var base := Vector2(-w * 0.5, fs * 0.36)
		var a: float = fill.a
		ci.draw_string(font, base + Vector2(0.0, 4.0), text, HORIZONTAL_ALIGNMENT_CENTER, w, fs, Color(GameTypography.SHADOW_COLOUR, GameTypography.SHADOW_COLOUR.a * a))
		ci.draw_string_outline(font, base, text, HORIZONTAL_ALIGNMENT_CENTER, w, fs, GameTypography.COMBO_OUTLINE, Color(GameTypography.OUTLINE_COLOUR, GameTypography.OUTLINE_COLOUR.a * a))
		ci.draw_string(font, base, text, HORIZONTAL_ALIGNMENT_CENTER, w, fs, fill)
	ci.draw_set_transform_matrix(Transform2D.IDENTITY)


## Cifre bitmap: alte fs, larghe in proporzione, sovrapposte di ComboOverlap; solo 0-9.
func _draw_digits(ci: CanvasItem, text: String, fs: int, fill: Color) -> void:
	var total: float = 0.0
	for i in text.length():
		var d: int = text.unicode_at(i) - 48
		if d < 0 or d > 9:
			continue
		var full: Vector2 = PlayfieldMath.full_size(_digits[d].first_frame())
		total += full.x * fs / maxf(1.0, full.y) - (_digit_overlap * fs / maxf(1.0, full.y) if i > 0 else 0.0)
	var x: float = -total * 0.5
	# nel modo fedele il colore passa (numero che esplode col colore di rottura), altrimenti bianco
	var tint: Color = fill if legacy else Color(1, 1, 1, fill.a)
	for i in text.length():
		var d2: int = text.unicode_at(i) - 48
		if d2 < 0 or d2 > 9:
			continue
		var f: SkinFrame = _digits[d2].first_frame()
		var full2: Vector2 = PlayfieldMath.full_size(f)
		var k: float = fs / maxf(1.0, full2.y)
		if i > 0:
			x -= _digit_overlap * k
		if f.page >= 0 and f.page < _pages.size():
			var dst: Rect2 = PlayfieldMath.content_dest(f, Rect2(x, -fs * 0.5, full2.x * k, fs))
			ci.draw_texture_rect_region(_pages[f.page], dst, Rect2(f.region), tint)
		x += full2.x * k
