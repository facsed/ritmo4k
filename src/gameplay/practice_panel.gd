## Pannello della modalità Pratica (v0.4): colonna verticale sul lato destro, centrata in altezza
## dentro l'area sicura, con bersagli da almeno 72 px (il pollice destro ci arriva senza coprire
## le note che scendono dall'alto). Sposta i punti A e B del loop, li fissa al tempo attuale e
## cambia il rate al volo; il gameplay applica le modifiche.
## Si riduce a una linguetta (stato salvato in Settings.practice_panel_collapsed; sugli schermi
## stretti, aspect < 1,55, parte ridotto). Il gameplay lo registra nel TouchInputRouter come
## Control bloccante: ridotto, blocca solo la linguetta.
class_name PracticePanel
extends PanelContainer

## what: "a" | "b" | "rate"; delta: ms per A/B (0 = "qui", al tempo attuale), passi di 0,05 per il rate.
signal changed(what: String, delta: float)
## Il pannello si è ridotto o riaperto: il gameplay ricalcola il layout.
signal collapsed_changed(collapsed: bool)

## Lato minimo di un bersaglio (px virtuali, base 720 di altezza ≈ 40 dp sui telefoni 20:9).
const TARGET := 72.0
const GAP_H := 8.0
const GAP_V := 12.0
## Larghezza totale da espanso: due bersagli + spazio + bordi. Entra nella fascia destra del
## budget spaziale del gameplay (x >= larghezza − 160).
const WIDTH := TARGET * 2.0 + GAP_H + 8.0
## Linguetta da ridotto.
const TAB_SIZE := Vector2(TARGET, 96.0)
## Sotto questo rapporto larghezza/altezza (tablet 4:3, 16:10) parte ridotto.
const NARROW_ASPECT := 1.55
## Opacità mentre il brano scorre (si vede il campo sotto); piena in pausa.
const PLAYING_ALPHA := 0.72

var collapsed: bool = false
var _info_a: Label
var _info_b: Label
var _info_rate: Label
var _full: VBoxContainer
var _tab: Button
var _buttons: Array[Button] = []


## Stato iniziale: quello salvato, ma ridotto sugli schermi stretti.
static func initial_collapsed(viewport_size: Vector2, saved: bool) -> bool:
	if viewport_size.y <= 0.0:
		return saved
	return saved or viewport_size.x / viewport_size.y < NARROW_ASPECT


func _ready() -> void:
	theme = UiTheme.get_theme()
	mouse_filter = Control.MOUSE_FILTER_STOP
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(Palette.NIGHT, 0.94)
	sb.border_color = Color(Palette.MIST, 0.6)
	sb.set_border_width_all(Palette.BORDER_WIDTH)
	sb.set_corner_radius_all(Palette.CORNER_RADIUS)
	sb.set_content_margin_all(4)
	add_theme_stylebox_override("panel", sb)
	# Due forme nello stesso PanelContainer: colonna completa e linguetta (una sola visibile).
	_full = VBoxContainer.new()
	_full.add_theme_constant_override("separation", int(GAP_V))
	add_child(_full)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", int(GAP_H))
	_full.add_child(head)
	var title := Label.new()
	title.text = "PRATICA"
	title.add_theme_font_size_override("font_size", 15)
	title.add_theme_color_override("font_color", Palette.IVORY)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	head.add_child(title)
	var close := _make_button("›", func() -> void: set_collapsed(true, true))
	close.tooltip_text = "Riduci il pannello"
	close.add_theme_font_size_override("font_size", 30)
	head.add_child(close)

	var info := VBoxContainer.new()
	info.add_theme_constant_override("separation", 0)
	_full.add_child(info)
	_info_a = _info_label(info)
	_info_b = _info_label(info)
	_info_rate = _info_label(info, Palette.LAVENDER)

	for pair in [[["A −1s", "a", -1000.0], ["A +1s", "a", 1000.0]],
			[["A qui", "a", 0.0], ["B qui", "b", 0.0]],
			[["B −1s", "b", -1000.0], ["B +1s", "b", 1000.0]],
			[["Rate −", "rate", -0.05], ["Rate +", "rate", 0.05]]]:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", int(GAP_H))
		_full.add_child(row)
		for spec: Array in pair:
			var what: String = spec[1]
			var delta: float = spec[2]
			row.add_child(_make_button(String(spec[0]), func() -> void:
				Sfx.play("ui_tap")
				changed.emit(what, delta)))

	_tab = _make_button("‹\nA–B", func() -> void: set_collapsed(false, true))
	_tab.custom_minimum_size = TAB_SIZE
	_tab.tooltip_text = "Apri il pannello della pratica"
	add_child(_tab)
	set_collapsed(collapsed, false)


func _make_button(text: String, on_press: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE  # in partita i tasti sono delle corsie
	b.custom_minimum_size = Vector2(TARGET, TARGET)
	b.add_theme_font_size_override("font_size", 16)
	# Margini interni piccoli: col tema dei menu «Rate −» allargava il pulsante oltre i 72 px
	# e il pannello usciva dalla fascia destra.
	for state in ["normal", "hover", "pressed", "focus"]:
		if theme == null or not theme.has_stylebox(state, "Button"):
			continue
		var sb: StyleBox = theme.get_stylebox(state, "Button").duplicate()
		if sb != null:
			if sb is StyleBoxFlat:
				sb.bg_color = Palette.OCEAN if state == "normal" else Color(Palette.LAVENDER, 0.32)
				sb.border_color = Color(Palette.MIST, 0.55)
			sb.content_margin_left = 2
			sb.content_margin_right = 2
			b.add_theme_stylebox_override(state, sb)
	b.clip_text = true
	b.pressed.connect(on_press)
	_buttons.append(b)
	return b


func _info_label(parent: Control, color: Color = Palette.TEXT_PRIMARY) -> Label:
	var l := Label.new()
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", 18)
	l.add_theme_font_override("font", UiTheme.mono_font())
	l.add_theme_color_override("font_color", color)
	parent.add_child(l)
	return l


## Riduce a linguetta (true) o riapre. save = true se lo ha chiesto l'utente (si ricorda).
func set_collapsed(value: bool, save: bool) -> void:
	collapsed = value
	if _full == null:
		return
	_full.visible = not value
	_tab.visible = value
	if save:
		Settings.set_value("practice_panel_collapsed", value)
	reset_size()
	collapsed_changed.emit(value)


## Mentre il brano scorre il pannello si attenua; in pausa (o al tocco) torna pieno.
func set_playing(playing: bool) -> void:
	modulate.a = PLAYING_ALPHA if playing else 1.0


## Posiziona il pannello sul lato destro dell'area sicura, centrato tra top e bottom
## (il gameplay passa i limiti liberi: sotto il pulsante pausa, sopra il fondo).
func place(safe: Rect2, top: float, bottom: float) -> void:
	reset_size()
	var s: Vector2 = get_combined_minimum_size()
	if not collapsed:
		s.x = WIDTH
	size = s
	var y: float = clampf((top + bottom - s.y) * 0.5, top, maxf(top, bottom - s.y))
	position = Vector2(safe.end.x - s.x, y)


## Tutti i bersagli (per i test: lato >= TARGET).
func buttons() -> Array[Button]:
	return _buttons


func set_info(a_ms: float, b_ms: float, rate: float) -> void:
	_info_a.text = "A  " + _mmss(a_ms)
	_info_b.text = "B  " + _mmss(b_ms)
	_info_rate.text = ("%.2f×" % rate).replace(".", ",")


static func _mmss(ms: float) -> String:
	var s: float = maxf(0.0, ms) / 1000.0
	return ("%d:%04.1f" % [int(s) / 60, fmod(s, 60.0)]).replace(".", ",")
