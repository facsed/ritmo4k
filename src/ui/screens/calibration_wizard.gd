## Wizard di Calibrazione (docs/SPEC.md): due fasi.
## 1. AUDIO: click del metronomo ogni 0,5 s (`Sfx.play("click")`) + impulso visivo; il giocatore
##    tocca a tempo ~16 volte; si scartano i primi 4 tocchi e la MEDIANA degli errori diventa
##    `Settings.audio_offset_ms`.
## 2. VISIVO: solo l'impulso visivo (niente suono) → `Settings.visual_offset_ms`.
## Tempo: orologio di sistema in µs. L'istante in cui il click arriva alle orecchie si stima
## come "ora della chiamata + attesa del prossimo mix + latenza d'uscita" dell'AudioServer.
## La matematica (scarto, mediana, segni) sta in CalibrationMath, testata a parte.
class_name CalibrationWizard
extends UiScreen

enum Phase { INTRO, RUNNING, RESULT }

const LEAD_IN_USEC := 1_200_000
const MAX_BEATS := 48


## Cerchio che pulsa a ogni battito, con l'avanzamento dei tocchi intorno.
class PulseView extends Control:
	var color: Color = Palette.ACCENT_MANIA
	var last_flash_usec: int = -1_000_000_000
	var beat_index: int = 0
	var taps: int = 0
	var target: int = CalibrationMath.TARGET_TAPS
	var active: bool = false

	func flash(index: int) -> void:
		last_flash_usec = Time.get_ticks_usec()
		beat_index = index
		queue_redraw()

	func _process(_d: float) -> void:
		if active:
			queue_redraw()

	func _draw() -> void:
		var c: Vector2 = size * 0.5
		var r: float = minf(size.x, size.y) * 0.32
		var age_ms: float = (Time.get_ticks_usec() - last_flash_usec) / 1000.0
		var k: float = exp(-age_ms / 110.0) if active else 0.0
		draw_circle(c, r * (1.0 + 0.12 * k), Color(color, 0.12 + 0.75 * k))
		draw_arc(c, r * (1.0 + 0.35 * (1.0 - k)), 0, TAU, 72, Color(color, 0.6 * k), 3.0, true)
		draw_arc(c, r, 0, TAU, 72, Color(color, 0.8), 2.0, true)
		# Anello dei tocchi: un segmento per tocco (i primi 4, di assestamento, sono più scuri).
		var ring: float = r + 26.0
		for i in target:
			var a0: float = -PI * 0.5 + TAU * i / target + 0.04
			var a1: float = -PI * 0.5 + TAU * (i + 1) / target - 0.04
			var col: Color = Palette.BORDER
			if i < taps:
				col = Palette.TEXT_MUTED if i < CalibrationMath.DISCARD else Palette.ACCENT_GOLD
			draw_arc(c, ring, a0, a1, 12, col, 8.0, true)
		# Quattro puntini del "battere" (1-2-3-4).
		for i in 4:
			var p: Vector2 = c + Vector2((i - 1.5) * 26.0, r + 60.0)
			var on: bool = active and beat_index % 4 == i
			draw_circle(p, 7.0, color if on else Palette.BORDER)


## Dispersione degli errori: puntini sull'asse ±150 ms, linea dorata = mediana.
class DispersionView extends Control:
	var errors: PackedFloat64Array = PackedFloat64Array()
	var median: float = 0.0
	const RANGE := 150.0

	func _draw() -> void:
		var f: Font = UiTheme.mono_font()
		var y: float = size.y * 0.45
		var x0: float = 30.0
		var w: float = size.x - 60.0
		draw_line(Vector2(x0, y), Vector2(x0 + w, y), Palette.BORDER, 2.0)
		for ms in [-150, -100, -50, 0, 50, 100, 150]:
			var x: float = x0 + (ms + RANGE) / (2.0 * RANGE) * w
			draw_line(Vector2(x, y - 6), Vector2(x, y + 6), Palette.TEXT_MUTED, 1.0)
			draw_string(f, Vector2(x - 30, y + 26), ("%+d" % ms) if ms != 0 else "0", HORIZONTAL_ALIGNMENT_CENTER, 60, 12, Palette.TEXT_MUTED)
		for i in errors.size():
			var e: float = clampf(errors[i], -RANGE, RANGE)
			var x: float = x0 + (e + RANGE) / (2.0 * RANGE) * w
			# Puntini sfalsati in verticale per non sovrapporsi.
			draw_circle(Vector2(x, y - 14 - (i % 3) * 7), 4.0, Palette.ACCENT_MANIA)
		var xm: float = x0 + (clampf(median, -RANGE, RANGE) + RANGE) / (2.0 * RANGE) * w
		draw_line(Vector2(xm, y - 36), Vector2(xm, y + 8), Palette.ACCENT_GOLD, 3.0)
		draw_string(f, Vector2(0, size.y - 2), "in anticipo", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Palette.TEXT_MUTED)
		draw_string(f, Vector2(0, size.y - 2), "in ritardo", HORIZONTAL_ALIGNMENT_RIGHT, size.x, 12, Palette.TEXT_MUTED)


var _phase: Phase = Phase.INTRO
var _visual_phase: bool = false   ## false = fase audio, true = fase visiva
var _start_usec: int = 0
var _next_beat: int = 0
var _beats_ms: PackedFloat64Array = PackedFloat64Array()
var _errors: PackedFloat64Array = PackedFloat64Array()
var _analysis: Dictionary = {}

var _step_label: Label
var _title: Label
var _help: Label
var _pulse: PulseView
var _tap_area: Control
var _counter: Label
var _result_box: VBoxContainer
var _dispersion: DispersionView
var _result_label: Label
var _primary: Button
var _secondary: Button


func _build() -> void:
	var head := Ui.hbox(12)
	body.add_child(head)
	var back := Ui.button("‹", func() -> void: handle_back(), "GhostButton")
	back.custom_minimum_size = Vector2(UiTheme.BUTTON_HEIGHT, UiTheme.BUTTON_HEIGHT)
	back.add_theme_font_size_override("font_size", 30)
	head.add_child(back)
	var titles := Ui.vbox(0)
	head.add_child(titles)
	_title = Ui.label("Calibrazione", "HeaderLabel")
	titles.add_child(_title)
	_step_label = Ui.label("", "SmallLabel")
	titles.add_child(_step_label)

	var row := Ui.hbox(int(UiTheme.GAP) + 4)
	Ui.expand(row, true, true)
	body.add_child(row)

	# Sinistra: grande area da toccare con l'impulso al centro.
	var tap_card := Ui.card("CardPanel")
	Ui.expand(tap_card, true, true, 1.2)
	row.add_child(tap_card)
	_tap_area = Control.new()
	_tap_area.mouse_filter = Control.MOUSE_FILTER_STOP
	_tap_area.gui_input.connect(_on_tap_input)
	tap_card.add_child(_tap_area)
	_pulse = PulseView.new()
	_pulse.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_pulse.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tap_area.add_child(_pulse)
	_counter = Ui.mono("", 22)
	_counter.set_anchors_preset(Control.PRESET_CENTER)
	_counter.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_counter.grow_vertical = Control.GROW_DIRECTION_BOTH
	_counter.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_counter.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tap_area.add_child(_counter)

	# Destra: istruzioni, risultato e pulsanti.
	var side := Ui.card("CardPanel")
	Ui.expand(side, true, true, 1.0)
	row.add_child(side)
	var col := Ui.vbox(12)
	side.add_child(col)
	_help = Ui.label("", "")
	_help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(_help)
	_result_box = Ui.vbox(8)
	_result_box.visible = false
	col.add_child(_result_box)
	_result_label = Ui.label("", "")
	_result_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_result_box.add_child(_result_label)
	_dispersion = DispersionView.new()
	_dispersion.custom_minimum_size.y = 90
	_result_box.add_child(_dispersion)
	col.add_child(Ui.spacer(true))
	var current := Ui.label("Attuali: audio %s · visivo %s" % [UiFormat.signed_ms(Settings.audio_offset_ms, 0),
			UiFormat.signed_ms(Settings.visual_offset_ms, 0)], "SmallLabel")
	current.name = "Current"
	col.add_child(current)
	var buttons := Ui.hbox(10)
	col.add_child(buttons)
	_secondary = Ui.button("", _on_secondary, "", 64)
	Ui.expand(_secondary)
	buttons.add_child(_secondary)
	_primary = Ui.button("", _on_primary, "AccentButton", 64)
	Ui.expand(_primary)
	buttons.add_child(_primary)
	_show_intro()


# ------------------------------------------------------------------ fasi

func _show_intro() -> void:
	_phase = Phase.INTRO
	_pulse.active = false
	_pulse.color = Palette.ACCENT_GOLD if _visual_phase else Palette.ACCENT_MANIA
	_pulse.taps = 0
	_pulse.queue_redraw()
	_result_box.visible = false
	_counter.text = "Tocca qui\na tempo"
	if not _visual_phase:
		_step_label.text = "Fase 1 di 2 · offset audio"
		_help.text = "Senti un click ogni mezzo secondo e vedi il cerchio pulsare.\n\nTocca il riquadro (o premi Spazio) a tempo con il CLICK, %d volte. I primi %d tocchi servono per prendere il ritmo e non contano.\n\nUsa le stesse cuffie o casse con cui giochi." % [CalibrationMath.TARGET_TAPS, CalibrationMath.DISCARD]
	else:
		_step_label.text = "Fase 2 di 2 · offset visivo"
		_help.text = "Ora niente suono: tocca a tempo con l'IMPULSO del cerchio, %d volte.\n\nServe a far comparire le note quando i tuoi occhi se le aspettano." % CalibrationMath.TARGET_TAPS
	_primary.text = "Inizia"
	_primary.disabled = false
	_secondary.text = "Salta questa fase" if not _visual_phase else "Fine"


func _start_run() -> void:
	_phase = Phase.RUNNING
	_beats_ms.clear()
	_errors.clear()
	_next_beat = 0
	_start_usec = Time.get_ticks_usec() + LEAD_IN_USEC
	_pulse.active = true
	_pulse.taps = 0
	_counter.text = "0 / %d" % CalibrationMath.TARGET_TAPS
	_primary.text = "In corso…"
	_primary.disabled = true
	_secondary.text = "Annulla"
	_result_box.visible = false


func _process(_delta: float) -> void:
	if _phase != Phase.RUNNING:
		return
	var now: int = Time.get_ticks_usec()
	var due: int = _start_usec + int(_next_beat * CalibrationMath.BEAT_INTERVAL_MS * 1000.0)
	if now < due:
		return
	# Battito: si registra l'istante in cui l'utente lo percepisce davvero.
	var t_ms: float = (now - _start_usec) / 1000.0
	if not _visual_phase:
		Sfx.play("click")
		t_ms += (AudioServer.get_time_to_next_mix() + AudioServer.get_output_latency()) * 1000.0
	_beats_ms.append(t_ms)
	_pulse.flash(_next_beat)
	_next_beat += 1
	if _next_beat > MAX_BEATS:
		_finish()


func _on_tap_input(e: InputEvent) -> void:
	var tap: bool = false
	if e is InputEventScreenTouch and e.pressed:
		tap = true
	# Il mouse vero sì, quello emulato dal tocco no (sarebbe un doppio tocco).
	elif e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT and e.device != InputEvent.DEVICE_ID_EMULATION:
		tap = true
	if tap:
		_tap_area.accept_event()
		_register_tap()


func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and _phase == Phase.RUNNING:
		var k: Key = (event as InputEventKey).keycode
		if k != KEY_ESCAPE:
			get_viewport().set_input_as_handled()
			_register_tap()


func _register_tap() -> void:
	if _phase != Phase.RUNNING:
		return
	var tap_ms: float = (Time.get_ticks_usec() - _start_usec) / 1000.0
	# Candidati: battiti già suonati + il prossimo previsto (per i tocchi in anticipo).
	var candidates: PackedFloat64Array = _beats_ms.duplicate()
	var next_ms: float = _next_beat * CalibrationMath.BEAT_INTERVAL_MS
	if not _visual_phase:
		next_ms += AudioServer.get_output_latency() * 1000.0
	candidates.append(next_ms)
	_errors.append(CalibrationMath.nearest_error(tap_ms, candidates))
	_pulse.taps = _errors.size()
	_counter.text = "%d / %d" % [_errors.size(), CalibrationMath.TARGET_TAPS]
	if _errors.size() >= CalibrationMath.TARGET_TAPS:
		_finish()


func _finish() -> void:
	_phase = Phase.RESULT
	_pulse.active = false
	_pulse.queue_redraw()
	_analysis = CalibrationMath.analyze(_errors)
	_result_box.visible = true
	_dispersion.errors = _analysis["used"]
	_dispersion.median = float(_analysis["median"])
	_dispersion.queue_redraw()
	_secondary.text = "Ripeti"
	_primary.disabled = false
	if not bool(_analysis["valid"]):
		_result_label.text = "Troppi pochi tocchi validi. Riprova seguendo il ritmo."
		_primary.text = "Riprova"
		return
	var value: float = CalibrationMath.visual_offset_from(_analysis) if _visual_phase else CalibrationMath.audio_offset_from(_analysis)
	var spread: float = float(_analysis["stdev"])
	var quality: String = "ottima" if spread < 15.0 else ("buona" if spread < 30.0 else "irregolare: meglio ripetere")
	_result_label.text = "Mediana degli errori: %s\nDispersione: ±%s ms (%s)\n\nOffset %s proposto: %s" % [
			UiFormat.signed_ms(float(_analysis["median"])), UiFormat.decimal(spread, 1), quality,
			"visivo" if _visual_phase else "audio", UiFormat.signed_ms(value, 0)]
	_primary.text = "Salva"


func _on_primary() -> void:
	match _phase:
		Phase.INTRO:
			_start_run()
		Phase.RESULT:
			if not bool(_analysis.get("valid", false)):
				_start_run()
				return
			if _visual_phase:
				var v: float = CalibrationMath.visual_offset_from(_analysis)
				Settings.set_value("visual_offset_ms", v)
				UiToast.show_on(self, "Offset visivo salvato: " + UiFormat.signed_ms(v, 0))
				_done()
			else:
				var a: float = CalibrationMath.audio_offset_from(_analysis)
				Settings.set_value("audio_offset_ms", a)
				UiToast.show_on(self, "Offset audio salvato: " + UiFormat.signed_ms(a, 0))
				_visual_phase = true
				_show_intro()


func _on_secondary() -> void:
	match _phase:
		Phase.INTRO:
			if _visual_phase:
				Router.back()
			else:
				_visual_phase = true
				_show_intro()
		Phase.RUNNING:
			_show_intro()
		Phase.RESULT:
			_start_run()


func _done() -> void:
	_phase = Phase.INTRO
	_step_label.text = "Completata"
	_help.text = "Fatto! Offset audio %s, offset visivo %s.\nPuoi sempre ritoccarli nelle Impostazioni o rifare la calibrazione." % [
			UiFormat.signed_ms(Settings.audio_offset_ms, 0), UiFormat.signed_ms(Settings.visual_offset_ms, 0)]
	_result_box.visible = false
	_primary.text = "Fine"
	_primary.pressed.disconnect(_on_primary)
	_primary.pressed.connect(func() -> void: Router.back())
	_secondary.text = "Ricomincia"
	_secondary.pressed.disconnect(_on_secondary)
	_secondary.pressed.connect(func() -> void: Router.goto(Router.CALIBRATION, false))


func handle_back() -> bool:
	if _phase == Phase.RUNNING:
		_show_intro()
		return true
	Router.back()
	return true


func _on_before_photo() -> void:
	match String(user_args().get("azione", "")):
		"risultato":
			# Errori sintetici (seed fisso) per vedere la schermata dei risultati.
			var rng := RandomNumberGenerator.new()
			rng.seed = 7
			_errors.clear()
			for i in CalibrationMath.TARGET_TAPS:
				_errors.append(rng.randfn(24.0, 9.0) + (80.0 if i < 4 else 0.0))
			_pulse.taps = _errors.size()
			_counter.text = "%d / %d" % [_errors.size(), CalibrationMath.TARGET_TAPS]
			_finish()
		"corso":
			_start_run()
