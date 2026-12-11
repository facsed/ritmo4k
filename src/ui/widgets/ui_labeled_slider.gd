## Riga "etichetta — slider — valore", alta e comoda per il pollice.
## `formatter` trasforma il valore in testo (default: numero con virgola).
class_name UiLabeledSlider
extends HBoxContainer

## Emesso a ogni movimento (anteprima dal vivo).
signal value_changed(value: float)

var slider: HSlider
var value_label: Label
var formatter: Callable


func _init(title: String, min_v: float, max_v: float, step_v: float, value: float,
		p_formatter: Callable = Callable()) -> void:
	formatter = p_formatter
	custom_minimum_size.y = UiTheme.TOUCH_MIN + 8
	var name_label := Ui.label(title)
	name_label.custom_minimum_size.x = 240
	name_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(name_label)

	slider = HSlider.new()
	slider.min_value = min_v
	slider.max_value = max_v
	slider.step = step_v
	slider.value = value
	slider.custom_minimum_size = Vector2(200, UiTheme.TOUCH_MIN)
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	slider.focus_mode = Control.FOCUS_ALL
	add_child(slider)

	value_label = Ui.mono("", UiTheme.FONT_SIZE, Palette.ACCENT_MANIA)
	value_label.custom_minimum_size.x = 110
	value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	add_child(value_label)
	_refresh(value)
	slider.value_changed.connect(func(v: float) -> void:
		_refresh(v)
		value_changed.emit(v))


func set_value_no_signal(v: float) -> void:
	slider.set_value_no_signal(v)
	_refresh(v)


func _refresh(v: float) -> void:
	value_label.text = formatter.call(v) if formatter.is_valid() else UiFormat.decimal(v, 2 if slider.step < 0.1 else (1 if slider.step < 1.0 else 0))
