## Regolazione a due righe. Drag e passi singoli condividono il Range nativo.
class_name UiLabeledSlider
extends VBoxContainer

signal value_changed(value: float)

const Style := preload("res://src/ui/widgets/library_controls.gd")
const HOLD_SEC := 0.4
const REPEAT_SEC := 0.05
var slider: HSlider
var value_label: Label
var formatter: Callable
var _minus: Button
var _plus: Button


func _init(title: String, min_v: float, max_v: float, step_v: float, value: float,
		p_formatter: Callable = Callable()) -> void:
	formatter = p_formatter
	add_theme_constant_override("separation", 3)
	var head := Ui.hbox(10)
	add_child(head)
	var name_label := Ui.label(title)
	name_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	head.add_child(Ui.expand(name_label))
	value_label = Ui.mono("", 20, Palette.MOONLIGHT)
	value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	head.add_child(value_label)
	var row := Ui.hbox(12)
	add_child(row)
	slider = HSlider.new()
	slider.accessibility_name = title
	slider.min_value = min_v
	slider.max_value = max_v
	slider.step = step_v
	slider.value = value
	slider.custom_minimum_size = Vector2(92,56)
	slider.focus_mode = Control.FOCUS_ALL
	slider.scrollable = false
	for state in ["slider","grabber_area","grabber_area_highlight"]:
		slider.add_theme_stylebox_override(state,UiTheme.box(Color.TRANSPARENT,Color.TRANSPARENT,0,0,0,1))
	for state in ["grabber","grabber_highlight"]:
		slider.add_theme_icon_override(state,Style.icon("diamond"))
	var track := Control.new()
	track.mouse_filter = Control.MOUSE_FILTER_IGNORE
	track.custom_minimum_size = Vector2(92,56)
	_minus = _stepper("−", -1, title)
	_plus = _stepper("+", 1, title)
	row.add_child(_minus)
	row.add_child(Ui.expand(track))
	track.draw.connect(_draw_scale.bind(track))
	track.add_child(slider)
	slider.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	row.add_child(_plus)
	_refresh(slider.value)
	slider.value_changed.connect(func(v: float) -> void:
		_refresh(v)
		value_changed.emit(v))


func _stepper(caption: String, direction: int, title: String) -> Button:
	var b: Button = Ui.button(caption, Callable(), "", 56)
	# Un tocco = un passo; tenendo premuto il valore corre, così anche 0–100 si percorre in fretta.
	var repeated: Array[bool] = [false]
	var repeat := Timer.new()
	add_child(repeat)
	b.button_down.connect(func() -> void:
		repeated[0] = false
		repeat.start(HOLD_SEC))
	b.button_up.connect(repeat.stop)
	b.pressed.connect(func() -> void:
		if not repeated[0]:
			slider.value += direction * slider.step)
	repeat.timeout.connect(func() -> void:
		if b.disabled or not b.is_pressed():
			repeat.stop()
			return
		repeated[0] = true
		slider.value += direction * slider.step
		repeat.start(REPEAT_SEC))
	b.custom_minimum_size.x = 56
	b.add_theme_font_size_override("font_size", 28)
	b.accessibility_name = ("Aumenta " if direction > 0 else "Riduci ") + title
	return b


func _draw_scale(track: Control) -> void:
	var y := track.size.y * 0.5
	var w := track.size.x
	track.draw_line(Vector2(0,y),Vector2(w,y),Palette.MIST,1.5,true)
	var divisions := clampi(int(w / 100),1,6) * 10
	for i in divisions + 1:
		var x := w * i / divisions
		var h := 14 if i % 5 == 0 else 6
		track.draw_line(Vector2(x,y-h),Vector2(x,y+h),Color(Palette.MIST,0.85),1.5,true)


func set_value_no_signal(v: float) -> void:
	slider.set_value_no_signal(v)
	_refresh(slider.value)


func _refresh(v: float) -> void:
	value_label.text = formatter.call(v) if formatter.is_valid() else UiFormat.decimal(v, 2 if slider.step < 0.1 else (1 if slider.step < 1.0 else 0))
	_minus.disabled = is_equal_approx(v,slider.min_value)
	_plus.disabled = is_equal_approx(v,slider.max_value)
