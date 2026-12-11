## Pannello della modalità Pratica (in alto al centro): sposta i punti A e B del loop,
## li fissa al tempo attuale e cambia il rate al volo. Il gameplay applica le modifiche.
class_name PracticePanel
extends PanelContainer

## what: "a" | "b" | "rate"; delta: ms per A/B (0 = "qui", al tempo attuale), passi di 0,05 per il rate.
signal changed(what: String, delta: float)

var _info: Label


func _ready() -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(Palette.SURFACE_ELEVATED, 0.92)
	sb.border_color = Palette.BORDER
	sb.set_border_width_all(Palette.BORDER_WIDTH)
	sb.set_corner_radius_all(Palette.CORNER_RADIUS)
	sb.set_content_margin_all(8)
	add_theme_stylebox_override("panel", sb)
	var col := VBoxContainer.new()
	add_child(col)
	_info = Label.new()
	_info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(_info)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	col.add_child(row)
	for spec in [["A −1s", "a", -1000.0], ["A qui", "a", 0.0], ["A +1s", "a", 1000.0],
			["B −1s", "b", -1000.0], ["B qui", "b", 0.0], ["B +1s", "b", 1000.0],
			["Rate −", "rate", -0.05], ["Rate +", "rate", 0.05]]:
		var b := Button.new()
		b.text = spec[0]
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(64, 40)
		var what: String = spec[1]
		var delta: float = spec[2]
		b.pressed.connect(func() -> void:
			Sfx.play("ui_tap")
			changed.emit(what, delta))
		row.add_child(b)


func set_info(a_ms: float, b_ms: float, rate: float) -> void:
	_info.text = "Pratica  ·  A %s  –  B %s  ·  %s×" % [_mmss(a_ms), _mmss(b_ms), ("%.2f" % rate).replace(".", ",")]


static func _mmss(ms: float) -> String:
	var s: float = maxf(0.0, ms) / 1000.0
	return "%d:%04.1f" % [int(s) / 60, fmod(s, 60.0)]
