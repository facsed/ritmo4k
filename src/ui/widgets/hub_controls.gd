## Comandi della home disegnati da codice: titolo, pulsanti, pillole. Niente testo nelle immagini,
## così restano nitidi a ogni risoluzione. `unit` = pixel per unità del disegno 1313 × 736.
class_name HubControls
extends RefCounted

const SERIF := preload("res://assets/fonts/SourceSerif4.ttf")

static var _bold: FontVariation


## Il carattere dell'interfaccia, più marcato: per i comandi del menu.
static func bold() -> Font:
	if _bold == null:
		_bold = FontVariation.new()
		_bold.base_font = UiTheme.default_font()
		_bold.variation_embolden = 0.55
	return _bold


static func panel(t: HubTheme, state: String, radius: float, unit: float, primary: bool = false) -> StyleBoxFlat:
	var active: bool = state in ["hover", "pressed", "hover_pressed", "focus"]
	var fill := Color(t.primary, 0.74) if primary else Color(t.panel, 0.80)
	if active:
		fill = Color(fill.lerp(t.glow, 0.10 if state == "pressed" else 0.18), 0.92)
	var edge: Color = t.glow if active else (t.ink_soft if primary else t.line)
	var box := UiTheme.box(fill, Color(edge, 0.9 if active or primary else 0.45),
			maxi(1, roundi((2.0 if primary or state == "focus" else 1.4) * unit)), roundi(radius * unit), 0, 0)
	box.anti_aliasing_size = 0.8
	# Alone largo e tenue: il riquadro si scioglie nel disegno invece di ritagliarlo.
	box.shadow_color = Color(t.glow, 0.16) if primary or active else Color(t.night, 0.30)
	box.shadow_size = roundi((20.0 if primary else 14.0) * unit)
	return box



## Tendina nelle tinte del tema, con voci alte abbastanza per un dito.
static func style_popup(popup: PopupMenu, t: HubTheme, unit: float) -> void:
	var box: StyleBoxFlat = panel(t, "normal", 9.0, unit)
	box.bg_color = Color(t.panel, 0.98)
	box.set_content_margin_all(8.0 * unit)
	popup.add_theme_stylebox_override("panel", box)
	var hover: StyleBoxFlat = panel(t, "hover", 6.0, unit)
	hover.bg_color = Color(t.primary, 0.85)
	hover.shadow_size = 0
	popup.add_theme_stylebox_override("hover", hover)
	popup.add_theme_color_override("font_color", t.ink_soft)
	popup.add_theme_color_override("font_hover_color", t.ink)
	popup.add_theme_font_size_override("font_size", roundi(18.0 * unit))
	popup.add_theme_constant_override("v_separation", roundi(20.0 * unit))
	popup.add_theme_constant_override("h_separation", roundi(10.0 * unit))
	var ring := '<circle cx="8" cy="8" r="6" fill="none" stroke="#fff" stroke-width="1.6"/>'
	var square := '<rect x="2" y="2" width="12" height="12" rx="3" fill="none" stroke="#fff" stroke-width="1.6"/>'
	for entry: Array in [["radio_unchecked", ring], ["radio_checked", ring + '<circle cx="8" cy="8" r="3.2" fill="#fff"/>'],
			["unchecked", square], ["checked", square + '<path d="M4.8 8.2 7 10.4 11.2 5.8" fill="none" stroke="#fff" stroke-width="1.8"/>']]:
		popup.add_theme_icon_override(entry[0], _svg(entry[1], t.ink, unit))


## Icona vettoriale 16 × 16 unità nel colore dato, nitida a ogni grandezza.
static func _svg(shapes: String, ink: Color, unit: float, box := Vector2i(16, 16)) -> Texture2D:
	return UiTheme.svg(shapes.replace("#fff", "#" + ink.to_html(false)), box, unit)


## Freccia delle tendine nelle tinte del tema.
static func arrow(t: HubTheme, unit: float) -> Texture2D:
	return _svg('<path d="M3 5h10L8 12z" fill="#fff"/>', t.ink_soft, unit)


## Pannello laterale nelle tinte del tema. In verticale lo schermo logico è molto più grande di
## quello fisico: caratteri, margini e altezze crescono con unit, e la larghezza occupa quasi tutto.
static func style_drawer(drawer: UiDrawer, t: HubTheme, unit: float, screen_width: float) -> void:
	drawer.set_panel_width(minf(480.0 * unit, screen_width * 0.94))
	var look := Theme.new()
	look.default_font = UiTheme.default_font()
	look.default_font_size = roundi(18.0 * unit)
	for kind in ["Button", "CheckButton", "LineEdit", "Label", "AccentButton", "GhostButton"]:
		look.set_font_size("font_size", kind, roundi(18.0 * unit))
		for state in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]:
			look.set_color(state, kind, t.night if kind == "AccentButton" else t.ink)
	look.set_font_size("font_size", "HeaderLabel", roundi(24.0 * unit))
	look.set_font_size("font_size", "SmallLabel", roundi(14.0 * unit))
	look.set_color("font_color", "SmallLabel", t.ink_soft)
	look.set_color("font_placeholder_color", "LineEdit", Color(t.ink_soft, 0.6))
	look.set_color("font_uneditable_color", "LineEdit", Color(t.ink_soft, 0.6))
	look.set_color("caret_color", "LineEdit", t.glow)
	var sheet: StyleBoxFlat = panel(t, "normal", 11.0, unit)
	sheet.bg_color = Color(t.panel, 0.98)
	sheet.set_content_margin_all(16.0 * unit)
	look.set_stylebox("panel", "ElevatedPanel", sheet)
	for kind in ["Button", "AccentButton", "LineEdit"]:
		for state in ["normal", "hover", "pressed", "hover_pressed", "focus", "read_only"]:
			var box: StyleBoxFlat = panel(t, state, 8.0, unit)
			box.shadow_size = 0
			box.draw_center = state != "focus"
			box.content_margin_left = 16.0 * unit
			box.content_margin_right = 16.0 * unit
			box.content_margin_top = 10.0 * unit
			box.content_margin_bottom = 10.0 * unit
			if kind == "AccentButton":
				box.bg_color = t.title_top if state == "hover" else t.title_top.lerp(t.title_bottom, 0.45)
			elif kind == "LineEdit":
				box.bg_color = t.night
			look.set_stylebox(state, kind, box)
	# Senza riquadro: chiusura e interruttore (altrimenti erediterebbero quello di Button).
	for kind in ["GhostButton", "CheckButton"]:
		for state in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
			var bare := StyleBoxEmpty.new()
			bare.set_content_margin_all(6.0 * unit)
			look.set_stylebox(state, kind, bare)
	for on: bool in [false, true]:
		var shape: String = '<rect width="52" height="30" rx="15" fill="%s"/><circle cx="%d" cy="15" r="12" fill="%s"/>' % [
				"#" + (t.glow if on else t.primary).to_html(false), 37 if on else 15, "#" + (t.night if on else t.ink).to_html(false)]
		var icon: Texture2D = _svg(shape, t.ink, unit, Vector2i(52, 30))
		for suffix in ["", "_disabled"]:
			look.set_icon(("checked" if on else "unchecked") + suffix, "CheckButton", icon)
	drawer.theme = look
	for node in drawer.find_children("*", "Control", true, false):
		var item := node as Control
		if not item.has_meta("base_size"):
			item.set_meta("base_size", item.custom_minimum_size)
		item.custom_minimum_size = item.get_meta("base_size") as Vector2 * unit
		if item is BoxContainer:
			if not item.has_meta("base_gap"):
				item.set_meta("base_gap", item.get_theme_constant("separation"))
			item.add_theme_constant_override("separation", roundi(int(item.get_meta("base_gap")) * unit))


## Titolo e riga della versione.
class Title extends Control:
	const HEIGHT := 112.0
	var _letters := Control.new()
	var _line := Label.new()
	var _theme: HubTheme
	var _unit: float = 1.0

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		_letters.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var metal := ShaderMaterial.new()
		metal.shader = preload("res://src/ui/widgets/hub_title.gdshader")
		_letters.material = metal
		_letters.draw.connect(_draw_letters)
		add_child(_letters)
		_line.text = "v%s • MOBILE RHYTHM GAME" % ProjectSettings.get_setting("application/config/version", "")
		_line.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		_line.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(_line)

	func apply(t: HubTheme, unit: float) -> void:
		_theme = t
		_unit = unit
		size = Vector2(382, HEIGHT) * unit
		_letters.size = size
		var metal := _letters.material as ShaderMaterial
		metal.set_shader_parameter("top", Vector3(t.title_top.r, t.title_top.g, t.title_top.b))
		metal.set_shader_parameter("bottom", Vector3(t.title_bottom.r, t.title_bottom.g, t.title_bottom.b))
		metal.set_shader_parameter("height", 78.0 * unit)
		_line.add_theme_font_size_override("font_size", roundi(16.0 * unit))
		_line.add_theme_color_override("font_color", t.ink_soft)
		_line.add_theme_color_override("font_outline_color", Color(t.night, 0.7))
		_line.add_theme_constant_override("outline_size", roundi(4.0 * unit))
		_line.position = Vector2(20, 84) * unit
		_line.size = Vector2(314, 24) * unit
		_letters.queue_redraw()

	## Il riflesso passa sulle lettere una volta ogni sette secondi.
	func animate(clock: float) -> void:
		(_letters.material as ShaderMaterial).set_shader_parameter("shine", fposmod(clock, 7.0) * 4.0 - 1.5)

	func rest() -> void:
		(_letters.material as ShaderMaterial).set_shader_parameter("shine", -10.0)

	func _draw_letters() -> void:
		if _theme == null:
			return
		# Larghezza del disegno (346 unità) qualunque sia il carattere.
		var probe: float = SERIF.get_string_size("Ritmo4K", HORIZONTAL_ALIGNMENT_LEFT, -1, 100).x
		var font_size: int = maxi(8, floori(346.0 * _unit / probe * 100.0))
		var at := Vector2(24, 73) * _unit
		_letters.draw_string_outline(SERIF, at, "Ritmo4K", HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, roundi(16 * _unit), Color(_theme.night, 0.45))
		_letters.draw_string_outline(SERIF, at, "Ritmo4K", HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, roundi(7 * _unit), Color(_theme.glow, 0.20))
		_letters.draw_string(SERIF, at, "Ritmo4K", HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)


## Pulsante del menu con icona vettoriale. Il testo è quello del Button (accessibile e nitido).
class Action extends Button:
	enum Glyph { PLAY, IMPORT, SKIN }
	const WAVE: Array[float] = [4.0, 4.0, 9.0, 13.0, 19.0, 13.0, 9.0, 5.0, 4.0]
	var glyph: int = Glyph.PLAY
	var primary: bool = false
	var _theme: HubTheme
	var _unit: float = 1.0
	var _clock: float = 0.0
	var _beat: float = 0.0
	var _moving: bool = false
	var _lift: float = 0.0
	## Alone e onda del tasto principale si muovono a ogni fotogramma: stanno per conto loro, così il
	## pulsante (testo, riquadro, icona) non viene ricostruito ogni volta.
	const HALO_REST := 0.16
	var _halo: Panel = null
	var _wave: Control = null

	func _init(caption: String, p_glyph: int, p_primary: bool = false) -> void:
		text = caption.to_upper()
		accessibility_name = caption
		glyph = p_glyph
		primary = p_primary
		alignment = HORIZONTAL_ALIGNMENT_LEFT
		focus_mode = Control.FOCUS_ALL
		if primary:
			_halo = Panel.new()
			_halo.show_behind_parent = true
			_wave = Control.new()
			_wave.draw.connect(_draw_bars)
			for part: Control in [_halo, _wave]:
				part.mouse_filter = Control.MOUSE_FILTER_IGNORE
				part.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
				add_child(part)
			_halo.self_modulate.a = HALO_REST

	func apply(t: HubTheme, unit: float) -> void:
		_theme = t
		_unit = unit
		if primary:
			var glow: StyleBoxFlat = HubControls.panel(t, "normal", 11.0, unit, true)
			glow.bg_color = Color(t.primary, 0.0)
			glow.set_border_width_all(0)
			glow.shadow_color = t.glow
			_halo.add_theme_stylebox_override("panel", glow)
			_wave.queue_redraw()
		for state in ["normal", "hover", "pressed", "hover_pressed", "focus"]:
			var box: StyleBoxFlat = HubControls.panel(t, state, 11.0 if primary else 8.0, unit, primary)
			box.draw_center = state != "focus"
			box.content_margin_left = 73.0 * unit
			if primary and state != "focus":
				box.shadow_size = 0  # lo disegna _halo
			add_theme_stylebox_override(state, box)
		add_theme_font_override("font", HubControls.bold())
		add_theme_font_size_override("font_size", roundi((30.0 if primary else 22.0) * unit))
		for state in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]:
			add_theme_color_override(state, t.ink)
		queue_redraw()

	## Un fotogramma di movimento: ingrandimento sotto il puntatore, alone e onda del tasto principale.
	func animate(clock: float, beat: float, delta: float) -> void:
		_moving = true
		_clock = clock
		_beat = beat
		var wanted: float = -0.6 if button_pressed or is_pressed() else (1.0 if is_hovered() or has_focus() else 0.0)
		_lift = lerpf(_lift, wanted, 1.0 - exp(-delta * 14.0))
		offset_transform_scale = Vector2.ONE * (1.0 + 0.035 * _lift + (0.012 * beat if primary else 0.0))
		if primary:
			_halo.self_modulate.a = 0.18 + 0.05 * sin(clock * 1.8) + 0.30 * beat
			_wave.queue_redraw()

	func rest() -> void:
		_moving = false
		_beat = 0.0
		_lift = 0.0
		offset_transform_scale = Vector2.ONE
		if primary:
			_halo.self_modulate.a = HALO_REST
			_wave.queue_redraw()

	func _draw() -> void:
		if _theme == null:
			return
		var u: float = _unit
		var c := Vector2(43.0 * u, size.y * 0.5)
		var ink: Color = _theme.ink_soft
		match glyph:
			Glyph.PLAY:
				draw_colored_polygon(PackedVector2Array([c + Vector2(-10, -13) * u, c + Vector2(14, 0) * u, c + Vector2(-10, 13) * u]), _theme.ink)
				_draw_dashes()
			Glyph.IMPORT:
				var w: float = 2.4 * u
				draw_polyline(PackedVector2Array([c + Vector2(-13, 4) * u, c + Vector2(-13, 12) * u, c + Vector2(13, 12) * u, c + Vector2(13, 4) * u]), ink, w, true)
				draw_line(c + Vector2(0, 5) * u, c + Vector2(0, -12) * u, ink, w, true)
				draw_polyline(PackedVector2Array([c + Vector2(-7, -5) * u, c + Vector2(0, -12) * u, c + Vector2(7, -5) * u]), ink, w, true)
			Glyph.SKIN:
				_spark(c + Vector2(1, 0) * u, 13.0 * u, ink)
				_spark(c + Vector2(12, -11) * u, 5.0 * u, ink)
				_spark(c + Vector2(-11, 11) * u, 5.0 * u, ink)

	## Stella a quattro punte con i fianchi incavati.
	func _spark(c: Vector2, r: float, ink: Color) -> void:
		var points := PackedVector2Array()
		for i in 8:
			points.append(c + Vector2.UP.rotated(i * TAU / 8.0) * (r if i % 2 == 0 else r * 0.36))
		draw_colored_polygon(points, ink)

	## Onda sonora a destra, come nel disegno.
	func _draw_bars() -> void:
		if _theme == null:
			return
		var u: float = _unit
		var c := Vector2(size.x - 72.0 * u, size.y * 0.5)
		var ink := Color(_theme.ink_soft, 0.9)
		for i in WAVE.size():
			var x: float = c.x + (i - 4) * 6.0 * u
			var tall: float = WAVE[i] * u
			if _moving:
				tall *= 0.75 + 0.35 * sin(_clock * 4.2 + i * 1.1) + 0.55 * _beat
			tall = minf(tall, size.y * 0.36)
			_wave.draw_line(Vector2(x, c.y - tall), Vector2(x, c.y + tall), ink, 2.6 * u, true)

	## Tratti fermi ai lati dell'onda.
	func _draw_dashes() -> void:
		var u: float = _unit
		var c := Vector2(size.x - 72.0 * u, size.y * 0.5)
		var ink := Color(_theme.ink_soft, 0.9)
		for side: float in [-1.0, 1.0]:
			var from: float = c.x + side * 30.0 * u
			var step: float = (52.0 if side < 0.0 else 32.0) * u / 8.0
			for i in 8:
				draw_line(Vector2(from + side * i * step, c.y), Vector2(from + side * (i + 1) * step, c.y),
						Color(ink, 0.7 * (1.0 - i / 8.0)), 1.4 * u, true)


## Pillola con icona: informazione (libreria) o menu a tendina (tema).
class Pill extends Button:
	enum Glyph { FOLDER, MOTION }
	const TALL := 34.0
	var glyph: int = Glyph.FOLDER
	## Animazioni accese: stella piena; spente: solo il contorno.
	var active: bool = true
	var _theme: HubTheme
	var _unit: float = 1.0

	func _init(p_glyph: int) -> void:
		glyph = p_glyph
		alignment = HORIZONTAL_ALIGNMENT_LEFT
		clip_text = true
		text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		if glyph == Glyph.FOLDER:
			mouse_filter = Control.MOUSE_FILTER_IGNORE
			focus_mode = Control.FOCUS_NONE
		else:
			focus_mode = Control.FOCUS_ALL

	func apply(t: HubTheme, unit: float) -> void:
		_theme = t
		_unit = unit
		for state in ["normal", "hover", "pressed", "hover_pressed", "focus", "disabled"]:
			var box: StyleBoxFlat = HubControls.panel(t, state, TALL * 0.5, unit)
			box.draw_center = state != "focus"
			box.content_margin_left = 46.0 * unit
			box.content_margin_right = 15.0 * unit
			add_theme_stylebox_override(state, box)
		add_theme_font_size_override("font_size", roundi(16.0 * unit))
		for state in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]:
			add_theme_color_override(state, t.ink_soft)
		fit()

	## Larga quanto il testo, fino alla larghezza del menu: oltre, il testo si accorcia con i puntini.
	func fit() -> void:
		var font: Font = get_theme_font("font")
		var wide: float = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, get_theme_font_size("font_size")).x
		wide += (46.0 + 15.0) * _unit + 4.0
		size = Vector2(minf(ceilf(wide), HomeComposition.MENU.x * _unit), TALL * _unit)
		queue_redraw()

	## Il disegno è alto 34 unità, sotto il minimo comodo per un dito: la presa è più alta.
	func _has_point(point: Vector2) -> bool:
		return Rect2(Vector2.ZERO, size).grow_individual(0, 8.0 * _unit, 0, 8.0 * _unit).has_point(point)

	func _draw() -> void:
		if _theme == null:
			return
		var u: float = _unit
		var c := Vector2(26.0 * u, size.y * 0.5)
		var ink: Color = _theme.ink_soft
		var hole: Color = _theme.panel
		if glyph == Glyph.FOLDER:
			draw_rect(Rect2(c + Vector2(-10, -8) * u, Vector2(9, 5) * u), ink)
			draw_rect(Rect2(c + Vector2(-10, -5) * u, Vector2(20, 12) * u), ink)
			draw_line(c + Vector2(-10, -2.5) * u, c + Vector2(10, -2.5) * u, hole, 1.2 * u)
			return
		var star := PackedVector2Array()
		for i in 9:
			star.append(c + Vector2.UP.rotated(i * TAU / 8.0) * (10.0 if i % 2 == 0 else 3.4) * u)
		if active:
			draw_colored_polygon(star.slice(0, 8), ink)
		draw_polyline(star, ink, 1.4 * u, true)
