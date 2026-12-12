## Piccole fabbriche di controlli già configurati (tema, misure touch), così le schermate
## restano corte e leggibili. Tutto statico: `Ui.button("Gioca", _on_play, "AccentButton")`.
class_name Ui
extends RefCounted


static func label(text: String, variation: String = "", align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = align
	if variation != "":
		l.theme_type_variation = variation
	return l


## Etichetta con il font monospace (numeri: punteggio, BPM, UR).
static func mono(text: String, size: int = UiTheme.FONT_SIZE, color: Color = Palette.TEXT_PRIMARY) -> Label:
	var l := label(text, "MonoLabel")
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	return l


## Pulsante con altezza minima touch. `on_press` può essere un Callable vuoto.
static func button(text: String, on_press: Callable = Callable(), variation: String = "",
		min_height: float = UiTheme.BUTTON_HEIGHT) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(UiTheme.TOUCH_MIN, min_height)
	b.focus_mode = Control.FOCUS_ALL
	if variation != "":
		b.theme_type_variation = variation
	if on_press.is_valid():
		b.pressed.connect(on_press)
	return b


## Chip filtro (toggle). Se `group` è dato, i chip si escludono a vicenda.
static func chip(text: String, group: ButtonGroup = null) -> Button:
	var b := button(text, Callable(), "ChipButton", UiTheme.TOUCH_MIN)
	b.toggle_mode = true
	b.button_group = group
	return b


## Interruttore on/off con etichetta (CheckButton), alto almeno 48 px.
static func toggle(text: String, value: bool, on_toggle: Callable) -> CheckButton:
	var c := CheckButton.new()
	c.text = text
	c.button_pressed = value
	c.custom_minimum_size.y = UiTheme.TOUCH_MIN
	c.toggled.connect(on_toggle)
	return c


static func hbox(sep: int = -1) -> HBoxContainer:
	var h := HBoxContainer.new()
	if sep >= 0:
		h.add_theme_constant_override("separation", sep)
	return h


static func vbox(sep: int = -1) -> VBoxContainer:
	var v := VBoxContainer.new()
	if sep >= 0:
		v.add_theme_constant_override("separation", sep)
	return v


## Pannello-carta con un VBox dentro (restituisce il pannello; il VBox è il primo figlio).
static func card(variation: String = "CardPanel") -> PanelContainer:
	var p := PanelContainer.new()
	p.theme_type_variation = variation
	return p


## Riempitivo elastico (spinge gli elementi successivi a destra o in basso).
static func spacer(vertical: bool = false) -> Control:
	var c := Control.new()
	if vertical:
		c.size_flags_vertical = Control.SIZE_EXPAND_FILL
	else:
		c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c


## Rende un controllo elastico in orizzontale e/o in verticale.
static func expand(c: Control, h: bool = true, v: bool = false, ratio: float = 1.0) -> Control:
	if h:
		c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		c.size_flags_stretch_ratio = ratio
	if v:
		c.size_flags_vertical = Control.SIZE_EXPAND_FILL
	return c


## Badge colorato (sigla della modalità o di una mod, difficoltà, tag). v0.6: il testo è una
## pill di UiTextPolicy (max 140 px con "…"), quindi un nome lunghissimo non allarga il layout.
static func badge(text: String, color: Color, max_width: float = UiTextPolicy.TAG_PILL_MAX_WIDTH_PX) -> PanelContainer:
	var p := PanelContainer.new()
	var sb := UiTheme.box(Color(color, 0.16), color, 1, 8, 8, 2)
	p.add_theme_stylebox_override("panel", sb)
	var l := label(text)
	l.add_theme_color_override("font_color", color)
	l.add_theme_font_size_override("font_size", UiTheme.FONT_SIZE_SMALL)
	UiTextPolicy.pill(l, max_width)
	p.add_child(l)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.size_flags_vertical = Control.SIZE_SHRINK_CENTER  # dentro un HBox non si allunga
	return p


## Nome e colore della modalità per badge e card ("4K" / "Tamburo").
static func mode_name(mode: int, key_count: int = 4) -> String:
	if mode == BeatmapData.Mode.TAIKO:
		return "Tamburo"
	return "%dK" % key_count


static func mode_color(mode: int) -> Color:
	return Palette.ACCENT_DON if mode == BeatmapData.Mode.TAIKO else Palette.ACCENT_MANIA
