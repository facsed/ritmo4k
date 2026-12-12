## Barre orizzontali della distribuzione dei giudizi (schermata Risultati).
## Ogni riga: nome del giudizio, barra proporzionale (colore `Palette.judgement_color`), conteggio.
class_name JudgementBars
extends Control

const ROW_H := 30.0

## Voci: [{ "judgement": Judgement.Type, "label": String, "count": int }]
var rows: Array[Dictionary] = []
var _font: Font
var _mono: Font


func _ready() -> void:
	_font = UiTheme.default_font()
	_mono = UiTheme.mono_font()


func setup(p_rows: Array[Dictionary]) -> void:
	rows = p_rows
	custom_minimum_size.y = rows.size() * ROW_H
	queue_redraw()


func _draw() -> void:
	var max_count: int = 1
	for r in rows:
		max_count = maxi(max_count, int(r["count"]))
	var label_w: float = 92.0
	var count_w: float = 70.0
	var bar_w: float = maxf(10.0, size.x - label_w - count_w - 12)
	for i in rows.size():
		var r: Dictionary = rows[i]
		var y: float = i * ROW_H
		var c: Color = r["color"] if r.has("color") else Palette.judgement_color(r["judgement"])
		draw_string(_font, Vector2(0, y + 21), String(r["label"]), HORIZONTAL_ALIGNMENT_LEFT, label_w, 16, c)
		var track := Rect2(label_w, y + 7, bar_w, ROW_H - 14)
		draw_rect(track, Color(Palette.BG_CANVAS, 0.8))
		var f: float = float(r["count"]) / max_count
		if f > 0.0:
			draw_rect(Rect2(track.position, Vector2(maxf(3.0, track.size.x * f), track.size.y)), c)
		draw_string(_mono, Vector2(label_w + bar_w + 6, y + 21), str(int(r["count"])), HORIZONTAL_ALIGNMENT_RIGHT, count_w, 16, Palette.TEXT_PRIMARY)
