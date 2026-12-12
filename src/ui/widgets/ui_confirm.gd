## Richiesta di conferma a tutto schermo (sfondo scuro + riquadro con due pulsanti grandi).
## Uso: var c := UiConfirm.new(); add_child(c); c.ask("Titolo", "Testo", "Sì", "No")
## e i segnali confirmed / cancelled. Il pulsante "No" è quello sicuro e prende il focus.
class_name UiConfirm
extends Control

signal confirmed
signal cancelled

var _title: Label
var _text: Label
var _yes: Button
var _no: Button


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP  # i tocchi non passano allo schermo sotto
	z_index = 40
	visible = false
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.65)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	var card := Ui.card("CardPanel")
	card.custom_minimum_size.x = 520
	center.add_child(card)
	var col := Ui.vbox(14)
	card.add_child(col)
	_title = Ui.label("", "HeaderLabel")
	col.add_child(_title)
	_text = Ui.label("")
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text.custom_minimum_size.x = 480
	col.add_child(_text)
	var row := Ui.hbox(10)
	col.add_child(row)
	_no = Ui.button("", func() -> void:
		visible = false
		cancelled.emit(), "", 64)
	Ui.expand(_no)
	row.add_child(_no)
	_yes = Ui.button("", func() -> void:
		visible = false
		confirmed.emit(), "AccentButton", 64)
	Ui.expand(_yes)
	row.add_child(_yes)


func ask(title: String, text: String, yes_text: String, no_text: String) -> void:
	_title.text = title
	_text.text = text
	_yes.text = yes_text
	_no.text = no_text
	visible = true
	_no.grab_focus.call_deferred()


## Chiude come "No" (es. secondo Esc / tasto Indietro).
func dismiss() -> void:
	if visible:
		visible = false
		cancelled.emit()
