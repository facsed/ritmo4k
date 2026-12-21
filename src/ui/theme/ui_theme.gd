## Tema procedurale dell'interfaccia ("Cyber-Tactile Arcade Minimalist", docs/SPEC.md).
## Costruisce un unico `Theme` a partire dai token di `Palette`: niente immagini, solo
## StyleBoxFlat e texture generate al volo, quindi nitido su qualsiasi densità di pixel.
## Uso: `root.theme = UiTheme.get_theme()` sulla radice di ogni schermata (il tema globale
## nel project.godot è dell'Orchestrator; finché non c'è lo applichiamo da codice).
##
## Varianti di tipo disponibili (`control.theme_type_variation = "..."`):
##   Button:         "AccentButton" (azione primaria), "GhostButton" (senza sfondo),
##                   "ChipButton" (filtro a pillola, toggle), "BigTile" (pulsantone dell'hub)
##   PanelContainer: "CardPanel" (superficie scura), "ElevatedPanel" (in primo piano)
##   Label:          "TitleLabel", "HeaderLabel", "MutedLabel", "MonoLabel", "SmallLabel"
class_name UiTheme
extends RefCounted

## Misure condivise (in pixel del viewport di riferimento 1280×720).
const TOUCH_MIN := 48.0        ## lato minimo di un bersaglio touch
const BUTTON_HEIGHT := 56.0    ## altezza dei pulsanti principali
const PADDING := 16.0          ## margine esterno delle schermate
const GAP := 12.0              ## spazio tra blocchi

const FONT_SIZE := 18
const FONT_SIZE_SMALL := 14
const FONT_SIZE_HEADER := 24
const FONT_SIZE_TITLE := 40

## Colore dei bordi "attivi" (focus, selezione): accento 4K.
const FOCUS := Palette.ACCENT_MANIA

static var _theme: Theme = null
static var _mono: Font = null


## Tema condiviso (costruito una sola volta e poi riusato da tutte le schermate).
static func get_theme() -> Theme:
	if _theme == null:
		_theme = _build()
	return _theme


## Font monospace per numeri (punteggio, BPM, UR). Se il sistema non ne ha uno,
## SystemFont ricade sul font predefinito di Godot.
static func mono_font() -> Font:
	if _mono == null:
		var f := SystemFont.new()
		f.font_names = PackedStringArray(["Cascadia Mono", "Consolas", "JetBrains Mono", "Roboto Mono",
				"Droid Sans Mono", "DejaVu Sans Mono", "Menlo", "monospace"])
		f.font_weight = 500
		_mono = f
	return _mono


## Font normale (quello predefinito di Godot: nessun font scaricato).
static func default_font() -> Font:
	return ThemeDB.fallback_font


## StyleBoxFlat con angoli arrotondati e bordo sottile (mattone base di tutto il tema).
static func box(bg: Color, border: Color = Palette.BORDER, border_w: int = Palette.BORDER_WIDTH,
		radius: int = Palette.CORNER_RADIUS, pad_h: float = 16.0, pad_v: float = 10.0) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(border_w)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = pad_h
	sb.content_margin_right = pad_h
	sb.content_margin_top = pad_v
	sb.content_margin_bottom = pad_v
	sb.anti_aliasing = true
	return sb


## Colore schiarito/scurito senza uscire dalla palette (per hover e pressione).
static func shade(c: Color, amount: float) -> Color:
	return c.lightened(amount) if amount >= 0.0 else c.darkened(-amount)


static func _build() -> Theme:
	var t := Theme.new()
	t.default_font = default_font()
	t.default_font_size = FONT_SIZE

	_build_buttons(t)
	_build_panels(t)
	_build_labels(t)
	_build_inputs(t)
	_build_sliders_and_scroll(t)
	_build_popups(t)
	_build_resonance(t)
	return t


static func _set_button_boxes(t: Theme, type: String, normal: Color, border: Color,
		radius: int = Palette.CORNER_RADIUS, pad_h: float = 18.0) -> void:
	t.set_stylebox("normal", type, box(normal, border, 1, radius, pad_h))
	t.set_stylebox("hover", type, box(shade(normal, 0.08), shade(border, 0.15), 1, radius, pad_h))
	t.set_stylebox("pressed", type, box(shade(normal, -0.15), FOCUS, 2, radius, pad_h))
	t.set_stylebox("hover_pressed", type, box(shade(normal, -0.1), FOCUS, 2, radius, pad_h))
	t.set_stylebox("disabled", type, box(Palette.SURFACE_CARD.darkened(0.2), Palette.BORDER, 1, radius, pad_h))
	# Il focus (tastiera/gamepad) è un contorno ben visibile sopra lo stile normale.
	var focus := box(Color(0, 0, 0, 0), FOCUS, 2, radius, pad_h)
	focus.draw_center = false
	t.set_stylebox("focus", type, focus)


static func _build_buttons(t: Theme) -> void:
	_set_button_boxes(t, "Button", Palette.SURFACE_ELEVATED, Palette.BORDER)
	for type in ["Button", "OptionButton", "CheckButton", "CheckBox", "MenuButton"]:
		t.set_color("font_color", type, Palette.TEXT_PRIMARY)
		t.set_color("font_hover_color", type, Color.WHITE)
		t.set_color("font_pressed_color", type, Color.WHITE)
		t.set_color("font_hover_pressed_color", type, Color.WHITE)
		t.set_color("font_focus_color", type, Palette.TEXT_PRIMARY)
		t.set_color("font_disabled_color", type, Palette.TEXT_MUTED.darkened(0.3))
	t.set_constant("h_separation", "Button", 10)

	# Azione primaria (GIOCA, Salva...): sfondo accento e testo scuro per il contrasto.
	t.set_type_variation("AccentButton", "Button")
	_set_button_boxes(t, "AccentButton", Palette.ACCENT_MANIA, Palette.ACCENT_MANIA)
	t.set_stylebox("pressed", "AccentButton", box(shade(Palette.ACCENT_MANIA, -0.2), Color.WHITE, 2))
	for k in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]:
		t.set_color(k, "AccentButton", Palette.BG_CANVAS)

	# Pulsante "fantasma": solo testo, per azioni secondarie (Indietro).
	t.set_type_variation("GhostButton", "Button")
	_set_button_boxes(t, "GhostButton", Color(Palette.SURFACE_CARD, 0.0), Color(Palette.BORDER, 0.0))
	t.set_color("font_color", "GhostButton", Palette.TEXT_MUTED)

	# Chip filtro: pillola, evidenziata quando premuta (toggle_mode).
	t.set_type_variation("ChipButton", "Button")
	_set_button_boxes(t, "ChipButton", Palette.SURFACE_CARD, Palette.BORDER, 24, 18)
	var chip_on := box(Color(Palette.ACCENT_MANIA, 0.18), Palette.ACCENT_MANIA, 2, 24, 18)
	t.set_stylebox("pressed", "ChipButton", chip_on)
	t.set_stylebox("hover_pressed", "ChipButton", chip_on)
	t.set_color("font_pressed_color", "ChipButton", Palette.ACCENT_MANIA)
	t.set_color("font_hover_pressed_color", "ChipButton", Palette.ACCENT_MANIA)
	t.set_font_size("font_size", "ChipButton", 16)

	# Pulsantone dell'hub: carta grande, testo grande.
	t.set_type_variation("BigTile", "Button")
	_set_button_boxes(t, "BigTile", Palette.SURFACE_CARD, Palette.BORDER, 16, 24)
	t.set_font_size("font_size", "BigTile", 24)

	# OptionButton e CheckButton usano lo stesso stile dei pulsanti.
	_set_button_boxes(t, "OptionButton", Palette.SURFACE_ELEVATED, Palette.BORDER)
	t.set_icon("arrow", "OptionButton", _triangle_icon(14, Palette.TEXT_MUTED))
	t.set_constant("arrow_margin", "OptionButton", 12)
	var flat := box(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 0, 8, 4, 6)
	for state in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
		t.set_stylebox(state, "CheckButton", flat)
		t.set_stylebox(state, "CheckBox", flat)
	t.set_icon("checked", "CheckButton", _switch_icon(true))
	t.set_icon("unchecked", "CheckButton", _switch_icon(false))
	t.set_icon("checked_disabled", "CheckButton", _switch_icon(true))
	t.set_icon("unchecked_disabled", "CheckButton", _switch_icon(false))


static func _build_panels(t: Theme) -> void:
	t.set_stylebox("panel", "PanelContainer", box(Palette.SURFACE_CARD, Palette.BORDER, 1, Palette.CORNER_RADIUS, 16, 14))
	t.set_stylebox("panel", "Panel", box(Palette.SURFACE_CARD))
	t.set_type_variation("CardPanel", "PanelContainer")
	t.set_stylebox("panel", "CardPanel", box(Palette.SURFACE_CARD, Palette.BORDER, 1, Palette.CORNER_RADIUS, 16, 14))
	t.set_type_variation("ElevatedPanel", "PanelContainer")
	t.set_stylebox("panel", "ElevatedPanel", box(Palette.SURFACE_ELEVATED, Palette.BORDER, 1, Palette.CORNER_RADIUS, 16, 14))
	# Pannello senza margini interni (per grafici che vogliono tutto lo spazio).
	t.set_type_variation("FlatPanel", "PanelContainer")
	t.set_stylebox("panel", "FlatPanel", box(Palette.SURFACE_CARD, Palette.BORDER, 1, Palette.CORNER_RADIUS, 4, 4))
	t.set_constant("separation", "HBoxContainer", int(GAP))
	t.set_constant("separation", "VBoxContainer", int(GAP))
	t.set_constant("h_separation", "GridContainer", int(GAP))
	t.set_constant("v_separation", "GridContainer", 8)
	t.set_constant("h_separation", "HFlowContainer", 8)
	t.set_constant("v_separation", "HFlowContainer", 8)


static func _build_labels(t: Theme) -> void:
	t.set_color("font_color", "Label", Palette.TEXT_PRIMARY)
	t.set_type_variation("TitleLabel", "Label")
	t.set_font_size("font_size", "TitleLabel", FONT_SIZE_TITLE)
	t.set_type_variation("HeaderLabel", "Label")
	t.set_font_size("font_size", "HeaderLabel", FONT_SIZE_HEADER)
	t.set_type_variation("MutedLabel", "Label")
	t.set_color("font_color", "MutedLabel", Palette.TEXT_MUTED)
	t.set_type_variation("SmallLabel", "Label")
	t.set_color("font_color", "SmallLabel", Palette.TEXT_MUTED)
	t.set_font_size("font_size", "SmallLabel", FONT_SIZE_SMALL)
	t.set_type_variation("MonoLabel", "Label")
	t.set_font("font", "MonoLabel", mono_font())
	t.set_color("font_color", "MonoLabel", Palette.TEXT_PRIMARY)
	t.set_color("default_color", "RichTextLabel", Palette.TEXT_PRIMARY)


static func _build_inputs(t: Theme) -> void:
	var le := box(Palette.BG_CANVAS, Palette.BORDER, 1, Palette.CORNER_RADIUS, 16, 10)
	t.set_stylebox("normal", "LineEdit", le)
	t.set_stylebox("focus", "LineEdit", box(Color(0, 0, 0, 0), FOCUS, 2, Palette.CORNER_RADIUS))
	t.set_stylebox("read_only", "LineEdit", le)
	t.set_color("font_color", "LineEdit", Palette.TEXT_PRIMARY)
	t.set_color("font_placeholder_color", "LineEdit", Palette.TEXT_MUTED.darkened(0.15))
	t.set_color("caret_color", "LineEdit", Palette.ACCENT_MANIA)
	t.set_color("selection_color", "LineEdit", Color(Palette.ACCENT_MANIA, 0.35))


static func _build_sliders_and_scroll(t: Theme) -> void:
	# Slider: binario spesso e manopola grande (si trascina comodamente col pollice).
	var track := box(Palette.BG_CANVAS, Palette.BORDER, 1, 6, 0, 4)
	track.content_margin_top = 4
	track.content_margin_bottom = 4
	t.set_stylebox("slider", "HSlider", track)
	var filled := box(Color(Palette.ACCENT_MANIA, 0.7), Color(0, 0, 0, 0), 0, 6, 0, 4)
	t.set_stylebox("grabber_area", "HSlider", filled)
	t.set_stylebox("grabber_area_highlight", "HSlider", filled)
	var knob: Texture2D = _circle_icon(30, Palette.TEXT_PRIMARY, Palette.ACCENT_MANIA)
	t.set_icon("grabber", "HSlider", knob)
	t.set_icon("grabber_highlight", "HSlider", _circle_icon(30, Color.WHITE, Palette.ACCENT_MANIA))
	t.set_icon("grabber_disabled", "HSlider", _circle_icon(30, Palette.TEXT_MUTED, Palette.BORDER))
	t.set_constant("center_grabber", "HSlider", 1)

	# Barre di scorrimento sottili ma con area di presa larga.
	var sb_bg := StyleBoxFlat.new()
	sb_bg.bg_color = Color(0, 0, 0, 0)
	sb_bg.content_margin_left = 4
	sb_bg.content_margin_right = 4
	var grab := box(Color(Palette.TEXT_MUTED, 0.35), Color(0, 0, 0, 0), 0, 6, 4, 4)
	var grab_hi := box(Color(Palette.TEXT_MUTED, 0.6), Color(0, 0, 0, 0), 0, 6, 4, 4)
	for type in ["VScrollBar", "HScrollBar"]:
		t.set_stylebox("scroll", type, sb_bg)
		t.set_stylebox("grabber", type, grab)
		t.set_stylebox("grabber_highlight", type, grab_hi)
		t.set_stylebox("grabber_pressed", type, grab_hi)
	t.set_stylebox("panel", "ScrollContainer", StyleBoxEmpty.new())
	# Senza spazio la barra verticale tocca valori e pulsanti «+» allineati a destra.
	t.set_constant("scrollbar_h_separation", "ScrollContainer", 12)
	t.set_constant("scrollbar_v_separation", "ScrollContainer", 12)

	t.set_stylebox("background", "ProgressBar", box(Palette.BG_CANVAS, Palette.BORDER, 1, 6, 0, 0))
	t.set_stylebox("fill", "ProgressBar", box(Palette.ACCENT_MANIA, Color(0, 0, 0, 0), 0, 6, 0, 0))
	t.set_color("font_color", "ProgressBar", Palette.TEXT_PRIMARY)


static func _build_popups(t: Theme) -> void:
	t.set_stylebox("panel", "PopupMenu", box(Palette.SURFACE_ELEVATED, Palette.BORDER, 1, 10, 8, 8))
	t.set_stylebox("hover", "PopupMenu", box(Color(Palette.ACCENT_MANIA, 0.2), Color(0, 0, 0, 0), 0, 8, 8, 6))
	t.set_color("font_color", "PopupMenu", Palette.TEXT_PRIMARY)
	t.set_color("font_hover_color", "PopupMenu", Color.WHITE)
	t.set_constant("v_separation", "PopupMenu", 14)  # voci alte: comode da toccare
	t.set_font_size("font_size", "PopupMenu", FONT_SIZE)
	t.set_stylebox("panel", "TooltipPanel", box(Palette.SURFACE_ELEVATED, Palette.BORDER, 1, 8, 10, 6))
	t.set_color("font_color", "TooltipLabel", Palette.TEXT_PRIMARY)
	t.set_stylebox("panel", "AcceptDialog", box(Palette.SURFACE_ELEVATED, Palette.BORDER, 1, 12, 16, 16))
	t.set_stylebox("embedded_border", "Window", box(Palette.SURFACE_ELEVATED, Palette.BORDER, 1, 12, 8, 8))
	t.set_color("title_color", "Window", Palette.TEXT_PRIMARY)


# ------------------------------------------------------------------ icone procedurali

## Cerchio pieno con anello (manopola degli slider).
static func _circle_icon(diameter: int, fill: Color, ring: Color) -> Texture2D:
	var img := Image.create(diameter, diameter, false, Image.FORMAT_RGBA8)
	var r: float = diameter * 0.5
	for y in diameter:
		for x in diameter:
			var d: float = Vector2(x + 0.5 - r, y + 0.5 - r).length()
			# Bordo morbido di 1 px (antialiasing fatto a mano).
			var a: float = clampf(r - d, 0.0, 1.0)
			var c: Color = ring if d > r - 4.0 else fill
			img.set_pixel(x, y, Color(c, a))
	return ImageTexture.create_from_image(img)


## Triangolo verso il basso (freccia dei menu a tendina).
static func _triangle_icon(s: int, c: Color) -> Texture2D:
	var img := Image.create(s, s, false, Image.FORMAT_RGBA8)
	for y in s:
		for x in s:
			var row: float = float(y) / s
			var half: float = (1.0 - row) * s * 0.5
			var inside: bool = absf(x + 0.5 - s * 0.5) <= half and row > 0.2 and row < 0.85
			img.set_pixel(x, y, c if inside else Color(0, 0, 0, 0))
	return ImageTexture.create_from_image(img)


## Interruttore on/off (CheckButton) disegnato a pixel.
static func _switch_icon(on: bool) -> Texture2D:
	var w: int = 52
	var h: int = 30
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var track: Color = Color(Palette.ACCENT_MANIA, 0.85) if on else Palette.BORDER
	var knob_x: float = w - h * 0.5 if on else h * 0.5
	for y in h:
		for x in w:
			var p := Vector2(x + 0.5, y + 0.5)
			# Pista: rettangolo con estremi semicircolari.
			var cx: float = clampf(p.x, h * 0.5, w - h * 0.5)
			var dt: float = p.distance_to(Vector2(cx, h * 0.5))
			var a: float = clampf(h * 0.5 - dt, 0.0, 1.0)
			var c := Color(track, a)
			var dk: float = p.distance_to(Vector2(knob_x, h * 0.5))
			# Manopola: si mescola sopra la pista in base a quanto il pixel è coperto.
			var cover: float = clampf(h * 0.5 - 3.0 - dk, 0.0, 1.0)
			if cover > 0.0:
				c = c.lerp(Palette.TEXT_PRIMARY, cover)
			img.set_pixel(x, y, c)
	return ImageTexture.create_from_image(img)

static func _build_resonance(t: Theme) -> void:
	var serif: Font = preload("res://assets/fonts/SourceSerif4.ttf")
	var sans: Font = preload("res://assets/fonts/Rubik-Variable.ttf")
	t.set_type_variation("MoonTitle", "Label")
	t.set_font("font", "MoonTitle", serif)
	t.set_font_size("font_size", "MoonTitle", 100)
	t.set_color("font_color", "MoonTitle", Palette.MOONLIGHT)
	for kind in ["MoonAction", "MoonPlay", "MoonPlayer"]:
		t.set_type_variation(kind, "Button")
		var primary: bool = kind == "MoonPlay"
		var player: bool = kind == "MoonPlayer"
		t.set_font("font", kind, serif if primary else sans)
		t.set_font_size("font_size", kind, 34 if primary else 24)
		for state in ["normal", "hover", "pressed", "hover_pressed", "focus"]:
			var bg := Color(Palette.NIGHT, 0.92) if player else Color(Palette.OCEAN, 0.69)
			if state != "normal":
				bg = Color(Palette.OCEAN, 0.92) if player else Color(Palette.MIST, 0.16)
			if state.contains("pressed"):
				bg = Color(Palette.OCEAN, 0.96)
			if state == "focus" or primary:
				bg = Color.TRANSPARENT
			var border := 3 if state == "focus" else (0 if primary else 1)
			t.set_stylebox(state, kind, box(bg, Palette.LAVENDER if state != "normal" else Color("73728e"), border, 9, 0, 0))
			var key: String = "font_color" if state == "normal" else "font_" + state + "_color"
			t.set_color(key, kind, Palette.OCEAN if primary else Palette.MOONLIGHT)
