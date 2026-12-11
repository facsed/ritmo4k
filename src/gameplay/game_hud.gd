## HUD della partita, disegnato in _draw():
## - in alto a sinistra la barra della salute (nel Tamburo con la tacca dorata al 50%, la "norma");
## - in alto a destra punteggio monospace, accuratezza e anello di avanzamento del brano;
## - combo (solo Tamburo: nel 4K la combo sta al centro dello stage) e un'etichetta (pratica/automatico).
## Si ridisegna solo quando un valore cambia.
class_name GameHud
extends Control

## Area sicura in coordinate locali (il gameplay la aggiorna al cambio di dimensione).
var safe_rect: Rect2 = Rect2()
var is_taiko: bool = false
var show_combo: bool = false
var badge: String = ""

var _hp: float = 1.0
var _score: int = 0
var _accuracy: float = 1.0
var _progress: float = 0.0
var _combo: int = 0
var _score_text: String = "00000000"
var _acc_text: String = "100,00%"
var _combo_text: String = ""
var _font: Font
var _mono: Font


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_font = get_theme_default_font()
	var sf := SystemFont.new()
	sf.font_names = PackedStringArray(["JetBrains Mono", "Consolas", "DejaVu Sans Mono", "Roboto Mono", "Menlo", "monospace"])
	_mono = sf


func set_values(hp: float, score: int, accuracy: float, progress: float, combo: int) -> void:
	var p: float = snappedf(clampf(progress, 0.0, 1.0), 0.002)
	if is_equal_approx(hp, _hp) and score == _score and is_equal_approx(accuracy, _accuracy) \
			and is_equal_approx(p, _progress) and combo == _combo:
		return
	_hp = hp
	_progress = p
	if score != _score or _score_text == "":
		_score = score
		_score_text = "%08d" % score
	if not is_equal_approx(accuracy, _accuracy):
		_accuracy = accuracy
		_acc_text = ("%.2f%%" % (accuracy * 100.0)).replace(".", ",")
	if combo != _combo:
		_combo = combo
		_combo_text = "%d×" % combo
	queue_redraw()


func _draw() -> void:
	var safe: Rect2 = safe_rect if safe_rect.size.x > 0.0 else Rect2(Vector2.ZERO, size)
	var m: float = 14.0
	# --- salute ---
	var bar := Rect2(safe.position.x + m, safe.position.y + m, minf(320.0, safe.size.x * 0.3), 12.0)
	draw_rect(bar, Color(Palette.SURFACE_ELEVATED, 0.9))
	var fill_c: Color = Palette.ACCENT_MANIA
	if is_taiko:
		fill_c = Palette.ACCENT_GOLD if _hp >= 0.5 else Palette.ACCENT_KAT
	elif _hp < 0.25:
		fill_c = Palette.ACCENT_DON
	draw_rect(Rect2(bar.position, Vector2(bar.size.x * clampf(_hp, 0.0, 1.0), bar.size.y)), fill_c)
	draw_rect(bar, Palette.BORDER, false, 1.0)
	if is_taiko:
		# tacca della norma al 50%: netta e dorata
		var nx: float = bar.position.x + bar.size.x * 0.5
		draw_rect(Rect2(nx - 1.5, bar.position.y - 4.0, 3.0, bar.size.y + 8.0), Palette.ACCENT_GOLD)
	# --- punteggio, accuratezza, avanzamento ---
	var right: float = safe.end.x - m
	var ring_r: float = 16.0
	var ring_c := Vector2(right - ring_r, safe.position.y + m + ring_r + 2.0)
	draw_arc(ring_c, ring_r, 0.0, TAU, 40, Color(Palette.SURFACE_ELEVATED, 0.9), 4.0)
	if _progress > 0.0:
		draw_arc(ring_c, ring_r, -PI * 0.5, -PI * 0.5 + TAU * _progress, 40, Palette.ACCENT_MANIA, 4.0)
	var text_right: float = ring_c.x - ring_r - 12.0
	var fs: int = 34
	if _mono != null:
		draw_string(_mono, Vector2(text_right - 400.0, safe.position.y + m + 30.0), _score_text, HORIZONTAL_ALIGNMENT_RIGHT, 400.0, fs, Palette.TEXT_PRIMARY)
		draw_string(_mono, Vector2(text_right - 400.0, safe.position.y + m + 56.0), _acc_text, HORIZONTAL_ALIGNMENT_RIGHT, 400.0, 20, Palette.TEXT_MUTED)
	if _font == null:
		return
	if show_combo and _combo >= 2:
		draw_string(_font, Vector2(bar.position.x, bar.end.y + 36.0), _combo_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 30, Palette.TEXT_PRIMARY)
	if badge != "":
		draw_string(_font, Vector2(safe.position.x, safe.position.y + m + 12.0), badge, HORIZONTAL_ALIGNMENT_CENTER, safe.size.x, 18, Palette.ACCENT_GOLD)
