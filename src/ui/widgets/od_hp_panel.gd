## v0.7: pannello "Precisione e vita" del Song Select. Si apre toccando la riga "OD · HP"
## delle statistiche e permette di scegliere OD e HP per la prossima partita.
##
## È un popover centrato con un velo scuro dietro (toccare il velo, "Chiudi" o Esc lo chiude):
## modale apposta, così mentre si regola non cambia per sbaglio il brano selezionato.
## Ogni controllo è alto almeno 48 px (pollice). Il pannello non decide nulla da solo: emette
## `changed` con i nuovi override (-1 = valore della mappa) e la schermata li conserva.
## Tutti i nodi si creano una volta sola, nel menu (mai durante la partita).
class_name OdHpPanel
extends Control

signal changed(od_override: float, hp_override: float)
signal closed

const PANEL_WIDTH := 480.0

## Preset rapidi per i chart .sm/.ssc, che non hanno un OD proprio (il parser usa 7,0).
## Valori scelti perché la finestra 300 corrisponda a quattro severità tipiche dei giochi a
## colonne (vedi ricerca v0.7, "Filone 4"); i nomi sono nostri.
const SM_PRESETS: Array[Dictionary] = [
	{"name": "Ampia", "od": 4.0},
	{"name": "Standard", "od": 7.0},
	{"name": "Precisa", "od": 8.3},
	{"name": "Severa", "od": 9.7},
]

var is_open: bool = false

var _mode: int = BeatmapData.Mode.MANIA
var _map_od: float = 5.0
var _map_hp: float = 5.0
var _od_override: float = -1.0
var _hp_override: float = -1.0
## Impostazioni (mod, rate, modalità di punteggio) per calcolare la finestra in ms.
var _settings: PlaySettings = null
## Evita che slider.value = x (impostato da codice) rimandi indietro un value_changed.
var _syncing: bool = false

var _veil: ColorRect
var _panel: PanelContainer
var _od_value: Label
var _od_slider: HSlider
var _od_window: Label
var _od_map_note: Label
var _hp_value: Label
var _hp_slider: HSlider
var _hp_map_note: Label
var _mods_note: Label
var _presets: HFlowContainer


func _init() -> void:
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
	# Centrato: ancore a metà schermo e margini simmetrici (l'altezza la decide il contenuto).
	_panel.set_anchors_preset(Control.PRESET_CENTER)
	_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	_panel.custom_minimum_size.x = PANEL_WIDTH
	add_child(_panel)

	var col := Ui.vbox(10)
	_panel.add_child(col)
	col.add_child(Ui.label("Precisione e vita", "HeaderLabel"))

	# --- Precisione (OD)
	_od_value = _value_label()
	_od_slider = _slider()
	_od_slider.value_changed.connect(_on_od_slider)
	_od_map_note = Ui.label("", "SmallLabel")
	col.add_child(_section("Precisione (OD)", _od_value, _od_slider, _od_map_note,
			func(steps: int) -> void: _step_od(steps)))
	_od_window = Ui.mono("", 18, Palette.ACCENT_MANIA)
	_od_window.tooltip_text = "Finestra del giudizio principale, in millisecondi reali (già divisa per il rate)"
	col.add_child(_od_window)
	_presets = HFlowContainer.new()
	col.add_child(_presets)
	for p in SM_PRESETS:
		var od: float = float(p["od"])
		var b := Ui.button("%s %s" % [String(p["name"]), UiFormat.decimal(od, 1)],
				func() -> void: _set_od(od), "ChipButton", UiTheme.TOUCH_MIN)
		_presets.add_child(b)

	# --- Vita (HP)
	_hp_value = _value_label()
	_hp_slider = _slider()
	_hp_slider.max_value = DifficultyResolver.HP_MAX
	_hp_slider.value_changed.connect(_on_hp_slider)
	_hp_map_note = Ui.label("", "SmallLabel")
	col.add_child(_section("Vita (HP)", _hp_value, _hp_slider, _hp_map_note,
			func(steps: int) -> void: _step_hp(steps)))

	_mods_note = Ui.label("", "SmallLabel")
	_mods_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(_mods_note)
	var hint := Ui.label("− / +: passo 0,5 (con Maiusc 0,1). L'OD scelto compare come tag sul punteggio.", "SmallLabel")
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(hint)

	# --- Barra azioni
	var bar := Ui.hbox(8)
	col.add_child(bar)
	var reset := Ui.button("Ripristina mappa", reset_to_map, "", UiTheme.TOUCH_MIN)
	reset.tooltip_text = "Torna all'OD e all'HP della mappa"
	Ui.expand(reset)
	bar.add_child(reset)
	var close := Ui.button("Chiudi", close_panel, "AccentButton", UiTheme.TOUCH_MIN)
	Ui.expand(close)
	bar.add_child(close)


## Apre il pannello per la mappa selezionata. settings: mod attive (solo quelle della modalità),
## rate e modalità di punteggio, per mostrare la finestra in ms esatta.
func open_for(mode: int, map_od: float, map_hp: float, od_override: float, hp_override: float,
		settings: PlaySettings, source_format: String) -> void:
	_mode = mode
	_map_od = map_od
	_map_hp = map_hp
	_od_override = od_override
	_hp_override = hp_override
	_settings = settings
	_od_slider.max_value = DifficultyResolver.od_max(mode)
	# I preset servono solo ai chart senza OD proprio (StepMania); sono tutti ≤ 10, validi ovunque.
	_presets.visible = source_format != "osu" and mode == BeatmapData.Mode.MANIA
	var mods_hint: PackedStringArray = []
	if settings != null and settings.has_mod(ModId.Id.HARD):
		mods_hint.append("Duro attivo: stringe ancora le finestre partendo da questo OD.")
	elif settings != null and settings.has_mod(ModId.Id.EASY):
		mods_hint.append("Facile attivo: allarga ancora le finestre partendo da questo OD.")
	_mods_note.text = " ".join(mods_hint)
	_mods_note.visible = not mods_hint.is_empty()
	_refresh()
	is_open = true
	visible = true


func close_panel() -> void:
	if not is_open:
		return
	is_open = false
	visible = false
	closed.emit()


## "Ripristina mappa": entrambi i valori tornano a quelli della mappa (-1).
func reset_to_map() -> void:
	_od_override = -1.0
	_hp_override = -1.0
	_emit()


## Valori attuali (OD e HP base che si useranno).
func current_od() -> float:
	return DifficultyResolver.effective_od(_map_od, _od_override, _mode)


func current_hp() -> float:
	return DifficultyResolver.effective_hp(_map_hp, _hp_override)


## Testo della finestra principale, es. "300: ±38,5 ms" (4K) o "OTTIMO: ±23,5 ms" (Tamburo).
## Le finestre di HitWindows sono in ms di MAPPA (già × rate): divise per il rate diventano
## i ms reali che sente il giocatore. Mod e modalità di punteggio contano (Duro, classico).
static func main_window_text(mode: int, od: float, s: PlaySettings) -> String:
	var b := BeatmapData.new()
	b.mode = mode as BeatmapData.Mode
	b.overall_difficulty = od
	var w: HitWindows = HitWindows.create(b, s)
	var rate: float = ModSystem.effective_rate(s) if s != null else 1.0
	var ms: float = w.window(Judgement.Type.GREAT) / rate
	var name: String = Judgement.label_taiko(Judgement.Type.GREAT) if mode == BeatmapData.Mode.TAIKO \
			else Judgement.label(Judgement.Type.GREAT)
	return "%s: ±%s ms" % [name, UiFormat.decimal(ms, 1)]


## Testo compatto della riga delle statistiche: "8,5* · 6,0" (asterisco = scelto a mano).
static func row_text(map_od: float, map_hp: float, od_override: float, hp_override: float, mode: int) -> String:
	var od: float = DifficultyResolver.effective_od(map_od, od_override, mode)
	var hp: float = DifficultyResolver.effective_hp(map_hp, hp_override)
	var od_mark: String = "*" if od_override >= 0.0 and DifficultyResolver.is_custom(map_od, od) else ""
	var hp_mark: String = "*" if hp_override >= 0.0 and DifficultyResolver.is_custom(map_hp, hp) else ""
	return "%s%s · %s%s" % [UiFormat.decimal(od, 1), od_mark, UiFormat.decimal(hp, 1), hp_mark]


# ------------------------------------------------------------------ interni

func _section(title: String, value: Label, slider: HSlider, note: Label, on_step: Callable) -> VBoxContainer:
	var box := Ui.vbox(4)
	var head := Ui.hbox(8)
	box.add_child(head)
	var t := Ui.label(title)
	Ui.expand(t)
	t.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(t)
	note.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(note)
	var row := Ui.hbox(8)
	box.add_child(row)
	var minus := Ui.button("−", func() -> void: on_step.call(-1), "", UiTheme.TOUCH_MIN)
	minus.custom_minimum_size.x = UiTheme.TOUCH_MIN + 8.0
	minus.tooltip_text = "−0,5 (Maiusc: −0,1)"
	row.add_child(minus)
	value.custom_minimum_size.x = 64
	row.add_child(value)
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	Ui.expand(slider)
	row.add_child(slider)
	var plus := Ui.button("+", func() -> void: on_step.call(1), "", UiTheme.TOUCH_MIN)
	plus.custom_minimum_size.x = UiTheme.TOUCH_MIN + 8.0
	plus.tooltip_text = "+0,5 (Maiusc: +0,1)"
	row.add_child(plus)
	return box


func _value_label() -> Label:
	var l := Ui.mono("", 22)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return l


func _slider() -> HSlider:
	var s := HSlider.new()
	s.min_value = 0.0
	s.step = DifficultyResolver.FINE_STEP
	s.custom_minimum_size = Vector2(120, UiTheme.TOUCH_MIN)
	s.focus_mode = Control.FOCUS_ALL
	return s


## Maiusc tenuto = passo fine (0,1). Sul telefono basta lo slider, che va a passi di 0,1.
func _fine() -> bool:
	return Input.is_key_pressed(KEY_SHIFT)


func _step_od(steps: int) -> void:
	_set_od(DifficultyResolver.step_od(current_od(), steps, _fine(), _mode))


func _step_hp(steps: int) -> void:
	_set_hp(DifficultyResolver.step_hp(current_hp(), steps, _fine()))


func _set_od(v: float) -> void:
	_od_override = DifficultyResolver.clamp_od(v, _mode)
	_emit()


func _set_hp(v: float) -> void:
	_hp_override = DifficultyResolver.clamp_hp(v)
	_emit()


func _on_od_slider(v: float) -> void:
	if not _syncing:
		_set_od(v)


func _on_hp_slider(v: float) -> void:
	if not _syncing:
		_set_hp(v)


func _emit() -> void:
	_refresh()
	changed.emit(_od_override, _hp_override)


func _refresh() -> void:
	var od: float = current_od()
	var hp: float = current_hp()
	_syncing = true
	_od_slider.value = od
	_hp_slider.value = hp
	_syncing = false
	var od_custom: bool = _od_override >= 0.0 and DifficultyResolver.is_custom(_map_od, od)
	var hp_custom: bool = _hp_override >= 0.0 and DifficultyResolver.is_custom(_map_hp, hp)
	_od_value.text = UiFormat.decimal(od, 1) + ("*" if od_custom else "")
	_hp_value.text = UiFormat.decimal(hp, 1) + ("*" if hp_custom else "")
	_od_value.add_theme_color_override("font_color", Palette.ACCENT_GOLD if od_custom else Palette.TEXT_PRIMARY)
	_hp_value.add_theme_color_override("font_color", Palette.ACCENT_GOLD if hp_custom else Palette.TEXT_PRIMARY)
	_od_map_note.text = "mappa " + UiFormat.decimal(_map_od, 1)
	_hp_map_note.text = "mappa " + UiFormat.decimal(_map_hp, 1)
	_od_window.text = main_window_text(_mode, od, _settings)


func _on_veil_input(e: InputEvent) -> void:
	var tap: bool = (e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT) \
			or (e is InputEventScreenTouch and e.pressed)
	if tap:
		close_panel()
		accept_event()


## Da aperto il pannello è modale anche per la tastiera: Esc chiude, le scorciatoie del
## Song Select (frecce = cambia brano, Invio = gioca, Spazio = pausa) restano ferme.
## Destra/Sinistra non si toccano: servono allo slider che ha il focus.
func _input(event: InputEvent) -> void:
	if not is_open or not (event is InputEventKey and event.pressed):
		return
	match (event as InputEventKey).keycode:
		KEY_ESCAPE:
			close_panel()
		KEY_ENTER, KEY_KP_ENTER, KEY_SPACE:
			# L'evento si ferma qui (altrimenti il Song Select avvierebbe la partita), quindi il
			# pulsante del pannello che ha il focus lo premiamo noi.
			var f: Control = get_viewport().gui_get_focus_owner()
			if f is BaseButton and is_ancestor_of(f):
				(f as BaseButton).pressed.emit()
		KEY_UP, KEY_DOWN:
			pass
		_:
			return
	get_viewport().set_input_as_handled()
