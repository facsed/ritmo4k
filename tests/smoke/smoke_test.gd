## Smoke test con autoload attivi (Agent D, QA). Tre fasi:
## 1. istanzia ogni schermata del Router, la lascia girare qualche frame e la libera;
## 2. ancore: ogni schermata dentro una SubViewport a 1280×720 e 1024×768 deve occupare tutto
##    il viewport, e il contenuto non deve chiedere più spazio di quello disponibile
##    (altrimenti esce dallo schermo e i testi vengono tagliati);
## 3. flusso completo per ogni mappa inclusa in res://songs: Song Select → GIOCA in automatico
##    (orologio simulato, molto più veloce del tempo reale) → Risultati. Controlla accuratezza
##    100%, Game.last_result valido, niente NaN nei testi e contatore della girandola.
## Gli errori di script li intercetta scripts/run_tests.ps1 leggendo l'output.
##   godot --headless --path . res://tests/smoke/smoke_test.tscn
extends Node

const SCREENS: Array[String] = [
	"res://src/ui/screens/main_hub.tscn",
	"res://src/ui/screens/song_select.tscn",
	"res://src/gameplay/gameplay_screen.tscn",
	"res://src/ui/screens/results_screen.tscn",
	"res://src/ui/screens/settings_screen.tscn",
	"res://src/ui/screens/calibration_wizard.tscn",
	"res://src/ui/screens/import_screen.tscn",
]
## Dimensioni della FINESTRA da provare. Il progetto usa stretch "canvas_items" + "expand"
## con base 1280×720: il viewport logico non scende mai sotto la base e si allarga nel verso
## libero (1024×768 → 1280×960). Vedi logical_size().
const WINDOW_SIZES: Array[Vector2i] = [Vector2i(1280, 720), Vector2i(1024, 768), Vector2i(2560, 1080)]
const BASE_SIZE := Vector2(1280, 720)
## Passo dell'orologio simulato per frame (ms di canzone). Piccolo abbastanza da non mettere
## due colpi di girandola dell'autoplay nello stesso frame.
const STEP_MS := 25.0
const MAX_FRAMES_PER_SCREEN := 600


## Orologio finto: il tempo avanza solo quando lo dice il test.
class FakeClock extends SongClock:
	var now_ms: float = 0.0

	func start(from_ms: float = 0.0, with_lead_in: bool = true) -> void:
		now_ms = from_ms - (lead_in_ms * get_rate() if with_lead_in else 0.0)

	## Stessa formula di SongClock: tutti e tre i livelli (dispositivo × rate, mappa, mp3).
	func time_ms() -> float:
		return now_ms - judge_offset_ms()


var _failures: int = 0
var _expect_skinned: bool = false
var _expect_offsets: bool = false
const RenderFixtures := preload("res://tests/unit/render/render_skin_fixtures.gd")


func _ready() -> void:
	# Il test sopravvive ai cambi di scena del Router: la "scena corrente" diventa un nodo
	# vuoto che change_scene_to_file può liberare al posto nostro.
	var holder := Node.new()
	holder.name = "SegnapostoScena"
	get_tree().root.add_child.call_deferred(holder)
	await get_tree().process_frame
	get_tree().current_scene = holder

	print("\n=== Smoke test ===")
	# Il test usa gli autoload veri e cambia alcune impostazioni: salviamo il file
	# dell'utente e lo rimettiamo com'era alla fine.
	var saved_cfg: PackedByteArray = FileAccess.get_file_as_bytes(Settings.PATH) if FileAccess.file_exists(Settings.PATH) else PackedByteArray()
	Library.scan_now()  # sincrona: scan_async vedrebbe solo la cache
	print("  libreria: %d mappe" % Library.get_all().size())
	_prepare_fake_result()
	await _phase_instantiate()
	await _phase_anchors()
	await _phase_wizard()
	await _phase_flow()
	if saved_cfg.is_empty():
		DirAccess.remove_absolute(Settings.PATH)
	else:
		var f := FileAccess.open(Settings.PATH, FileAccess.WRITE)
		f.store_buffer(saved_cfg)
		f.close()
	print("=== smoke: %d problemi ===" % _failures)
	get_tree().quit(0 if _failures == 0 else 1)


func _fail(msg: String) -> void:
	_failures += 1
	print("  FALLITO ", msg)


# ------------------------------------------------------------------ fase 1

## Selezione e risultato finti così gameplay e risultati hanno dati.
func _prepare_fake_result() -> void:
	if Library.get_all().is_empty():
		return
	Game.select(Library.get_all()[0])
	Game.play_settings = Settings.make_play_settings(Game.selected_info.osu_path)
	Game.play_settings.mods.append(ModId.Id.AUTOPLAY)
	var b: BeatmapData = Game.load_selected_beatmap()
	if b != null:
		var r: Ruleset = Ruleset.create(b, Game.play_settings)
		var sp: ScoreProcessor = ScoreProcessor.create(b, Game.play_settings, r.judgeable_count())
		Game.last_result = sp.build_result(null)


func _phase_instantiate() -> void:
	print("- schermate")
	for path in SCREENS:
		if not ResourceLoader.exists(path):
			_fail("manca " + path)
			continue
		var packed: PackedScene = load(path)
		var inst: Node = packed.instantiate() if packed != null else null
		if inst == null:
			_fail("non si istanzia " + path)
			continue
		add_child(inst)
		for i in 30:
			await get_tree().process_frame
		inst.queue_free()
		await get_tree().process_frame
		print("  OK      ", path)


# ------------------------------------------------------------------ fase 2

func _phase_anchors() -> void:
	print("- ancore")
	for win in WINDOW_SIZES:
		var sz := Vector2i(logical_size(Vector2(win)).round())
		for path in SCREENS:
			var vp := SubViewport.new()
			vp.size = sz
			vp.disable_3d = true
			add_child(vp)
			var inst: Control = (load(path) as PackedScene).instantiate() as Control
			vp.add_child(inst)
			for i in 12:
				await get_tree().process_frame
			var problems: PackedStringArray = check_screen_fills(inst, Vector2(sz))
			for p in problems:
				_fail("%s, finestra %dx%d (viewport %dx%d): %s" % [path.get_file(), win.x, win.y, sz.x, sz.y, p])
			if problems.is_empty():
				print("  OK      finestra %dx%d (viewport %dx%d) %s" % [win.x, win.y, sz.x, sz.y, path.get_file()])
			vp.queue_free()
			await get_tree().process_frame


## Viewport logico per una finestra (stretch canvas_items + aspect expand, base 1280×720).
static func logical_size(window: Vector2) -> Vector2:
	var scale: float = minf(window.x / BASE_SIZE.x, window.y / BASE_SIZE.y)
	return window / scale


## Problemi di ancoraggio di una schermata in un viewport di dimensione vs (vuoto = tutto bene).
static func check_screen_fills(inst: Control, vs: Vector2) -> PackedStringArray:
	var out: PackedStringArray = []
	var full := Rect2(Vector2.ZERO, vs)
	if not _rect_close(inst.get_global_rect(), full):
		out.append("radice %s invece di %s" % [inst.get_global_rect(), full])
	if inst is UiScreen:
		var screen := inst as UiScreen
		var pad: float = UiTheme.PADDING
		var expected := full.grow(-pad)
		if not _rect_close(screen.safe.get_global_rect(), full):
			out.append("area sicura %s" % screen.safe.get_global_rect())
		if not _rect_close(screen.body.get_global_rect(), expected):
			out.append("contenuto %s invece di %s" % [screen.body.get_global_rect(), expected])
		var need: Vector2 = screen.body.get_combined_minimum_size()
		if need.x > expected.size.x + 0.5 or need.y > expected.size.y + 0.5:
			out.append("il contenuto chiede %s ma ci sono %s: esce dallo schermo" % [need, expected.size])
	elif inst.get("_mania") != null or inst.get("_taiko") != null:
		var field: Control = inst.get("_mania") if inst.get("_mania") != null else inst.get("_taiko")
		if field.size.x < vs.x - 1.0:
			out.append("campo di gioco largo %.0f su %.0f" % [field.size.x, vs.x])
	return out


static func _rect_close(a: Rect2, b: Rect2) -> bool:
	return a.position.distance_to(b.position) < 1.0 and a.size.distance_to(b.size) < 1.0


# ------------------------------------------------------------------ fase 2b: wizard dell'offset

const WIZARD := "res://src/ui/screens/calibration_wizard.tscn"
const WIZARD_PHASES: Array[String] = ["0", "1", "1r", "1x", "2", "2t", "3", "3r"]


## Wizard a 1280×720, 4K e Tamburo, in tutte le fasi (dati sintetici di --fase=): nessun testo
## di pulsante tagliato, il pannello non costringe a scorrere per raggiungere i controlli e la
## striscia compatta non copre il titolo. (QA v0.3: «Avanti: allineam» tagliato nel 4K, passi
## ±1/±10 e «‹ Allineamento» nascosti sotto lo scorrimento nel Tamburo.)
func _phase_wizard() -> void:
	print("- wizard offset, tutte le fasi")
	for taiko in [false, true]:
		for fase in WIZARD_PHASES:
			var vp := SubViewport.new()
			vp.size = Vector2i(BASE_SIZE)
			vp.disable_3d = true
			add_child(vp)
			var w: CalibrationWizard = (load(WIZARD) as PackedScene).instantiate() as CalibrationWizard
			vp.add_child(w)
			for i in 3:
				await get_tree().process_frame
			w._change_mode(BeatmapData.Mode.TAIKO if taiko else BeatmapData.Mode.MANIA)
			w._apply_debug_phase(fase)
			for i in 6:
				await get_tree().process_frame
			var label: String = "%s fase %s" % ["Tamburo" if taiko else "4K", fase]
			var problems: PackedStringArray = find_clipped_buttons(w)
			problems.append_array(wizard_layout_problems(w))
			for p in problems:
				_fail("wizard %s: %s" % [label, p])
			if problems.is_empty():
				print("  OK      wizard ", label)
			w._release_audio()
			vp.queue_free()
			await get_tree().process_frame


## Pulsanti visibili il cui testo non entra (clip_text lo taglierebbe a metà parola).
static func find_clipped_buttons(root: Node) -> PackedStringArray:
	var out: PackedStringArray = []
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		for c in n.get_children():
			stack.append(c)
		if not n is Button or not (n as Button).is_visible_in_tree():
			continue
		var b := n as Button
		if b.text == "" or b.size.x <= 0.0:
			continue
		var font: Font = b.get_theme_font("font")
		var fs: int = b.get_theme_font_size("font_size")
		var sb: StyleBox = b.get_theme_stylebox("normal")
		var need: float = font.get_string_size(b.text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		need += sb.get_minimum_size().x if sb != null else 0.0
		if need > b.size.x + 1.0:
			out.append("testo tagliato nel pulsante '%s' (%.0f px su %.0f)" % [b.text, need, b.size.x])
	return out


## Pannello grande: il contenuto entra senza scorrere; striscia compatta: non copre il titolo.
static func wizard_layout_problems(w: CalibrationWizard) -> PackedStringArray:
	var out: PackedStringArray = []
	if w._panel.visible:
		var scroll: Control = w._panel_col.get_parent() as Control
		var need: float = w._panel_col.get_combined_minimum_size().y
		if need > scroll.size.y + 1.0:
			out.append("il pannello chiede %.0f px ma ne mostra %.0f: i controlli in fondo restano nascosti" % [need, scroll.size.y])
	if w._mini.visible:
		var title := Rect2(w._title.global_position, w._title.get_combined_minimum_size())
		if Rect2(w._mini.global_position, w._mini.size).intersects(title):
			out.append("la striscia compatta copre il titolo")
	return out


# ------------------------------------------------------------------ fase 3

func _phase_flow() -> void:
	print("- flusso completo in automatico")
	var infos: Array[BeatmapInfo] = []
	for info in Library.get_all():
		if info.osu_path.begins_with("res://songs/"):
			infos.append(info)
	if infos.is_empty():
		_fail("nessuna mappa in res://songs")
		return
	# Lista completa, senza filtri rimasti da una sessione precedente.
	Settings.song_filter_mode = -1
	for info in infos:
		await _play_one(info)
	await _phase_skin(infos)
	await _phase_offsets(infos)


## Offset a 3 livelli diversi da zero (dispositivo, visivo, mappa), a rate 1 e 1,5: l'automatico
## usa i tempi di giudizio e deve restare al 100%; il clock della partita deve avere proprio gli
## offset salvati (profilo attivo, frequenza attuale, mappa) e i playfield devono disegnare al
## tempo di giudizio − offset visivo × rate.
const OFFSET_DEVICE_MS := 40.0
const OFFSET_VISUAL_MS := 25.0
const OFFSET_MAP_MS := 15.0


func _phase_offsets(infos: Array[BeatmapInfo]) -> void:
	print("- offset a 3 livelli diversi da zero")
	var picked: Array[BeatmapInfo] = []
	for want_taiko in [false, true]:
		for info in infos:
			if (info.mode == BeatmapData.Mode.TAIKO) == want_taiko:
				picked.append(info)
				break
	Settings.set_device_audio_offset(OFFSET_DEVICE_MS)
	Settings.set_visual_offset(OFFSET_VISUAL_MS)
	for info in picked:
		Settings.set_map_offset(info.osu_path, OFFSET_MAP_MS)
	_expect_offsets = true
	for info in picked:
		await _play_one(info)
	await _play_one(picked[0], 1.5)
	_expect_offsets = false
	Settings.set_device_audio_offset(0.0)
	Settings.set_visual_offset(0.0)
	for info in picked:
		Settings.map_offsets.erase(info.osu_path)
	Settings.save_settings()


## Problemi degli offset del clock vero di una partita rispetto a quelli salvati.
static func check_clock_offsets(clock: SongClock, osu_path: String) -> PackedStringArray:
	var out: PackedStringArray = []
	if not is_equal_approx(clock.audio_offset_ms, Settings.device_audio_offset_ms()):
		out.append("offset dispositivo nel clock %.1f, salvato %.1f" % [clock.audio_offset_ms, Settings.device_audio_offset_ms()])
	if not is_equal_approx(clock.visual_offset_ms, Settings.visual_offset_now_ms()):
		out.append("offset visivo nel clock %.1f, salvato %.1f" % [clock.visual_offset_ms, Settings.visual_offset_now_ms()])
	if not is_equal_approx(clock.map_offset_ms, Settings.map_offset(osu_path)):
		out.append("offset mappa nel clock %.1f, salvato %.1f" % [clock.map_offset_ms, Settings.map_offset(osu_path)])
	return out


## Partite in automatico con una skin importata completa (sintetica, generata dal test):
## rendering dall'atlas in 4K e Tamburo, animazioni, giudizi e corpi LN della skin.
func _phase_skin(infos: Array[BeatmapInfo]) -> void:
	print("- partite con skin importata (sintetica)")
	var skin: SkinConfig = SkinLoader.load_skin_dir(RenderFixtures.render_complete())
	if skin == null or skin.spec == null or skin.pages.is_empty():
		_fail("skin sintetica non caricata")
		return
	var picked: Array[BeatmapInfo] = []
	var seen_taiko: bool = false
	var seen_mania: bool = false
	for info in infos:
		var taiko: bool = info.mode == BeatmapData.Mode.TAIKO
		if (taiko and not seen_taiko) or (not taiko and not seen_mania):
			picked.append(info)
			seen_taiko = seen_taiko or taiko
			seen_mania = seen_mania or not taiko
	var old_skin: SkinConfig = Game.skin
	Game.skin = skin
	_expect_skinned = true
	for info in picked:
		await _play_one(info)
	_expect_skinned = false
	Game.skin = old_skin


func _play_one(info: BeatmapInfo, rate: float = 1.0) -> void:
	var name: String = info.osu_path.get_file() + ("" if rate == 1.0 else " a %.2f×" % rate)
	Router.goto(Router.SONG_SELECT, false)
	var ss: Node = await _wait_scene(Router.SONG_SELECT)
	if ss == null:
		_fail(name + ": Song Select non aperto")
		return
	var select: SongSelectScreen = ss as SongSelectScreen
	if not select._list.select_path(info.osu_path, true):
		_fail(name + ": mappa non presente nella lista")
		return
	# Con questa mappa selezionata la schermata deve restare dentro il viewport.
	for k in 4:
		await get_tree().process_frame
	for p in check_screen_fills(select, select.get_viewport_rect().size):
		_fail(name + ": Song Select " + p)
	select._mods = [ModId.Id.AUTOPLAY]
	select._custom_rate = rate
	select._on_play()
	var gp: Node = await _wait_scene(Router.GAMEPLAY)
	if gp == null:
		_fail(name + ": la partita non parte")
		return
	# Orologio simulato al posto di quello vero (l'audio non serve).
	var real: SongClock = gp.get("_clock")
	if _expect_offsets:
		for p in check_clock_offsets(real, info.osu_path):
			_fail(name + ": " + p)
	if not is_equal_approx(real.get_rate(), rate):
		_fail("%s: rate del clock %.2f invece di %.2f" % [name, real.get_rate(), rate])
	var fake := FakeClock.new()
	gp.add_child(fake)
	fake.lead_in_ms = real.lead_in_ms
	fake.configure_offsets(real.audio_offset_ms, real.visual_offset_ms, real.map_offset_ms, real.mp3_offset_ms)
	fake.is_mp3 = real.is_mp3
	fake.set_rate(real.get_rate())
	fake.start(0.0, true)
	real.stop()
	gp.set("_clock", fake)
	(gp.get("_router") as TouchInputRouter).set("_clock", fake)

	var taiko: TaikoPlayfield = gp.get("_taiko")
	if _expect_skinned:
		var field: Node = taiko if taiko != null else gp.get("_mania")
		await get_tree().process_frame
		if field == null or not bool(field.get("_skinned")):
			_fail(name + ": la skin sintetica non è usata dal campo di gioco")
	var swell_seen: int = 0
	var swells: int = 0
	if taiko != null:
		for o in taiko.beatmap.hit_objects:
			if o.kind == HitObjectData.Kind.SWELL:
				swells += 1
	var drawn: Control = taiko if taiko != null else gp.get("_mania")
	var visual_errors: int = 0
	var limit: int = int((info.duration_ms + 10000.0) / STEP_MS)
	var frames: int = 0
	while get_tree().current_scene == gp and frames < limit:
		fake.now_ms += STEP_MS
		frames += 1
		await get_tree().process_frame
		if not is_instance_valid(gp):
			break
		# Il playfield disegna al tempo visivo: giudizio − offset visivo × rate.
		if get_tree().current_scene == gp and int(gp.get("_state")) == 1 and visual_errors == 0:
			var want: float = fake.time_ms() - fake.visual_offset_ms * fake.get_rate()
			var got: float = float(drawn.get("time_ms"))
			if absf(got - want) > 0.01:
				visual_errors += 1
				_fail("%s: il playfield disegna a %.2f ms invece di %.2f (offset visivo %.1f ms × %.2f)" % [name, got, want, fake.visual_offset_ms, fake.get_rate()])
		if taiko != null:
			swell_seen = maxi(swell_seen, int(taiko.get("_swell_hits")))
		var hud: GameHud = gp.get("_hud")
		var acc_text: String = String(hud.get("_acc_text")) if hud != null else ""
		if acc_text.to_lower().contains("nan") or acc_text.to_lower().contains("inf"):
			_fail(name + ": HUD mostra " + acc_text)
			break
	var res: Node = await _wait_scene(Router.RESULTS)
	if res == null:
		_fail("%s: i Risultati non arrivano (frame %d)" % [name, frames])
		return
	for p in check_result(Game.last_result, info.osu_path):
		_fail(name + ": " + p)
	if swells > 0 and swell_seen == 0:
		_fail(name + ": il contatore della girandola non ha ricevuto colpi")
	for p in find_bad_texts(res):
		_fail(name + ": testo nei Risultati " + p)
	for p in check_bands(Game.load_selected_beatmap()):
		_fail(name + ": " + p)
	var auto_badges: int = count_texts_starting(res, "Automatico")
	if auto_badges != 1:
		_fail("%s: %d badge 'Automatico' nei Risultati (atteso 1)" % [name, auto_badges])
	var r: PlayResult = Game.last_result
	print("  OK      %s  acc %.2f%%  combo %d/%d  grado %s" % [name, r.accuracy * 100.0, r.max_combo, r.max_possible_combo, r.grade] if r != null else name)


## Problemi di un risultato di autoplay (vuoto = valido).
static func check_result(r: PlayResult, osu_path: String) -> PackedStringArray:
	var out: PackedStringArray = []
	if r == null:
		out.append("Game.last_result è null")
		return out
	if r.osu_path != osu_path:
		out.append("risultato di un'altra mappa: " + r.osu_path)
	if not r.autoplay:
		out.append("risultato senza il segno 'automatico'")
	if not is_equal_approx(r.accuracy, 1.0):
		out.append("accuratezza %.4f invece di 1" % r.accuracy)
	if r.count(Judgement.Type.MISS) > 0:
		out.append("%d MISS in automatico" % r.count(Judgement.Type.MISS))
	if r.max_combo != r.max_possible_combo:
		out.append("combo %d su %d" % [r.max_combo, r.max_possible_combo])
	if r.hit_events.is_empty():
		out.append("nessun giudizio registrato")
	if r.grade != "SS":
		out.append("grado " + r.grade)
	if not r.passed:
		out.append("partita fallita")
	for v in [r.accuracy, r.mean_offset_ms, r.unstable_rate, r.final_hp]:
		if is_nan(float(v)) or is_inf(float(v)):
			out.append("valore non finito nel risultato")
	return out


## Le bande del grafico dei Risultati devono essere le finestre usate in partita, per
## entrambe le modalità di punteggio.
static func check_bands(b: BeatmapData) -> PackedStringArray:
	var out: PackedStringArray = []
	if b == null:
		return out
	for mode in [PlaySettings.ScoringMode.CLASSIC, PlaySettings.ScoringMode.MODERN]:
		var r := PlayResult.new()
		r.mode = b.mode
		r.scoring_mode = mode
		var s := PlaySettings.new()
		s.scoring_mode = mode
		var w: HitWindows = HitWindows.create(b, s)
		var bands: Array[Dictionary] = ResultsScreen.bands_for(b, r)
		for i in w.order.size():
			if absf(float(bands[i]["ms"]) - w.window(w.order[i])) > 0.01:
				out.append("bande dei Risultati diverse dalle finestre di gioco (modalità %d)" % mode)
				break
	return out


## Quante Label hanno un testo che inizia con prefix.
static func count_texts_starting(root: Node, prefix: String) -> int:
	var n: int = 0
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		if node is Label and (node as Label).text.begins_with(prefix):
			n += 1
		for c in node.get_children():
			stack.append(c)
	return n


## Label e Button con NaN/inf nel testo.
static func find_bad_texts(root: Node) -> PackedStringArray:
	var out: PackedStringArray = []
	var re := RegEx.create_from_string("(?i)\\b(nan|inf)\\b")
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		var text: String = ""
		if n is Label:
			text = (n as Label).text
		elif n is Button:
			text = (n as Button).text
		if re.search(text) != null:
			out.append("'%s'" % text)
		for c in n.get_children():
			stack.append(c)
	return out


## Aspetta che il Router abbia aperto la scena (null dopo troppi frame).
func _wait_scene(path: String) -> Node:
	for i in MAX_FRAMES_PER_SCREEN:
		var cur: Node = get_tree().current_scene
		if cur != null and cur.scene_file_path == path and cur.is_node_ready():
			for k in 3:
				await get_tree().process_frame
			return get_tree().current_scene if get_tree().current_scene == cur else null
		await get_tree().process_frame
	return null
