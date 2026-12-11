## Gruppo di chip mutuamente esclusivi (es. Tutte / 4K / Tamburo, Classica / Moderna).
## `selected(index)` arriva solo quando l'utente cambia scelta.
class_name UiChoiceChips
extends HBoxContainer

signal selected(index: int)

var buttons: Array[Button] = []
var _group := ButtonGroup.new()


func _init(labels: Array, current: int = 0) -> void:
	add_theme_constant_override("separation", 8)
	for i in labels.size():
		var b: Button = Ui.chip(String(labels[i]), _group)
		b.button_pressed = i == current
		var idx: int = i
		b.pressed.connect(func() -> void: selected.emit(idx))
		add_child(b)
		buttons.append(b)


func set_selected(index: int) -> void:
	for i in buttons.size():
		buttons[i].set_pressed_no_signal(i == index)


func get_selected() -> int:
	for i in buttons.size():
		if buttons[i].button_pressed:
			return i
	return -1
