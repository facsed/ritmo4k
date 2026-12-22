## Menu di pausa (e schermata "fallito") della partita. Qui i Button vanno bene: non è input di gioco.
## Il gameplay ascolta i segnali e aggiorna i valori mostrati con set_values().
class_name PauseMenu
extends Control

signal resume_requested
signal retry_requested
signal quit_requested
signal offset_step(delta_ms: float)
signal speed_step(delta: int)

var _title: Label
var _box: VBoxContainer
var _resume: Button
var _retry: Button
var _offset_row: HBoxContainer
var _speed_row: HBoxContainer
var _offset_label: Label
var _speed_label: Label
var _countdown: Label


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(Palette.NIGHT, 0.80)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var panel := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(Palette.OCEAN, 0.96)
	sb.border_color = Color(Palette.MIST, 0.55)
	sb.set_border_width_all(Palette.BORDER_WIDTH)
	sb.set_corner_radius_all(Palette.CORNER_RADIUS)
	sb.set_content_margin_all(24)
	panel.add_theme_stylebox_override("panel", sb)
	center.add_child(panel)
	_box = VBoxContainer.new()
	_box.add_theme_constant_override("separation", 12)
	_box.custom_minimum_size = Vector2(340, 0)
	panel.add_child(_box)
	theme = UiTheme.get_theme()
	_title = Label.new()
	_title.add_theme_font_override("font", preload("res://assets/fonts/SourceSerif4.ttf"))
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title.add_theme_font_size_override("font_size", 36)
	_box.add_child(_title)
	_resume = _button("Riprendi", func() -> void: resume_requested.emit())
	_set_primary(_resume, true)
	_retry = _button("Riprova", func() -> void: retry_requested.emit())
	_offset_row = _stepper("Offset", func() -> void: offset_step.emit(-5.0), func() -> void: offset_step.emit(5.0))
	_offset_label = _offset_row.get_child(1) as Label
	_speed_row = _stepper("Velocità", func() -> void: speed_step.emit(-1), func() -> void: speed_step.emit(1))
	_speed_label = _speed_row.get_child(1) as Label
	_button("Esci", func() -> void: quit_requested.emit())
	_countdown = Label.new()
	_countdown.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_countdown.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_countdown.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_countdown.add_theme_font_size_override("font_size", 96)
	_countdown.add_theme_color_override("font_color", Palette.IVORY)
	_countdown.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_countdown.visible = false
	hide()


## mode: "pausa" oppure "fallito" (solo Riprova ed Esci).
func open(mode: String) -> void:
	var failed: bool = mode == "fallito"
	_title.text = "Partita fallita" if failed else "Pausa"
	_title.add_theme_color_override("font_color", Palette.ACCENT_RED if failed else Palette.MOONLIGHT)
	_resume.visible = not failed
	_offset_row.visible = not failed
	# Da fallita l'azione principale è Riprova: stesso stile e fuoco di Riprendi nella pausa.
	_set_primary(_retry, failed)
	_speed_row.visible = not failed
	show()
	(_retry if failed else _resume).grab_focus()


## Stile del pulsante principale (avorio, testo scuro) o ritorno allo stile del tema.
func _set_primary(b: Button, on: bool) -> void:
	for state in ["normal", "hover", "pressed", "hover_pressed"]:
		var colour_name: String = "font_color" if state == "normal" else "font_" + state + "_color"
		if on:
			var fill := Palette.IVORY if state == "normal" else Palette.LAVENDER
			b.add_theme_stylebox_override(state, UiTheme.box(fill, fill, 1, 5, 10, 6))
			b.add_theme_color_override(colour_name, Palette.OCEAN)
		else:
			b.remove_theme_stylebox_override(state)
			b.remove_theme_color_override(colour_name)
	if on:
		b.add_theme_color_override("font_focus_color", Palette.OCEAN)
		b.add_theme_stylebox_override("focus", UiTheme.box(Color.TRANSPARENT, Palette.LAVENDER, 3, 5, 10, 6))
	else:
		b.remove_theme_color_override("font_focus_color")
		b.remove_theme_stylebox_override("focus")


func set_values(offset_text: String, speed_text: String) -> void:
	_offset_label.text = offset_text
	_speed_label.text = speed_text


## Etichetta del conto alla rovescia (va aggiunta al gameplay, fuori dal menu nascosto).
func countdown_label() -> Label:
	return _countdown


func _button(text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, 52)
	b.focus_mode = Control.FOCUS_ALL
	b.pressed.connect(func() -> void:
		Sfx.play("ui_tap")
		cb.call())
	_box.add_child(b)
	return b


func _stepper(text: String, minus: Callable, plus: Callable) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	var l := Label.new()
	l.text = text
	l.custom_minimum_size = Vector2(90, 0)
	row.add_child(l)
	var value := Label.new()
	value.add_theme_font_override("font", UiTheme.mono_font())
	value.add_theme_color_override("font_color", Palette.LAVENDER)
	value.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	row.add_child(value)
	for pair in [["−", minus], ["+", plus]]:
		var b := Button.new()
		b.text = pair[0]
		b.custom_minimum_size = Vector2(52, 52)
		var cb: Callable = pair[1]
		b.pressed.connect(func() -> void:
			Sfx.play("ui_tap")
			cb.call())
		row.add_child(b)
	_box.add_child(row)
	return row
