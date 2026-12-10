## Schermata segnaposto: la usano le scene non ancora implementate.
## Ogni agente sostituisce la propria scena con quella vera.
extends Control


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var bg := ColorRect.new()
	bg.color = Palette.BG_CANVAS
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var box := VBoxContainer.new()
	box.set_anchors_preset(Control.PRESET_CENTER)
	add_child(box)
	var l := Label.new()
	l.text = "In costruzione:\n" + scene_file_path.get_file()
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(l)
	var b := Button.new()
	b.text = "Indietro"
	b.pressed.connect(func() -> void: Router.back())
	box.add_child(b)
