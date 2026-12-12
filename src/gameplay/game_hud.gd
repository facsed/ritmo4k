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
## Barra della salute in alto a sinistra (nel 4K la disegna il playfield accanto allo stage).
var show_health: bool = true
var badge: String = ""

## Valori mostrati, "quantizzati" alla precisione con cui si vedono: così un cambiamento
## invisibile (es. la salute che risale di 0,0001 tenendo una nota lunga) non fa ridisegnare
## né riformattare niente.
## Salute in millesimi, accuratezza in centesimi di punto percentuale (le due cifre decimali
## mostrate), avanzamento in passi di 0,2%.
const HP_STEPS := 1000
const ACC_STEPS := 10000
const PROGRESS_STEPS := 500

var _hp_q: int = HP_STEPS
var _score: int = 0
var _acc_q: int = ACC_STEPS
var _progress_q: int = 0
var _combo: int = 0
var _hp: float = 1.0
var _progress: float = 0.0
## Testi già pronti: si riformattano (allocando una stringa) solo quando cambia il valore.
var _score_text: String = "00000000"
var _acc_text: String = "100,00%"
var _combo_fx := ComboText.new()
## Testo della combo (letto dai test di prestazione; il disegno lo fa _combo_fx).
var _combo_text: String = ""
var _font: Font
var _mono: Font


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_font = get_theme_default_font()
	# numeri dell'HUD: condensato Bold con cifre tabulari (il punteggio non "balla")
	_mono = GameTypography.get_hud_numeric_font()
	_combo_fx.suffix = "×"


## Chiamata a ogni frame dal gameplay: confronta interi, e solo se qualcosa di VISIBILE è
## cambiato aggiorna i testi e chiede un nuovo _draw(). Nessuna allocazione se non cambia nulla.
func set_values(hp: float, score: int, accuracy: float, progress: float, combo: int) -> void:
	var hp_q: int = roundi(clampf(hp, 0.0, 1.0) * HP_STEPS)
	var acc_q: int = roundi(clampf(accuracy, 0.0, 1.0) * ACC_STEPS)
	var progress_q: int = roundi(clampf(progress, 0.0, 1.0) * PROGRESS_STEPS)
	if hp_q == _hp_q and score == _score and acc_q == _acc_q and progress_q == _progress_q and combo == _combo:
		return
	_hp_q = hp_q
	_hp = float(hp_q) / HP_STEPS
	_progress_q = progress_q
	_progress = float(progress_q) / PROGRESS_STEPS
	if score != _score:
		_score = score
		_score_text = "%08d" % score
	if acc_q != _acc_q:
		_acc_q = acc_q
		_acc_text = ("%.2f%%" % (acc_q / 100.0)).replace(".", ",")
	if combo != _combo:
		_combo = combo
		_combo_text = "%d×" % combo
		_combo_fx.set_combo(combo, Time.get_ticks_usec())
	queue_redraw()


func _draw() -> void:
	var safe: Rect2 = safe_rect if safe_rect.size.x > 0.0 else Rect2(Vector2.ZERO, size)
	var m: float = 14.0
	# --- salute ---
	var bar := Rect2(safe.position.x + m, safe.position.y + m, minf(320.0, safe.size.x * 0.3), 12.0)
	if show_health:
		_draw_health(bar)
	_draw_rest(safe, m, bar)


func _draw_health(bar: Rect2) -> void:
	draw_rect(bar, Color(Palette.SURFACE_ELEVATED, 0.9))
	var fill_c: Color = Palette.ACCENT_MANIA
	if is_taiko:
		fill_c = Palette.ACCENT_GOLD if _hp >= 0.5 else Palette.ACCENT_KAT
	elif _hp < 0.25:
		fill_c = Palette.ACCENT_DON
	draw_rect(Rect2(bar.position, Vector2(bar.size.x * clampf(_hp, 0.0, 1.0), bar.size.y)), fill_c)
	# bordo con quattro rettangoli pieni invece di draw_rect(filled=false), che è una linea
	# spezzata: così tutti i rettangoli dell'HUD restano nello stesso batch
	draw_rect(Rect2(bar.position.x, bar.position.y, bar.size.x, 1.0), Palette.BORDER)
	draw_rect(Rect2(bar.position.x, bar.end.y - 1.0, bar.size.x, 1.0), Palette.BORDER)
	draw_rect(Rect2(bar.position.x, bar.position.y, 1.0, bar.size.y), Palette.BORDER)
	draw_rect(Rect2(bar.end.x - 1.0, bar.position.y, 1.0, bar.size.y), Palette.BORDER)
	if is_taiko:
		# tacca della norma al 50%: netta e dorata
		var nx: float = bar.position.x + bar.size.x * 0.5
		draw_rect(Rect2(nx - 1.5, bar.position.y - 4.0, 3.0, bar.size.y + 8.0), Palette.ACCENT_GOLD)


func _draw_rest(safe: Rect2, m: float, bar: Rect2) -> void:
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
	if show_combo:
		var now_usec: int = Time.get_ticks_usec()
		_combo_fx.draw(self, Vector2(bar.position.x + 60.0, bar.end.y + 26.0), 30, now_usec)
		if _combo_fx.is_animating(now_usec):
			queue_redraw()
	if badge != "":
		draw_string(_font, Vector2(safe.position.x, safe.position.y + m + 12.0), badge, HORIZONTAL_ALIGNMENT_CENTER, safe.size.x, 18, Palette.ACCENT_GOLD)
