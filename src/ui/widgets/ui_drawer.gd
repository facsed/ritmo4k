## Pannello laterale a comparsa (drawer) da destra, con velo scuro dietro.
## Toccare il velo, il pulsante ✕ o premere Indietro lo chiude.
## Il contenuto si aggiunge a `content` (VBox dentro uno ScrollContainer).
class_name UiDrawer
extends Control

signal closed

var content: VBoxContainer
var title_label: Label
var panel_width: float = 440.0
var is_open: bool = false

var _veil: ColorRect
var _panel: PanelContainer
var _header: HBoxContainer
var _tween: Tween


func _init(title: String = "", width: float = 440.0) -> void:
	panel_width = width
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	z_index = 20

	_veil = ColorRect.new()
	_veil.color = Color(0, 0, 0, 0.55)
	_veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_veil.gui_input.connect(_on_veil_input)
	add_child(_veil)

	_panel = PanelContainer.new()
	_panel.theme_type_variation = "ElevatedPanel"
	_panel.anchor_left = 1.0
	_panel.anchor_right = 1.0
	_panel.anchor_bottom = 1.0
	_panel.offset_left = -panel_width
	add_child(_panel)

	var col := Ui.vbox()
	_panel.add_child(col)
	_header = Ui.hbox()
	col.add_child(_header)
	title_label = Ui.label(title, "HeaderLabel")
	Ui.expand(title_label)
	_header.add_child(title_label)
	var close := Ui.button("✕", close_drawer, "GhostButton")
	close.custom_minimum_size = Vector2(UiTheme.BUTTON_HEIGHT, UiTheme.BUTTON_HEIGHT)
	close.tooltip_text = "Chiudi"
	_header.add_child(close)

	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	Ui.expand(scroll, true, true)
	col.add_child(scroll)
	content = Ui.vbox(8)
	Ui.expand(content)
	scroll.add_child(content)


## Cambia la larghezza anche a pannello aperto (rotazione dello schermo).
func set_panel_width(width: float) -> void:
	panel_width = width
	# Uno scorrimento in corso punterebbe alla posizione di prima: lo si conclude subito.
	if _tween != null and _tween.is_valid():
		_tween.kill()
		_veil.modulate.a = 1.0 if is_open else 0.0
		visible = is_open
	_panel.offset_left = -width
	_panel.offset_right = 0.0


## Riga dell'intestazione (accanto al titolo) dove aggiungere badge o pulsanti.
func header() -> HBoxContainer:
	return _header


func open() -> void:
	if is_open:
		return
	is_open = true
	visible = true
	_animate(0.0, 1.0)


func close_drawer() -> void:
	if not is_open:
		return
	is_open = false
	_animate(panel_width, 0.0)
	closed.emit()


func toggle() -> void:
	if is_open:
		close_drawer()
	else:
		open()


## Scorrimento del pannello + dissolvenza del velo (150 ms: leggero, non rallenta).
func _animate(slide_to: float, veil_to: float) -> void:
	if _tween != null and _tween.is_valid():
		_tween.kill()
	if veil_to > 0.0:
		_panel.position.x = size.x
		_veil.modulate.a = 0.0
	_tween = create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_tween.tween_property(_panel, "position:x", size.x - panel_width + slide_to, 0.15)
	_tween.tween_property(_veil, "modulate:a", veil_to, 0.15)
	if veil_to == 0.0:
		_tween.chain().tween_callback(func() -> void: visible = false)


func _on_veil_input(e: InputEvent) -> void:
	var tap: bool = (e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT) \
			or (e is InputEventScreenTouch and e.pressed)
	if tap:
		close_drawer()
		accept_event()
