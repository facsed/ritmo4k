## Classifica locale durante la partita, nella fascia sinistra (budget spaziale: x <= 260).
## Disegna fino a 5 rivali più la riga del giocatore con un solo _draw() (niente nodi per riga):
## posizione, punteggio a cifre grandi, accuratezza, badge di mod e rate.
## Le righe scivolano al loro posto con un'interpolazione esponenziale (stessa velocità a 60, 90
## o 120 Hz) e al sorpasso la riga del giocatore si illumina per 0,4 s. Nessuna allocazione per
## frame: le stringhe si ricalcolano solo all'aggiornamento della classifica (10 volte al secondo).
## mouse_filter IGNORE: non toglie mai un tocco al gioco.
class_name LiveLeaderboardWidget
extends Control

const ROW_W := 248.0
const ROW_H := 44.0
const ROW_GAP := 6.0
const MARGIN := 12.0
## Su schermi stretti: solo posizione e punteggio.
const COMPACT_W := 168.0
const GLOW_SEC := 0.4
const SLIDE_SPEED := 14.0
const DIM_ALPHA := 0.35

var state: LiveLeaderboardState = null
var compact: bool = false

var _y := PackedFloat32Array()        # posizione verticale disegnata di ogni voce
var _target_y := PackedFloat32Array()
var _alpha := PackedFloat32Array()
var _target_alpha := PackedFloat32Array()
var _score_text := PackedStringArray()
var _sub_text := PackedStringArray()
var _rank_text := PackedStringArray()
var _label_text := PackedStringArray()
var _badges := PackedStringArray()
var _glow: float = 0.0
var _animating: bool = false
var _acronyms: Dictionary = {}
## Un solo riquadro arrotondato riusato per tutte le righe (si cambia solo il colore).
var _box := StyleBoxFlat.new()

static var _font_bold: Font = null
static var _font_small: Font = null


## Font in stile giochi mobile: grassetto pesante e cifre tabulari (non "ballano" mentre salgono).
static func bold_font() -> Font:
	if _font_bold == null:
		var sf := SystemFont.new()
		sf.font_names = PackedStringArray(["Bahnschrift", "Segoe UI", "Roboto", "Noto Sans", "Helvetica Neue", "sans-serif"])
		sf.font_weight = 800
		var fv := FontVariation.new()
		fv.base_font = sf
		fv.opentype_features = {"tnum": 1}
		_font_bold = fv
	return _font_bold


static func small_font() -> Font:
	if _font_small == null:
		var sf := SystemFont.new()
		sf.font_names = PackedStringArray(["Bahnschrift", "Segoe UI", "Roboto", "Noto Sans", "sans-serif"])
		sf.font_weight = 600
		_font_small = sf
	return _font_small


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_box.set_corner_radius_all(8)
	for d in ModSystem.definitions():
		_acronyms[int(d["id"])] = String(d["acronym"])


## Collega lo stato (già preparato con setup) e dimensiona i buffer una volta sola.
func bind(s: LiveLeaderboardState) -> void:
	state = s
	var n: int = s.entries.size()
	# (i Packed*Array sono valori: vanno ridimensionati uno per uno, non in un ciclo su copie)
	_y.resize(n)
	_target_y.resize(n)
	_alpha.resize(n)
	_target_alpha.resize(n)
	_score_text.resize(n)
	_sub_text.resize(n)
	_rank_text.resize(n)
	_label_text.resize(n)
	_badges.resize(n)
	for i in n:
		var e: LeaderboardEntry = s.entries[i]
		_label_text[i] = "TU" if e.is_player else e.label
		_badges[i] = e.badge_text(_acronyms)
		_y[i] = 0.0
		_alpha[i] = 0.0
	refresh(true)


## Dopo state.update(): nuovi bersagli delle righe e testi (solo quelli cambiati).
func refresh(snap: bool = false) -> void:
	if state == null:
		return
	if state.gained > 0:
		_glow = GLOW_SEC
	var n: int = state.entries.size()
	for i in n:
		_target_alpha[i] = 0.0
	for k in state.visible_count:
		var i: int = state.visible[k]
		_target_y[i] = k * (ROW_H + ROW_GAP)
		_target_alpha[i] = 1.0
		if snap or _alpha[i] <= 0.01:
			_y[i] = _target_y[i]  # chi entra nella finestra compare già al suo posto
		_rank_text[i] = "#%d" % state.rank_of(i)
		var sc: String = format_score(state.current_scores[i])
		if sc != _score_text[i]:
			_score_text[i] = sc
		var acc: String = ("%.2f%%" % (state.current_acc[i] * 100.0)).replace(".", ",")
		_sub_text[i] = acc if _badges[i] == "" else acc + "  ·  " + _badges[i]
	if snap:
		for i in n:
			_alpha[i] = _target_alpha[i]
	_animating = true
	queue_redraw()


## Pausa: la classifica si attenua.
func set_dimmed(dim: bool) -> void:
	modulate.a = DIM_ALPHA if dim else 1.0


## Fascia sinistra dell'area sicura, centrata in altezza tra top e bottom.
func place(safe: Rect2, top: float, bottom: float, free_width: float) -> void:
	compact = free_width < ROW_W + MARGIN * 2.0
	visible = free_width >= COMPACT_W + MARGIN or state == null
	var w: float = COMPACT_W if compact else ROW_W
	var rows: int = LiveLeaderboardState.VISIBLE_RIVALS + 1
	var h: float = rows * ROW_H + (rows - 1) * ROW_GAP
	size = Vector2(w, h)
	position = Vector2(safe.position.x + MARGIN, clampf((top + bottom - h) * 0.5, top, maxf(top, bottom - h)))
	queue_redraw()


## 1234567 → "1.234.567" (separatore delle migliaia italiano).
static func format_score(v: int) -> String:
	var s: String = str(absi(v))
	var out: String = ""
	var n: int = s.length()
	for i in n:
		out += s[i]
		var left: int = n - 1 - i
		if left > 0 and left % 3 == 0:
			out += "."
	return ("-" if v < 0 else "") + out


func _process(delta: float) -> void:
	if state == null or not _animating:
		return
	# lerp esponenziale: indipendente dal refresh rate (1 − e^(−k·dt))
	var k: float = 1.0 - exp(-SLIDE_SPEED * delta)
	var moving: bool = false
	for i in _y.size():
		var dy: float = _target_y[i] - _y[i]
		var da: float = _target_alpha[i] - _alpha[i]
		if absf(dy) > 0.25 or absf(da) > 0.01:
			_y[i] += dy * k
			_alpha[i] += da * k
			moving = true
		else:
			_y[i] = _target_y[i]
			_alpha[i] = _target_alpha[i]
	if _glow > 0.0:
		_glow = maxf(0.0, _glow - delta)
		moving = true
	_animating = moving
	queue_redraw()


func _draw() -> void:
	if state == null:
		return
	var w: float = size.x
	var bold: Font = bold_font()
	var small: Font = small_font()
	var p: int = state.player_index()
	# prima i rivali, poi il giocatore sopra (durante il sorpasso le righe si incrociano)
	for pass_player in [false, true]:
		for i in _y.size():
			if (i == p) != pass_player or _alpha[i] <= 0.01:
				continue
			var a: float = _alpha[i]
			var r := Rect2(0.0, _y[i], w, ROW_H)
			var is_p: bool = i == p
			var bg: Color = Color(Palette.ACCENT_MANIA, 0.30) if is_p else Color(Palette.SURFACE_CARD, 0.78)
			if is_p and _glow > 0.0:
				bg = bg.lerp(Color(Palette.ACCENT_GOLD, 0.65), _glow / GLOW_SEC)
			bg.a *= a
			_box.bg_color = bg
			_box.border_width_left = 4 if is_p else 0
			_box.border_color = Color(Palette.ACCENT_MANIA, a)
			draw_style_box(_box, r)
			var rank_col: Color = Palette.ACCENT_GOLD if state.rank_of(i) == 1 else Palette.TEXT_PRIMARY
			draw_string(bold, Vector2(8.0, r.position.y + 30.0), _rank_text[i], HORIZONTAL_ALIGNMENT_CENTER,
					40.0, 20, Color(rank_col, a))
			var x: float = 54.0
			draw_string(bold, Vector2(x, r.position.y + (28.0 if compact else 23.0)), _score_text[i],
					HORIZONTAL_ALIGNMENT_LEFT, w - x - 6.0, 22, Color(Palette.TEXT_PRIMARY, a))
			if compact:
				continue
			draw_string(small, Vector2(x, r.position.y + 39.0), _sub_text[i], HORIZONTAL_ALIGNMENT_LEFT,
					w - x - 6.0, 12, Color(Palette.TEXT_MUTED, a))
			draw_string(small, Vector2(x, r.position.y + 17.0), _label_text[i], HORIZONTAL_ALIGNMENT_RIGHT,
					w - x - 8.0, 12, Color(Palette.ACCENT_MANIA if is_p else Palette.TEXT_MUTED, a))
