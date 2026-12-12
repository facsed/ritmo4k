## Barra della salute del 4K, disegnata dal playfield sul suo strato superiore.
##
## SKIN IMPORTATA (scorebar-bg / scorebar-colour presenti): stessa costruzione della barra classica
## delle skin, ruotata di 90° in senso antiorario e appoggiata al bordo destro dello stage con la
## base in fondo allo schermo, così il riempimento sale dal basso verso l'alto. Regole verificate su
## ppy/osu osu.Game/Skinning/LegacyHealthDisplay.cs (riscritte con parole nostre):
## - stile "nuovo" se esiste scorebar-marker, altrimenti stile "classico" con scorebar-ki*;
## - riempimento (scorebar-colour, anche animato -0..n, 1 s per giro se la skin non dice altro)
##   spostato rispetto allo sfondo di (3, 10) × 1,6 px nello stile classico e (7,5; 7,8) × 1,6
##   nello stile nuovo; si scopre TAGLIANDO la regione dell'immagine, mai schiacciandola;
## - la salute mostrata insegue quella vera con una curva "out quint" di 200 ms;
## - marcatore sulla punta del riempimento (centrato in altezza nello stile nuovo, sul bordo alto
##   nel classico); scorebar-kidanger2 sotto il 20%, scorebar-kidanger sotto il 50%;
## - stile nuovo: riempimento e marcatore bianchi sopra il 50%, poi verso il nero, poi verso il rosso
##   sotto il 20%.
## La posizione "ruotata accanto allo stage" non esiste nel codice di riferimento (lì la barra del
## 4K è ancora orizzontale): segue la resa delle skin classiche, 1 px dell'immagine = altezza/768.
##
## SKIN INTEGRATA o skin senza scorebar-*: barra procedurale ORIGINALE (sottile, verticale, a destra
## dello stage, colore a soglie della palette del gioco).
class_name ManiaHealthBar
extends RefCounted

const STABLE_SCALE := 1.6
const FILL_OFFSET_CLASSIC := Vector2(3.0, 10.0) * STABLE_SCALE
const FILL_OFFSET_NEW := Vector2(7.5, 7.8) * STABLE_SCALE
const SMOOTH_MS := 200.0
const DANGER := 0.5
const DANGER2 := 0.2

var _pages: Array[Texture2D] = []
var _bg: SkinElement = null
var _fill: SkinElement = null
var _marker: SkinElement = null
var _ki: SkinElement = null
var _ki_danger: SkinElement = null
var _ki_danger2: SkinElement = null
var _shown: float = 1.0


## Prende gli elementi dalla skin (null o skin integrata = barra procedurale).
func setup(s: SkinConfig) -> void:
	_bg = null
	_fill = null
	_marker = null
	_ki = null
	_ki_danger = null
	_ki_danger2 = null
	# nuovo array, non clear(): _pages può essere lo STESSO array della skin (s.pages)
	_pages = []
	if s == null or s.manifest == null:
		return
	_pages = s.pages
	_bg = _usable(s.element("scorebar_bg"))
	_fill = _usable(s.element("scorebar_colour"))
	_marker = _usable(s.element("scorebar_marker"))
	_ki = _usable(s.element("scorebar_ki"))
	_ki_danger = _usable(s.element("scorebar_kidanger"))
	_ki_danger2 = _usable(s.element("scorebar_kidanger2"))
	if _ki_danger == null:
		_ki_danger = _ki
	if _ki_danger2 == null:
		_ki_danger2 = _ki_danger


## Elemento con almeno un fotogramma non vuoto (le skin "nascondono" pezzi con PNG trasparenti).
static func _usable(e: SkinElement) -> SkinElement:
	if e == null or e.frames.is_empty() or e.first_frame().empty:
		return null
	return e


## True se la skin fornisce la sua barra (almeno sfondo o riempimento).
func is_skinned() -> bool:
	return _bg != null or _fill != null


## Stile "nuovo" (con scorebar-marker) o classico (scorebar-ki*).
func is_new_style() -> bool:
	return _marker != null


## Salute mostrata (0..1) dopo la rincorsa.
func shown() -> float:
	return _shown


## Porta subito la salute mostrata al valore (inizio partita, riprova).
func snap(hp: float) -> void:
	_shown = clampf(hp, 0.0, 1.0)


## Insegue hp: dopo dt_ms la distanza residua è (1 - t)^5 di quella iniziale, t = dt/200.
func advance(hp: float, dt_ms: float) -> void:
	var t: float = clampf(dt_ms, 0.0, SMOOTH_MS) / SMOOTH_MS
	var k: float = 1.0 - pow(1.0 - t, 5.0)
	_shown = lerpf(_shown, clampf(hp, 0.0, 1.0), k)


## Colore del riempimento nello stile nuovo.
static func new_style_colour(hp: float) -> Color:
	if hp < DANGER2:
		return Color.BLACK.lerp(Color.RED, clampf((DANGER2 - hp) / DANGER2, 0.0, 1.0))
	if hp < DANGER:
		return Color.WHITE.lerp(Color.BLACK, clampf((DANGER - hp) / DANGER, 0.0, 1.0))
	return Color.WHITE


## Quale icona dello stile classico: 0 = ki, 1 = kidanger, 2 = kidanger2.
static func ki_level(hp: float) -> int:
	if hp < DANGER2:
		return 2
	if hp < DANGER:
		return 1
	return 0


## Disegna. stage_right = bordo destro dello stage (px), bottom = fondo dello schermo,
## px_per_sd = pixel per pixel dell'immagine (altezza / 768), now_ms = orologio per le animazioni.
func draw(ci: CanvasItem, stage_right: float, bottom: float, px_per_sd: float, now_ms: float) -> void:
	if not is_skinned():
		_draw_builtin(ci, stage_right, bottom)
		return
	# sistema ruotato: +x verso l'alto, +y verso destra, unità = pixel dell'immagine
	ci.draw_set_transform(Vector2(stage_right, bottom), -PI * 0.5, Vector2(px_per_sd, px_per_sd))
	if _bg != null:
		_blit(ci, _bg, 0, Vector2.ZERO, Color.WHITE)
	var new_style: bool = _marker != null
	var fill_pos: Vector2 = FILL_OFFSET_NEW if new_style else FILL_OFFSET_CLASSIC
	var fill_size := Vector2.ZERO
	var tint: Color = new_style_colour(_shown) if new_style else Color.WHITE
	if _fill != null:
		var fi: int = PlayfieldMath.frame_at(_fill, now_ms)
		var f: SkinFrame = _fill.frames[clampi(fi, 0, _fill.frames.size() - 1)]
		fill_size = PlayfieldMath.full_size(f)
		_blit_cropped(ci, f, fill_pos, _shown, tint)
	var tip: Vector2 = fill_pos + Vector2(fill_size.x * _shown, fill_size.y * 0.5 if new_style else 0.0)
	var m: SkinElement = _marker
	if not new_style:
		match ki_level(_shown):
			0: m = _ki
			1: m = _ki_danger
			_: m = _ki_danger2
	if m != null:
		var mf: SkinFrame = m.frames[clampi(PlayfieldMath.frame_at(m, now_ms), 0, m.frames.size() - 1)]
		var ms: Vector2 = PlayfieldMath.full_size(mf)
		_blit(ci, m, PlayfieldMath.frame_at(m, now_ms), tip - ms * 0.5, tint if new_style else Color.WHITE)
	ci.draw_set_transform_matrix(Transform2D.IDENTITY)


func _blit(ci: CanvasItem, e: SkinElement, frame_i: int, pos: Vector2, col: Color) -> void:
	var f: SkinFrame = e.frames[clampi(frame_i, 0, e.frames.size() - 1)]
	if f.page < 0 or f.page >= _pages.size() or f.empty:
		return
	var full := Rect2(pos, PlayfieldMath.full_size(f))
	ci.draw_texture_rect_region(_pages[f.page], PlayfieldMath.content_dest(f, full), Rect2(f.region), col)


## Riempimento scoperto fino alla frazione ratio della larghezza: si taglia la regione sorgente.
func _blit_cropped(ci: CanvasItem, f: SkinFrame, pos: Vector2, ratio: float, col: Color) -> void:
	if f.page < 0 or f.page >= _pages.size() or f.empty or ratio <= 0.0:
		return
	var src: Rect2 = crop_source(f, ratio)
	if src.size.x <= 0.0:
		return
	var full: Vector2 = PlayfieldMath.full_size(f)
	var cf: Rect2 = PlayfieldMath.content_frac(f)
	var dst_x0: float = pos.x + cf.position.x * full.x
	var dst_w: float = src.size.x / maxf(1.0, float(f.region.size.x)) * cf.size.x * full.x
	ci.draw_texture_rect_region(_pages[f.page], Rect2(dst_x0, pos.y + cf.position.y * full.y, dst_w, cf.size.y * full.y), src, col)


## Regione della pagina che corrisponde alla parte sinistra (frazione ratio dell'immagine intera).
static func crop_source(f: SkinFrame, ratio: float) -> Rect2:
	var cf: Rect2 = PlayfieldMath.content_frac(f)
	var visible_end: float = clampf(ratio, 0.0, 1.0)
	var covered: float = clampf((visible_end - cf.position.x) / maxf(0.0001, cf.size.x), 0.0, 1.0)
	return Rect2(f.region.position.x, f.region.position.y, f.region.size.x * covered, f.region.size.y)


## Barra originale del gioco: sottile, verticale, dal fondo dello stage verso l'alto.
func _draw_builtin(ci: CanvasItem, stage_right: float, bottom: float) -> void:
	var h: float = bottom * 0.62
	var w: float = maxf(6.0, bottom * 0.012)
	var r := Rect2(stage_right + w, bottom - h - w * 2.0, w, h)
	ci.draw_rect(r.grow(1.0), Color(Palette.SURFACE_ELEVATED, 0.9))
	var col: Color = Palette.ACCENT_MANIA
	if _shown < 0.25:
		col = Palette.ACCENT_DON
	elif _shown < 0.5:
		col = Palette.ACCENT_GOLD
	var fh: float = h * _shown
	ci.draw_rect(Rect2(r.position.x, r.end.y - fh, w, fh), col)
