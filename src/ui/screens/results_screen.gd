## Risultati della partita (da `Game.last_result`).
## Sinistra: grado gigante (variante argento con Nascosto/Comparsa/Torcia), punteggio,
## accuratezza, combo massima, badge di mod e rate, Riprova / Indietro.
## Destra: distribuzione dei giudizi, grafico a dispersione degli scarti con le bande delle
## finestre di giudizio, Unstable Rate, scarto medio e "Applica lo scarto medio all'offset".
class_name ResultsScreen
extends UiScreen

const Menu := preload("res://src/ui/theme/resonance_menu.gd")


## Grado disegnato in grande dentro un anello (grafica procedurale).
class GradeBadge extends Control:
	var grade: String = "D"
	var color: Color = Palette.ACCENT_RED

	func _draw() -> void:
		var c: Vector2 = size * 0.5
		var r: float = minf(size.x, size.y) * 0.5 - 6.0
		draw_circle(c, r, Color(color, 0.08))
		draw_arc(c, r, 0, TAU, 96, Color(color, 0.85), 2.0, true)
		draw_arc(c, r - 10.0, -PI * 0.25, PI * 1.25, 64, Color(color, 0.3), 2.0, true)
		var f: Font = Menu.Style.SERIF
		var fs: int = int(r * (0.95 if grade.length() > 1 else 1.25))
		var ts: Vector2 = f.get_string_size(grade, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
		var base_y: float = c.y + f.get_ascent(fs) * 0.5 - f.get_descent(fs) * 0.35
		draw_string(f, Vector2(c.x - ts.x * 0.5, base_y), grade, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, color)


## Con pochi tocchi lo scarto medio dice poco del telefono.
const MIN_DEVICE_TAPS := 50

var historical: PlayResult
var _result: PlayResult
var _apply_button: Button
var _device_button: Button
var _row: BoxContainer
var _split: Control
## Scarto medio / UR dei soli tocchi (CalibrationMath.press_offset_stats).
var _press_stats: Dictionary = {"mean": 0.0, "ur": 0.0, "count": 0}
## Eventi della partita (per "Applica lo scarto medio").
var _events: Array[HitEvent] = []


func portrait_width() -> int:
	return 800


func _add_backdrop() -> void:
	Menu.install(self)


func _build() -> void:
	_result = historical if historical != null else Game.last_result
	if _result == null and is_photo_mode():
		_result = _demo_result()
	if _result == null:
		_build_empty()
		return

	# Intestazione: brano e difficoltà.
	var head := Ui.hbox(12)
	body.add_child(head)
	var back := Ui.button("‹", func() -> void: handle_back(), "GhostButton")
	back.custom_minimum_size = Vector2(UiTheme.BUTTON_HEIGHT, UiTheme.BUTTON_HEIGHT)
	back.add_theme_font_size_override("font_size", 30)
	head.add_child(back)
	var titles := Ui.vbox(0)
	Ui.expand(titles)
	head.add_child(titles)
	var t := Ui.label(_result.title if _result.title != "" else "Risultato", "HeaderLabel")
	t.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	t.clip_text = true
	titles.add_child(t)
	var detail := Ui.label("%s  ·  %s" % [_result.artist, _result.version], "MutedLabel")
	detail.clip_text = true
	detail.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	detail.tooltip_text = detail.text
	titles.add_child(detail)
	if _result.guest_name != "":
		body.add_child(Ui.label(_result.guest_name + " · " + _result.guest_datetime, "MutedLabel"))
	head.add_child(Ui.badge(Ui.mode_name(), Palette.LAVENDER))

	body.add_child(Menu.divider())
	# Due colonne affiancate; su uno schermo verticale (telefono in verticale) si impilano:
	# affiancate lasciavano il voto a metà altezza e un grafico alto come lo schermo.
	var row := BoxContainer.new()
	row.add_theme_constant_override("separation", int(UiTheme.GAP) + 4)
	Ui.expand(row, true, true)
	body.add_child(row)
	var began: int = Time.get_ticks_usec()
	_build_left(row)
	SlowLog.add("risultati, voto", began)
	began = Time.get_ticks_usec()
	_split = Menu.vertical_line()
	row.add_child(_split)
	_build_right(row)
	SlowLog.add("risultati, grafico", began)
	HubBackdrop.prepare_layers()
	_row = row
	_fit_orientation()
	if not resized.is_connected(_fit_orientation):
		resized.connect(_fit_orientation)


## Colonne impilate quando lo schermo è più alto che largo.
func _fit_orientation() -> void:
	if _row == null:
		return
	var stacked: bool = size.y > size.x
	_row.vertical = stacked
	_split.custom_minimum_size = Vector2(0, 1) if stacked else Vector2(1, 0)


func _build_empty() -> void:
	var box := Ui.vbox(16)
	box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	box.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	Ui.expand(box, true, true)
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	body.add_child(box)
	box.add_child(Ui.label("Nessun risultato da mostrare", "HeaderLabel", HORIZONTAL_ALIGNMENT_CENTER))
	var b := Ui.button("Torna alla selezione brani", func() -> void: Router.goto(Router.SONG_SELECT, false), "AccentButton")
	b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	box.add_child(b)


func _column(row: BoxContainer, weight: float, action: Control) -> VBoxContainer:
	var section := Ui.vbox(8)
	Ui.expand(section, true, true, weight)
	row.add_child(section)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	Ui.expand(scroll, true, true)
	section.add_child(scroll)
	section.add_child(action)
	var col := Ui.vbox(8)
	Ui.expand(col, true, true)
	scroll.add_child(col)
	return col


func _build_left(row: BoxContainer) -> void:
	var buttons := Ui.hbox(10)
	var col := _column(row, 0.75, buttons)
	var badge := GradeBadge.new()
	badge.grade = _result.grade
	badge.color = GradeStyle.color(_result.grade, _result.mods)
	badge.custom_minimum_size = Vector2(0, 170)
	Ui.expand(badge, true, true)
	col.add_child(badge)
	if GradeStyle.is_silver(_result.grade, _result.mods):
		col.add_child(Ui.label("variante argento", "SmallLabel", HORIZONTAL_ALIGNMENT_CENTER))

	var score := Ui.mono(UiFormat.score(_result.score), 44)
	score.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(score)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	col.add_child(grid)
	_stat(grid, "Accuratezza", UiFormat.percent(_result.accuracy))
	_stat(grid, "Combo massima", "%d / %d" % [_result.max_combo, _result.max_possible_combo])

	# Badge: mod, rate, stato.
	var badges := HFlowContainer.new()
	badges.alignment = FlowContainer.ALIGNMENT_CENTER
	col.add_child(badges)
	for m in _result.mods:
		if m == ModId.Id.AUTOPLAY and _result.autoplay:
			continue  # lo dice già il badge "Automatico: non salvato" qui sotto
		var d: Dictionary = ModSystem.definition(m)
		if not d.is_empty():
			badges.add_child(Ui.badge(String(d["name"]), Palette.LAVENDER))
	if _result.custom_od:
		badges.add_child(Ui.badge("OD " + UiFormat.decimal(_result.chart_od, 1), Palette.ACCENT_GOLD))
	if _result.custom_hp:
		badges.add_child(Ui.badge("HP " + UiFormat.decimal(_result.chart_hp, 1), Palette.ACCENT_GOLD))
	if not is_equal_approx(_result.rate, 1.0):
		badges.add_child(Ui.badge(UiFormat.rate(_result.rate), Palette.ACCENT_GOLD))
	if not _result.passed:
		badges.add_child(Ui.badge("FALLITA", Palette.ACCENT_RED))
	if _result.practice:
		badges.add_child(Ui.badge("Pratica: non salvato", Palette.MUTED))
	if _result.autoplay:
		badges.add_child(Ui.badge("Automatico: non salvato", Palette.MUTED))

	var back := Ui.button("Indietro", func() -> void: handle_back(), "", 64)
	Ui.expand(back)
	buttons.add_child(back)
	var retry := Ui.button("Riprova", _on_retry, "AccentButton", 64)
	Ui.expand(retry)
	buttons.add_child(retry)
	retry.visible = historical == null


func _stat(grid: GridContainer, name: String, value: String) -> void:
	var k := Ui.label(name, "MutedLabel")
	k.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	grid.add_child(k)
	grid.add_child(Ui.mono(value, 22))


func _build_right(row: BoxContainer) -> void:
	_apply_button = Ui.button("Applica lo scarto medio all'offset della mappa", _on_apply_offset, "", 64)
	var col := _column(row, 1.0, _apply_button)
	_device_button = Ui.button("Centra l'offset del telefono", _on_center_device, "", 64)
	col.add_child(Menu.heading("Giudizi", 26))
	var bars := JudgementBars.new()
	bars.setup(_judgement_rows())
	col.add_child(bars)
	col.add_child(Menu.heading("Precisione temporale", 26))

	# Statistiche dei soli tocchi: le code delle note lunghe (rilasci) non spostano l'offset.
	# Eventi su richiesta: in memoria per la partita appena finita, dal replay su disco
	# per un punteggio letto dall'indice (l'indice non contiene gli eventi).
	var events: Array[HitEvent] = Game.load_events(_result)
	_events = events
	_press_stats = CalibrationMath.press_offset_stats(events)
	var mean_ms: float = float(_press_stats["mean"])
	var scatter := OffsetScatterPlot.new()
	Ui.expand(scatter, true, true)
	scatter.setup(events, _bands(), mean_ms)
	col.add_child(scatter)
	_apply_button.visible = historical == null
	if historical != null and events.is_empty():
		scatter.hide()
		col.add_child(Ui.label("Grafico indisponibile · replay assente o danneggiato", "MutedLabel"))
	elif not events.is_empty():
		var legacy := events.any(func(e: HitEvent) -> bool: return e.judgement == Judgement.Type.MISS and not e.has_meta("target_ms"))
		col.add_child(Ui.label("○ Coda   │ Miss" + (" (tempo di giudizio storico)" if legacy else ""), "SmallLabel"))

	# Punteggio storico senza replay: niente eventi da cui ricalcolare, ma l'indice conserva UR
	# e scarto medio della partita. Mostrarli è meglio di uno zero che sembra un risultato.
	var ur: float = float(_press_stats["ur"])
	var shown_mean: float = mean_ms
	if historical != null and events.is_empty():
		ur = _result.unstable_rate
		shown_mean = _result.mean_offset_ms
	var stats := Ui.hbox(18)
	col.add_child(stats)
	stats.add_child(Ui.label("Unstable Rate", "MutedLabel"))
	stats.add_child(Ui.mono(UiFormat.decimal(ur, 1), 20, Palette.LAVENDER))
	stats.add_child(Ui.label("Scarto medio", "MutedLabel"))
	stats.add_child(Ui.mono(UiFormat.signed_ms(shown_mean), 20,
			Palette.ACCENT_GOLD if absf(shown_mean) >= 3.0 else Palette.TEXT_PRIMARY))
	_apply_button.tooltip_text = "Positivo = tocchi in ritardo: l'offset della mappa aumenta (in ms di brano: scarto × rate)."
	# Lo stesso scarto in ogni brano dipende dal telefono: correggerlo mappa per mappa non finisce mai.
	_device_button.visible = historical == null and OS.has_feature("mobile")
	_device_button.disabled = absf(mean_ms) < 0.5 or int(_press_stats["count"]) < MIN_DEVICE_TAPS
	_device_button.tooltip_text = "Vale per tutti i brani. Servono almeno %d tocchi." % MIN_DEVICE_TAPS
	col.add_child(_device_button)
	_apply_button.disabled = _result.osu_path == "" or absf(mean_ms) < 0.5 or int(_press_stats["count"]) == 0


func _judgement_rows() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var types: Array[Judgement.Type] = [Judgement.Type.PERFECT, Judgement.Type.GREAT, Judgement.Type.GOOD,
			Judgement.Type.OK, Judgement.Type.MEH, Judgement.Type.MISS]
	for j in types:
		out.append({"judgement": j, "label": Judgement.label(j), "count": _result.count(j)})
	return out


## Bande delle finestre di giudizio in ms "del giocatore" (come gli scarti, cioè divise per il rate).
func _bands() -> Array[Dictionary]:
	if historical != null:
		if _result.chart_od < 0:
			return []
		return bands_for(BeatmapData.new(), _result)
	return bands_for(_beatmap_for_windows(), _result)


## Le finestre dipendono anche dalla modalità di punteggio (4K classico = finestre diverse).
static func bands_for(b: BeatmapData, result: PlayResult) -> Array[Dictionary]:
	return HitWindows.bands_for(b, result)


## Mappa per l'OD: quella in memoria, altrimenti le sole intestazioni dal file, altrimenti default.
func _beatmap_for_windows() -> BeatmapData:
	if Game.selected_beatmap != null and Game.selected_beatmap.osu_path == _result.osu_path:
		return Game.selected_beatmap
	# I chart StepMania hanno percorsi "file.ssc#n": si controlla il file vero, senza "#n".
	if _result.osu_path != "" and FileAccess.file_exists(_result.osu_path.get_slice("#", 0)):
		var b: BeatmapData = OsuParser.parse_file(_result.osu_path, true)
		if b != null:
			return b
	var d := BeatmapData.new()
	d.mode = _result.mode
	return d


func _on_apply_offset() -> void:
	if historical != null:
		return
	var path: String = _result.osu_path
	# Scarto positivo = tocchi in ritardo → si aumenta l'offset (giudizi più tardi).
	# L'offset della mappa è in ms di BRANO: a rate 1,5 uno scarto di 10 ms reali vale 15 ms
	# (OffsetConfig.map_offset_after_mean, segno verificato in tests/unit/ui/test_results_offset.gd).
	var new_offset: float = CalibrationMath.map_offset_after_results(Settings.map_offset(path), _events, _result.rate)
	Settings.set_map_offset(path, new_offset)
	_apply_button.disabled = true
	_device_button.disabled = true
	_apply_button.text = "Offset della mappa: " + UiFormat.signed_ms(new_offset, 0)
	UiToast.show_on(self, "Offset della mappa salvato: " + UiFormat.signed_ms(new_offset, 0))


## Uno solo dei due pulsanti: insieme correggerebbero due volte lo stesso scarto.
func _on_center_device() -> void:
	var ms: float = Settings.shift_device_audio_offset(float(_press_stats["mean"]))
	_device_button.disabled = true
	_apply_button.disabled = true
	UiToast.show_on(self, "Offset audio del telefono: " + UiFormat.signed_ms(ms, 0))


func _on_retry() -> void:
	if historical != null:
		return
	if Game.selected_info == null or Game.selected_info.osu_path != _result.osu_path:
		for info in Library.get_all():
			if info.osu_path == _result.osu_path:
				Game.select(info)
				break
	if Game.selected_info == null:
		UiToast.show_on(self, "Mappa non trovata nella libreria", Palette.ACCENT_RED)
		return
	if Game.play_settings == null:
		Game.play_settings = Settings.make_play_settings(_result.osu_path)
	# L'offset della mappa potrebbe essere appena cambiato: lo aggiorniamo.
	Game.play_settings.map_offset_ms = Settings.map_offset(_result.osu_path)
	Router.goto(Router.GAMEPLAY, false)


func handle_back() -> bool:
	if historical != null:
		queue_free()
		return true
	Router.goto(Router.SONG_SELECT, false)
	return true


## Risultato finto per le foto di verifica (seed fisso, nessun salvataggio).
func _demo_result() -> PlayResult:
	var r := PlayResult.new()
	r.title = "Prova sintetica"
	r.artist = "Ritmo4K"
	r.version = "Normale"
	r.mods = [ModId.Id.HIDDEN, ModId.Id.DOUBLE_TIME]
	r.rate = 1.5
	r.score = 912345
	r.max_combo = 812
	r.max_possible_combo = 900
	r.grade = "S"
	var rng := RandomNumberGenerator.new()
	rng.seed = 42
	var counts: Dictionary = {}
	for i in 900:
		var off: float = rng.randfn(6.0, 18.0)
		var j: Judgement.Type = Judgement.Type.PERFECT
		var a: float = absf(off)
		if i % 97 == 50:
			j = Judgement.Type.MISS
			off = NAN
		elif a > 60.0:
			j = Judgement.Type.MEH
		elif a > 45.0:
			j = Judgement.Type.OK
		elif a > 30.0:
			j = Judgement.Type.GOOD
		elif a > 16.5:
			j = Judgement.Type.GREAT
		r.hit_events.append(HitEvent.make(i, j, off, 1000.0 + i * 120.0, i % 4))
		counts[int(j)] = int(counts.get(int(j), 0)) + 1
	r.counts = counts
	r.compute_offset_stats()
	r.accuracy = 0.9712
	return r
