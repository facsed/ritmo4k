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
	"res://src/ui/screens/pc_import_screen.tscn",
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
	await _phase_catalog()
	await _phase_wizard()
	await _phase_practice()
	await _phase_home()
	await _phase_covers()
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


# ------------------------------------------------------------------ pratica

## Il pannello della Pratica riavvia il tratto in qualunque momento. Con una corsia tenuta il
## rilascio arrivava alle regole appena create con il tempo vecchio (tutte le note fino a lì
## diventavano MISS); durante il conto alla rovescia il numero restava sullo schermo.
func _phase_practice() -> void:
	print("- pratica")
	Game.play_settings = Settings.make_play_settings(Game.selected_info.osu_path)
	Game.play_settings.practice = true
	var screen := (load("res://src/gameplay/gameplay_screen.tscn") as PackedScene).instantiate() as Control
	add_child(screen)
	await get_tree().process_frame
	(screen.get("_clock") as SongClock).seek(20000.0)
	var down := InputEventKey.new()
	down.keycode = OS.find_keycode_from_string(Settings.keys_mania[0])
	down.pressed = true
	var router := screen.get("_router") as TouchInputRouter
	_check_touch_quarters(screen, router)
	router.handle_event(down)
	if not router.is_lane_down(0):
		_fail("pratica: la corsia di prova non risulta premuta")
	screen.call("_on_practice_changed", "rate", 0.05)
	var judged: int = (screen.get("_ruleset") as Ruleset).events.size()
	if judged > 0:
		_fail("pratica: %d giudizi appena riavviato il tratto" % judged)
	screen.call("_pause")
	screen.call("_resume")
	screen.call("_on_practice_changed", "a", 1000.0)
	if (screen.get("_countdown") as Label).visible or (screen.get("_pause_menu") as Control).visible:
		_fail("pratica: conto alla rovescia o menu rimasti sullo schermo dopo il riavvio")
	screen.queue_free()
	await get_tree().process_frame
	_prepare_fake_result()
	print("  OK      riavvio del tratto")


## Tutto lo schermo è zona di gioco, angoli compresi; il pulsante pausa resta un pulsante.
func _check_touch_quarters(screen: Control, router: TouchInputRouter) -> void:
	var panel := screen.get("_practice_panel") as Control
	panel.visible = false
	var vs: Vector2 = get_viewport().get_visible_rect().size
	var points: Array[Vector2] = [Vector2(2, vs.y - 2), Vector2(vs.x * 0.3, 2), Vector2(vs.x * 0.7, vs.y * 0.5), vs - Vector2(2, 2)]
	for i in points.size():
		if not router.handle_event(_touch(i, points[i], true)) or not router.is_lane_down(i):
			_fail("touch: il punto %s non preme la corsia %d" % [points[i], i])
	for i in points.size():
		router.handle_event(_touch(i, points[i], false))
		if router.is_lane_down(i):
			_fail("touch: corsia %d ancora premuta dopo il rilascio" % i)
	var pause := screen.get("_pause_button") as Control
	if router.handle_event(_touch(0, pause.get_global_rect().get_center(), true)):
		_fail("touch: il pulsante pausa vale come colpo")
	panel.visible = true


func _touch(index: int, at: Vector2, pressed: bool) -> InputEventScreenTouch:
	var event := InputEventScreenTouch.new()
	event.index = index
	event.position = at
	event.pressed = pressed
	return event



## Home vera su molti formati: ogni comando è dentro lo schermo, abbastanza
## grande per un dito e separato dagli altri.
func _phase_home() -> void:
	print("- home")
	for win: Vector2 in [Vector2(1280, 720), Vector2(1024, 768), Vector2(2400, 1080), Vector2(3840, 1080), Vector2(1080, 1920), Vector2(1080, 2400), Vector2(800, 800), Vector2(900, 1000)]:
		var vp := SubViewport.new()
		vp.size = Vector2i(logical_size(win).round())
		vp.disable_3d = true
		add_child(vp)
		var hub: Control = (load("res://src/ui/screens/main_hub.tscn") as PackedScene).instantiate() as Control
		vp.add_child(hub)
		for i in 4:
			await get_tree().process_frame
		hub.get("_library_label").text = "Importa · un pacchetto dal nome davvero molto lungo.osz · 12/40"
		hub.get("_library_label").fit()
		var rects: Dictionary = {}
		for key: String in ["_title", "_play", "_import", "_skin", "_library_label", "_motion_pill", "_access", "_settings", "_player_card"]:
			rects[key] = (hub.get(key) as Control).get_global_rect()
		for key: String in rects:
			var r: Rect2 = rects[key]
			if not Rect2(Vector2.ZERO, vp.size).grow(0.5).encloses(r):
				_fail("home %s: %s esce dallo schermo %s" % [win, key, r])
			if key in ["_play", "_import", "_skin", "_access", "_settings"] and minf(r.size.x, r.size.y) < 44.0:
				_fail("home %s: %s troppo piccolo %s" % [win, key, r])
			for other: String in rects:
				if other > key and r.intersects(rects[other]):
					_fail("home %s: %s sopra %s" % [win, key, other])
		if (hub.get("_player_card") as MusicPlayerCard).size.y > (hub.get("_composition") as HomeComposition).player.size.y + 0.5:
			_fail("home %s: il lettore cresce oltre lo spazio previsto" % win)
		var bar := hub.get("_player_card").get("_progress") as Control
		if not bar.show_behind_parent:
			_fail("home: la barra del lettore copre il pallino")
		var sheet := hub.get("_profile") as UiDrawer
		if sheet.panel_width > vp.size.x:
			_fail("home %s: pannello di accesso più largo dello schermo" % win)
		var need: Vector2 = (hub.get("_player_card").get("_row") as Control).get_combined_minimum_size()
		if need.x > (rects["_player_card"] as Rect2).size.x:
			_fail("home %s: il lettore chiede %.0f px su %.0f" % [win, need.x, (rects["_player_card"] as Rect2).size.x])
		vp.queue_free()
		await get_tree().process_frame
	print("  OK      formati")


## Set in cui ogni difficoltà ha il proprio sfondo: la copertina al centro segue la difficoltà.
func _phase_covers() -> void:
	print("- copertine per difficoltà")
	var root := "user://smoke_covers"
	DirAccess.make_dir_recursive_absolute(root)
	var charts: Array[BeatmapInfo] = []
	for i in 3:
		var info := BeatmapInfo.new()
		info.folder_path = root
		info.osu_path = root.path_join("%d.osu" % i)
		info.version = "Brano %d" % i
		if i < 2:
			info.background_path = root.path_join("sfondo_%d.png" % i)
			var image := Image.create_empty(1920, 1080, false, Image.FORMAT_RGB8)
			image.fill([Color.RED, Color.BLUE][i])
			image.save_png(info.background_path)
		charts.append(info)
	charts[2].background_path = root.path_join("assente.png")
	var strip: Control = (load("res://src/ui/widgets/library_strip.gd") as GDScript).new()
	strip.set("artwork", true)
	strip.size = Vector2(700, 420)
	add_child(strip)
	strip.set("covers", {SongListLogic.set_key(charts[0]): charts[0].background_path})
	strip.set("charts", [charts[0]] as Array[BeatmapInfo])
	# La terza ha il file mancante: vale la copertina del set.
	for step: Array in [[0, 0], [1, 1], [0, 0], [2, 0]]:
		strip.call("select", 0, charts[step[0]])
		var wanted: String = charts[step[1]].background_path
		var limit: int = Time.get_ticks_msec() + 8000
		while Time.get_ticks_msec() < limit and (strip.call("_cover_path", charts[step[0]]) != wanted or strip.get("_detail").get_value(wanted) == null or strip.get("_leaving") != null):
			await get_tree().process_frame
		var tex: Texture2D = strip.get("_detail").get_value(wanted)
		if strip.call("_cover_path", charts[step[0]]) != wanted or tex == null:
			_fail("copertina di %s: attesa %s" % [charts[step[0]].version, wanted.get_file()])
		elif tex.get_width() < 640:
			_fail("copertina a bassa risoluzione: %s" % tex.get_size())
		if strip.get("_leaving") != null:
			_fail("la copertina precedente resta sotto la nuova")
	# Scorrendo via, il brano tiene lo sfondo della difficoltà scelta e non torna al primo del set.
	var other := BeatmapInfo.new()
	other.folder_path = root.path_join("altro")
	other.osu_path = other.folder_path.path_join("a.osu")
	var both: Array[Dictionary] = [
		{"key": SongListLogic.set_key(charts[0]), "infos": charts},
		{"key": SongListLogic.set_key(other), "infos": [other] as Array[BeatmapInfo]}]
	var layout := preload("res://src/ui/logic/song_catalog.gd").Layout.new(both, false)
	var memory := {SongListLogic.set_key(charts[1]): charts[1].osu_path}
	strip.set("charts", layout.slots)
	strip.set("resolve", func(slot: int) -> BeatmapInfo: return layout.preferred(slot, memory))
	strip.call("select", 0, charts[1])
	strip.call("browse", 1, other, true)
	for moment in ["durante lo scorrimento", "dopo la scelta di un altro brano"]:
		if strip.call("_info", 0) != charts[1]:
			_fail("sfondo perso " + moment)
		strip.call("select", 1, other)
	strip.queue_free()
	await get_tree().process_frame
	for i in 2:
		DirAccess.remove_absolute(charts[i].background_path)
	DirAccess.remove_absolute(root)
	print("  OK      sfondo per difficoltà")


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
	elif inst.get("_mania") != null:
		var field: Control = inst.get("_mania")
		if field.size.x < vs.x - 1.0:
			out.append("campo di gioco largo %.0f su %.0f" % [field.size.x, vs.x])
	return out


static func _rect_close(a: Rect2, b: Rect2) -> bool:
	return a.position.distance_to(b.position) < 1.0 and a.size.distance_to(b.size) < 1.0


# ------------------------------------------------------------------ fase 2b: wizard dell'offset

const WIZARD := "res://src/ui/screens/calibration_wizard.tscn"
const WIZARD_PHASES: Array[String] = ["0", "1", "1r", "1x", "2", "2t", "3", "3r"]


## Wizard a 1280×720, in tutte le fasi (dati sintetici di --fase=): nessun testo
## di pulsante tagliato, il pannello non costringe a scorrere per raggiungere i controlli e la
## striscia compatta non copre il titolo. (QA v0.3: «Avanti: allineam» tagliato, passi
## ±1/±10 nascosti sotto lo scorrimento.)
func _phase_wizard() -> void:
	print("- wizard offset, tutte le fasi")
	for fase in WIZARD_PHASES:
		var vp := SubViewport.new()
		vp.size = Vector2i(BASE_SIZE)
		vp.disable_3d = true
		add_child(vp)
		var w: CalibrationWizard = (load(WIZARD) as PackedScene).instantiate() as CalibrationWizard
		vp.add_child(w)
		for i in 3:
			await get_tree().process_frame
		w._apply_debug_phase(fase)
		for i in 6:
			await get_tree().process_frame
		var label: String = "fase " + fase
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
	# Il titolo non entra nelle colonne del 4K (QA 2026-12: la fine del titolo stava
	# sopra la prima colonna).
	var title_text := Rect2(w._title.global_position, w._title.get_combined_minimum_size())
	if w._mania != null and w._mania.is_visible_in_tree():
		var stage: Rect2 = w._mania.stage_bounds()
		var stage_left: float = TouchInputRouter.viewport_safe_rect(w.get_viewport_rect().size).position.x + stage.position.x
		if title_text.end.x + 12.0 > stage_left:  # almeno 12 px di respiro
			out.append("il titolo (fino a %.0f px) entra nelle colonne (da %.0f px)" % [title_text.end.x, stage_left])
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
	await _phase_preview()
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
	picked.append(infos[0])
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
## rendering dall'atlas, animazioni, giudizi e corpi LN della skin.
func _phase_skin(infos: Array[BeatmapInfo]) -> void:
	print("- partite con skin importata (sintetica)")
	var skin: SkinConfig = SkinLoader.load_skin_dir(RenderFixtures.render_complete())
	if skin == null or skin.spec == null or skin.pages.is_empty():
		_fail("skin sintetica non caricata")
		return
	var picked: Array[BeatmapInfo] = []
	picked.append(infos[0])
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

	if _expect_skinned:
		var field: Node = gp.get("_mania")
		await get_tree().process_frame
		if field == null or not bool(field.get("_skinned")):
			_fail(name + ": la skin sintetica non è usata dal campo di gioco")
	var drawn: Control = gp.get("_mania")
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


func _phase_catalog() -> void:
	print("- libreria, nessun risultato e ripristino")
	var screen := preload("res://src/ui/screens/song_select.tscn").instantiate() as SongSelectScreen
	add_child(screen)
	await get_tree().process_frame
	var infos := screen._list.visible_infos()
	if not infos.is_empty():
		var path := infos.back().osu_path as String
		screen._list.select_path(path, true)
		screen._pending_seek = 5000.0
		screen._search.text = "zzzzzzzzzzzzzzzzzzzzzzzzzzzzz"
		screen._on_search_changed(screen._search.text)
		if not screen._play_button.disabled:
			_fail("Gioca attivo durante la ricerca")
		screen._refresh_list()
		if screen._current != null or not screen._list.is_empty() or screen._pending_seek >= 0:
			_fail("selezione o seek rimasti dopo un filtro vuoto")
		screen._search.text = ""
		screen._refresh_list()
		if screen._current == null or screen._current.osu_path != path or screen._play_button.disabled:
			_fail("selezione non ripristinata")
		screen._page(1)
		await get_tree().process_frame
		if not screen._grid.is_visible_in_tree():
			_fail("griglia pack non visibile")
		screen._choose_pack(0)
		screen._page(2)
		await get_tree().process_frame
		if not screen._list.is_visible_in_tree():
			_fail("lista chart non visibile")
		screen.handle_back()
		screen._toggle_preview()
		if not screen._preview_col.visible or screen._normal.visible:
			_fail("anteprima non raggiungibile")
		screen.handle_back()
		if screen._expanded or not screen._normal.visible:
			_fail("ritorno dall'anteprima")
		if infos.size() > 1:
			screen._seek_chart(0)
			var pack := screen._pack_key
			screen._art._settle(1)
			await get_tree().create_timer(0.25).timeout
			if screen._current != infos[1] or screen._pack_key != pack:
				_fail("snap chart o cambio pack indesiderato")
			screen._choose_pack(1)
			screen._choose_pack(0)
			if screen._current != infos[1]:
				_fail("ripristino chart del pack")
			screen._choose_chart(infos.size()-1)
		# Uscita con caricamento appena avviato.
		screen._loader.request(infos.back())
	screen.queue_free()
	await get_tree().process_frame


func _preview_loaded(screen: SongSelectScreen) -> bool:
	for i in MAX_FRAMES_PER_SCREEN:
		if screen._beatmap != null and (screen._clock.is_playing() or screen._clock.is_paused()):
			return true
		await get_tree().process_frame
	_fail("timeout caricamento della preview")
	return false


func _phase_preview() -> void:
	print("- anteprima, seek, pausa, A–B, rate e ritorno da Skin")
	Router.goto(Router.SONG_SELECT, false)
	var screen := await _wait_scene(Router.SONG_SELECT) as SongSelectScreen
	if screen == null:
		_fail("apertura libreria per anteprima")
		return
	var path := "res://songs/prova_120bpm/prova_120bpm_facile.osu"
	if not screen._list.select_path(path, true):
		_fail("mappa prova_120bpm assente")
		return
	if not await _preview_loaded(screen):
		return
	screen._toggle_pause()
	var frozen := screen._clock.time_ms()
	screen._toggle_preview()
	await get_tree().process_frame
	if not screen._clock.is_paused() or not is_equal_approx(screen._clock.time_ms(), frozen):
		_fail("apertura anteprima ha spostato il clock in pausa")
	screen._on_scrub_ended(5000.0)
	screen._update_preview_time()
	if absf(screen._clock.time_ms() - 5000.0) > 0.1 or not screen._clock.is_paused():
		_fail("seek con clock in pausa")
	if not is_equal_approx(screen._preview._last_t, screen._clock.visual_time_at(5000.0)):
		_fail("tempo visivo dell'anteprima")
	var other := "res://songs/prova_120bpm/prova_120bpm_normale.osu"
	if not screen._list.select_path(other,true) or not await _preview_loaded(screen):
		_fail("cambio difficoltà")
		return
	if not screen._clock.is_paused() or absf(screen._clock.time_ms() - 5000.0) > 0.1:
		_fail("audio comune riavviato")
	screen._practice_button.button_pressed = true
	var graph := screen._graph
	for down in [true,false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = down
		event.position = Vector2(graph.size.x * (0.65 if down else 0.25), 45)
		graph._gui_input(event)
	var a := screen._loop_a
	var b := screen._loop_b
	if b - a < 1000 or absf(screen._clock.time_ms() - a) > 0.1:
		_fail("selezione A–B inversa")
	screen._set_rate(1.25)
	if screen._loop_a != a or screen._loop_b != b or not is_equal_approx(screen._clock.get_rate(),1.25):
		_fail("rate e intervallo in millisecondi di brano")
	screen._toggle_pause()
	screen._on_scrub_ended(b+10)
	screen._update_preview_time()
	if absf(screen._clock.time_ms()-a) > 100:
		_fail("riavvio del loop alla posizione A")
	screen._toggle_pause()
	var before := screen._clock.time_ms()
	screen._on_skin()
	if await _wait_scene(Router.SETTINGS) == null:
		_fail("apertura Skin")
		return
	Router.back()
	screen = await _wait_scene(Router.SONG_SELECT) as SongSelectScreen
	if screen == null or not await _preview_loaded(screen):
		_fail("ritorno alla libreria")
		return
	if not screen._expanded or screen._current.osu_path != other or not screen._practice or screen._loop_a != a or screen._loop_b != b:
		_fail("selezione, intervallo o vista persi tornando da Skin")
	# In pausa il tempo è fermo: la posizione deve tornare identica, anche su una macchina carica.
	var drift: float = absf(screen._clock.time_ms() - before)
	if not screen._clock.is_paused() or drift > 0.001 or not is_equal_approx(screen._clock.get_rate(),1.25):
		_fail("trasporto perso tornando da Skin (in pausa: %s, scarto %.4f ms, rate %.2f)" % [
				screen._clock.is_paused(), drift, screen._clock.get_rate()])
	screen._open_records()
	screen.handle_back()
	if not screen._expanded or screen._records.is_open:
		_fail("Back sui record ha chiuso anche la preview")
	screen._toggle_preview()
	if not screen._clock.is_paused() or absf(screen._clock.time_ms()-before) > 0.1:
		_fail("chiusura anteprima ha spostato il clock")
	screen._practice_button.button_pressed = false
	screen._set_rate(1.0)
	# _wait_scene deve osservare un vero cambio scena prima della prossima partita.
	screen.handle_back()
	if await _wait_scene(Router.HUB) == null:
		_fail("ritorno alla Home dopo anteprima")
	else:
		print("  OK      percorso preview → Skin → preview → Home completato")
