## Numero della combo animato, disegnato su un CanvasItem qualunque (playfield, HUD, anteprima).
## Tre passate leggere: ombra morbida, contorno spesso, riempimento col colore a soglie
## (GameTypography). Al colpo il numero fa un "pop" di scala (1 -> 1,28 -> 1 in 120 ms, senza
## rimbalzo); alla rottura di una combo >= 10 il vecchio valore cade di 18 px virando al rosso e
## sparisce in 240 ms.
## Niente allocazioni per frame: la stringa (e la sua larghezza) si rifà solo quando cambia il
## numero; i tempi sono in microsecondi passati dal chiamante (così i test sono deterministici).
## Se la skin ha le cifre bitmap (combo_d0..9) si disegnano quelle al posto del font.
class_name ComboText
extends RefCounted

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


## Aggiorna il valore; now_usec = istante dell'evento (Time.get_ticks_usec() o sintetico).
func set_combo(combo: int, now_usec: int) -> void:
	if combo == _combo:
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


## Usa le cifre bitmap della skin se ci sono tutte e dieci; altrimenti il font.
func use_skin_digits(s: SkinConfig) -> void:
	_digits.clear()
	_pages.clear()
	if s == null or s.manifest == null:
		return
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
	return (_pop_usec >= 0 and now_usec - _pop_usec < POP_USEC) or (_break_usec >= 0 and now_usec - _break_usec < BREAK_USEC)


## Disegna centrato su centre (centro verticale del numero), altezza dei caratteri font_size.
func draw(ci: CanvasItem, centre: Vector2, font_size: int, now_usec: int, alpha: float = 1.0) -> void:
	# numero spezzato che cade (sotto quello nuovo)
	if _break_usec >= 0:
		var age: int = now_usec - _break_usec
		if age >= 0 and age < BREAK_USEC:
			var t: float = float(age) / BREAK_USEC
			var col: Color = GameTypography.combo_color_for(_broken_combo).lerp(BREAK_COLOUR, minf(1.0, t * 2.0))
			_draw_text(ci, _broken_text, centre + Vector2(0.0, BREAK_FALL_PX * t), font_size, 1.0, Color(col, (1.0 - t) * alpha))
	if _text == "":
		return
	_draw_text(ci, _text, centre, font_size, pop_scale(now_usec), Color(GameTypography.combo_color_for(_combo), alpha))


func _draw_text(ci: CanvasItem, text: String, centre: Vector2, fs: int, scale: float, fill: Color) -> void:
	if text == "":
		return
	ci.draw_set_transform(centre, 0.0, Vector2(scale, scale))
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
	var tint := Color(1, 1, 1, fill.a)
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
