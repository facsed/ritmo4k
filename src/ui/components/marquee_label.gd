## Etichetta a scorrimento per il titolo SELEZIONATO (Song Select, hub), v0.6 piano 3.2.
## Se il testo sta nello spazio resta ferma; se è più largo scorre avanti e indietro a 36 px/s
## con 1,5 s di pausa agli estremi. Non allarga mai il layout: è un Control con clip_contents e
## larghezza minima ~0, la Label vera è una figlia posizionata a mano.
class_name MarqueeLabel
extends Control

const MARQUEE_SPEED_PX_S := 36.0
const PAUSE_S := 1.5

var label: Label
var text: String = "":
	set(value):
		text = value
		if label != null:
			label.text = value
			label.tooltip_text = value
		_offset = 0.0
		_pause = PAUSE_S
		_dir = 1.0
		_relayout()

var _offset: float = 0.0
var _pause: float = PAUSE_S
var _dir: float = 1.0


func _init(p_text: String = "", variation: String = "") -> void:
	clip_contents = true
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mouse_filter = Control.MOUSE_FILTER_PASS
	label = Label.new()
	label.theme_type_variation = variation
	label.autowrap_mode = TextServer.AUTOWRAP_OFF
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(label)
	text = p_text
	resized.connect(_relayout)


## Altezza minima = quella della riga; larghezza minima 0 (non spinge mai il genitore).
func _get_minimum_size() -> Vector2:
	return Vector2(0.0, label.get_combined_minimum_size().y if label != null else 0.0)


## Larghezza del testo (px) con il font e la dimensione della Label.
func text_width() -> float:
	if label == null:
		return 0.0
	var font: Font = label.get_theme_font("font")
	var fs: int = label.get_theme_font_size("font_size")
	return font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x if font != null else 0.0


## true se il testo non sta nello spazio e quindi scorre.
func is_scrolling() -> bool:
	return text_width() > size.x + 0.5


func _relayout() -> void:
	if label == null:
		return
	var w: float = maxf(size.x, text_width())
	label.size = Vector2(w, size.y)
	label.position = Vector2(-_offset, 0.0)
	set_process(is_scrolling())
	if not is_scrolling():
		_offset = 0.0
		label.position = Vector2.ZERO
	update_minimum_size()


func _process(delta: float) -> void:
	var extra: float = text_width() - size.x
	if extra <= 0.5:
		set_process(false)
		return
	if _pause > 0.0:
		_pause -= delta
		return
	_offset += _dir * MARQUEE_SPEED_PX_S * delta
	if _offset >= extra:
		_offset = extra
		_dir = -1.0
		_pause = PAUSE_S
	elif _offset <= 0.0:
		_offset = 0.0
		_dir = 1.0
		_pause = PAUSE_S
	label.position.x = -_offset
