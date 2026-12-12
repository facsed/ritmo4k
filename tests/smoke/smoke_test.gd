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

	## Il pulsante "Salta" (v0.6) sposta il tempo grezzo, come SongClock.seek.
	func seek(ms: float) -> void:
		now_ms = ms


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
	await _phase_long_texts()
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


# ------------------------------------------------------------------ fase 2a: testi estremi (v0.6)

## Regressione v0.6 (piano 3.2): tag/difficoltà o titoli lunghi allargavano la UI oltre lo schermo
## e rompevano lo schermo intero. Ogni schermata con testi estremi, a 1280×720 e 1600×720:
## nessun Control visibile fuori dal viewport, nessuna Label non vuota schiacciata a ≤ 2 px.
const LONG_TOKEN := "-90OFFSET_" + "ABCDEFGHIJ0123456789ABCDEFGHIJ0123456789ABCDEFGHIJ0123456789ABCDEFGHIJ0123456789ABCDEFGHIJ0123456789ABCDEFGHIJ"
const LONG_CJK := "夜明けの向こう側で君を待っている物語の終わりと始まりの歌夜明けの向こう側で君を待っている物語の終わりと始まりの歌夜明けの向こう側で君を待っている物語の終わりと始"
const LONG_EMOJI := "👩‍👩‍👧‍👦👨‍💻🏳️‍🌈👩‍🚀🧑‍🎤👨‍👩‍👧👩‍🔬🧑‍🍳👨‍🎨👩‍✈️🧑‍🚒👨‍⚕️👩‍🏫🧑‍🌾👨‍🔧👩‍🏭🧑‍💼👨‍🔬👩‍🎤🧑‍🚀"
const LONG_TEXT_SCREENS: Array[String] = [
	"res://src/ui/screens/main_hub.tscn",
	"res://src/ui/screens/song_select.tscn",
	"res://src/ui/screens/results_screen.tscn",
	"res://src/ui/screens/import_screen.tscn",
	"res://src/ui/screens/settings_screen.tscn",
	"res://src/gameplay/gameplay_screen.tscn",
]


func _phase_long_texts() -> void:
	print("- testi estremi")
	if Library.get_all().is_empty():
		_fail("testi estremi: libreria vuota")
		return
	var base: BeatmapInfo = Library.get_all()[0]
	var saved_sel: BeatmapInfo = Game.selected_info
	var cases: Array[Dictionary] = [
		{"title": LONG_TOKEN, "artist": LONG_TOKEN, "version": "-90OFFSET", "creator": LONG_TOKEN},
		{"title": LONG_CJK, "artist": LONG_CJK, "version": LONG_CJK, "creator": LONG_CJK},
		{"title": LONG_EMOJI, "artist": LONG_EMOJI, "version": LONG_EMOJI, "creator": LONG_EMOJI},
		{"title": "Titolo normale", "artist": "Artista", "version": LONG_TOKEN, "creator": "mapper",
				"tags": " ".join(PackedStringArray(range(30).map(func(i: int) -> String: return "tag%d_lunghissimo" % i)))},
	]
	# Si modifica la voce VERA della libreria (e poi si rimette com'era): così ogni schermata la
	# trova selezionata qualunque criterio usi (percorso, ordinamento, ricerca).
	var keep: Dictionary = base.to_dict()
	var bad: int = 0
	for ci in cases.size():
		var c: Dictionary = cases[ci]
		base.title = c["title"]
		base.title_unicode = c["title"]
		base.artist = c["artist"]
		base.artist_unicode = c["artist"]
		base.version = c["version"]
		base.creator = c["creator"]
		base.tags = str(c.get("tags", ""))
		Game.select(base)
		for vs: Vector2i in [Vector2i(1280, 720), Vector2i(1600, 720)]:
			for path in LONG_TEXT_SCREENS:
				var vp := SubViewport.new()
				vp.size = vs
				vp.disable_3d = true
				add_child(vp)
				var inst: Control = (load(path) as PackedScene).instantiate() as Control
				vp.add_child(inst)
				for i in 10:
					await get_tree().process_frame
				var problems: PackedStringArray = find_overflow(inst, Vector2(vs))
				for p in problems.slice(0, 4):
					_fail("testi estremi #%d %s %dx%d: %s" % [ci, path.get_file(), vs.x, vs.y, p])
				bad += problems.size()
				vp.queue_free()
				await get_tree().process_frame
	var orig: BeatmapInfo = BeatmapInfo.from_dict(keep)
	for k in ["title", "title_unicode", "artist", "artist_unicode", "version", "creator", "tags"]:
		base.set(k, orig.get(k))
	Game.selected_info = saved_sel
	if bad == 0:
		print("  OK      %d casi × 2 viewport × %d schermate senza sforamenti" % [cases.size(), LONG_TEXT_SCREENS.size()])


## Control visibili fuori dal viewport (oltre 1 px) e Label non vuote larghe ≤ 2 px.
## I figli di ScrollContainer/clip_contents possono stare fuori: li ritaglia il genitore.
static func find_overflow(root: Control, vs: Vector2) -> PackedStringArray:
	var out: PackedStringArray = []
	var need: Vector2 = root.get_combined_minimum_size()
	if need.x > vs.x + 1.0:
		out.append("la radice chiede %.0f px di larghezza su %.0f" % [need.x, vs.x])
	_overflow_walk(root, vs, out, 0)
	return out


static func _overflow_walk(n: Node, vs: Vector2, out: PackedStringArray, depth: int) -> void:
	if n is CanvasItem and not (n as CanvasItem).visible:
		return
	if n is CanvasLayer:
		return  # toast e sovrimpressioni hanno un loro layer
	if n is Control:
		var c: Control = n
		var r: Rect2 = c.get_global_rect()
		if r.end.x > vs.x + 1.0 or r.position.x < -1.0:
			out.append("%s (%s) da x=%.0f a x=%.0f" % [c.name, c.get_class(), r.position.x, r.end.x])
			return
		if c is Label and (c as Label).text.strip_edges() != "" and c.size.x <= 2.0 and c.is_visible_in_tree():
			out.append("Label «%s» schiacciata a %.1f px" % [(c as Label).text.left(20), c.size.x])
		# la radice della schermata ritaglia (clip_contents) ma il suo contenuto deve comunque
		# entrare: il ritaglio vale solo per i contenitori interni
		if depth > 0 and (c is ScrollContainer or c.clip_contents):
			return
	for ch in n.get_children():
		_overflow_walk(ch, vs, out, depth + 1)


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
	await _phase_skip()
	await _phase_import_drop()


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


## v0.6 (piano 3.5): mappa con intro di 10 s e una pausa di 12 s, autoplay con "Salta"
## premuto appena possibile: due salti, e il risultato deve restare al 100%.
const SKIP_DIR := "user://songs/_smoke_salta"


func _phase_skip() -> void:
	print("- pulsante Salta in automatico")
	var src_dir: String = "res://songs/prova_120bpm"
	DirAccess.make_dir_recursive_absolute(SKIP_DIR)
	var wav: PackedByteArray = FileAccess.get_file_as_bytes(src_dir.path_join("prova_120bpm.wav"))
	var wf := FileAccess.open(SKIP_DIR.path_join("prova_120bpm.wav"), FileAccess.WRITE)
	wf.store_buffer(wav)
	wf.close()
	var lines: PackedStringArray = FileAccess.get_file_as_string(src_dir.path_join("prova_120bpm_facile.osu")).split("\n")
	var out: PackedStringArray = []
	var in_objs: bool = false
	var n: int = 0
	for line in lines:
		var l: String = line.strip_edges()
		if l.begins_with("Version:"):
			l = "Version:Salta"
		if l == "[HitObjects]":
			in_objs = true
			out.append(l)
			continue
		if in_objs and l != "":
			var p: PackedStringArray = l.split(",")
			if p.size() < 5 or int(p[2]) > 14000:
				continue
			# +8 s di intro; dopo la decima nota una pausa di 12 s
			p[2] = str(int(p[2]) + 8000 + (12000 if n >= 10 else 0))
			n += 1
			l = ",".join(p)
		out.append(l)
	var path: String = SKIP_DIR.path_join("salta.osu")
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string("\n".join(out))
	f.close()
	Library.scan_now()
	var info: BeatmapInfo = null
	for i in Library.get_all():
		if i.osu_path == path:
			info = i
	if info == null:
		_fail("Salta: mappa di prova non trovata nella libreria")
	else:
		Game.debug_skip_log.clear()
		Game.debug_auto_skip = true
		await _play_one(info)
		Game.debug_auto_skip = false
		# (l'intro può risultare saltata due volte: una dal clock vero prima che il test lo
		# sostituisca con quello finto)
		if not Game.debug_skip_log.has(SkipController.Kind.INTRO) or not Game.debug_skip_log.has(SkipController.Kind.BREAK):
			_fail("Salta: salti eseguiti %s, attesi intro e pausa" % str(Game.debug_skip_log))
		else:
			print("  OK      Salta: intro e pausa saltate, automatico al 100%")
	for fn in DirAccess.get_files_at(SKIP_DIR):
		DirAccess.remove_absolute(SKIP_DIR.path_join(fn))
	DirAccess.remove_absolute(SKIP_DIR)
	Library.scan_now()


## v0.6 (piano 3.3): file trascinati sulla finestra (fuori dalla schermata Importa) entrano nella
## coda globale: un .osz nuovo viene importato, una sua copia identica è un doppione, un .txt
## viene ignorato; alla fine la mappa nuova è in libreria e il servizio lo segnala.
const DROP_DIR := "user://smoke_drop"


func _phase_import_drop() -> void:
	print("- trascinamento globale e coda di importazione")
	DirAccess.make_dir_recursive_absolute(DROP_DIR)
	var osz: String = DROP_DIR.path_join("trascinata.osz")
	var copy: String = DROP_DIR.path_join("trascinata_copia.osz")
	var txt: String = DROP_DIR.path_join("note.txt")
	var zip := ZIPPacker.new()
	zip.open(ProjectSettings.globalize_path(osz))
	zip.start_file("prova_120bpm.wav")
	zip.write_file(FileAccess.get_file_as_bytes("res://songs/prova_120bpm/prova_120bpm.wav"))
	zip.close_file()
	var osu: String = FileAccess.get_file_as_string("res://songs/prova_120bpm/prova_120bpm_facile.osu")
	zip.start_file("trascinata.osu")
	zip.write_file(osu.replace("Version:", "Version:Trascinata ").to_utf8_buffer())
	zip.close_file()
	zip.close()
	DirAccess.copy_absolute(osz, copy)
	var tf := FileAccess.open(txt, FileAccess.WRITE)
	tf.store_string("non è una mappa")
	tf.close()
	ImportService.show_toasts = false
	var got: Array = []
	var on_map := func(p: String) -> void: got.append(p)
	ImportService.beatmap_imported.connect(on_map)
	var finished: Array = []
	var on_done := func(s: ImportQueue.ImportBatchSummary) -> void: finished.append(s)
	ImportService.batch_finished.connect(on_done)
	# Come il sistema operativo: il segnale della finestra principale, dalla schermata corrente.
	get_tree().root.files_dropped.emit(PackedStringArray([ProjectSettings.globalize_path(osz), ProjectSettings.globalize_path(copy), ProjectSettings.globalize_path(txt)]))
	var frames: int = 0
	while finished.is_empty() and frames < 1800:
		await get_tree().process_frame
		frames += 1
	ImportService.beatmap_imported.disconnect(on_map)
	ImportService.batch_finished.disconnect(on_done)
	ImportService.show_toasts = true
	if finished.is_empty():
		_fail("importazione trascinata: la coda non è finita")
	else:
		var s: ImportQueue.ImportBatchSummary = finished[0]
		if s.imported != 1 or s.duplicates != 1 or s.skipped != 1 or got.size() != 1:
			_fail("importazione trascinata: riepilogo «%s», mappe segnalate %d" % [s.text(), got.size()])
		else:
			print("  OK      trascinamento: ", s.text())
	# Pulizia: la cartella estratta in user://songs e i file di prova.
	if not got.is_empty():
		var song_dir: String = str(got[0]).get_base_dir()
		for fn in DirAccess.get_files_at(song_dir):
			DirAccess.remove_absolute(song_dir.path_join(fn))
		DirAccess.remove_absolute(song_dir)
	for fn in DirAccess.get_files_at(DROP_DIR):
		DirAccess.remove_absolute(DROP_DIR.path_join(fn))
	DirAccess.remove_absolute(DROP_DIR)
	if FileAccess.file_exists(ImportService.FAILED_PATH):
		DirAccess.remove_absolute(ImportService.FAILED_PATH)
	Library.scan_now()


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
	# v0.7: nella sola partita a rate diverso si prova anche l'OD scelto nel pannello.
	var want_od: float = -1.0
	if rate != 1.0:
		want_od = check_od_hp_panel(select, info, name)
	select._on_play()
	var gp: Node = await _wait_scene(Router.GAMEPLAY)
	if gp == null:
		_fail(name + ": la partita non parte")
		return
	if want_od >= 0.0:
		var played: BeatmapData = gp.get("_full_map")
		if played == null or absf(played.overall_difficulty - want_od) > 0.001:
			_fail(name + ": la partita non usa l'OD scelto nel pannello")
		if Game.selected_beatmap != null and absf(Game.selected_beatmap.overall_difficulty - info.overall_difficulty) > 0.001:
			_fail(name + ": l'OD scelto ha modificato la mappa della libreria")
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
	if want_od >= 0.0 and r != null and (absf(r.od_used - want_od) > 0.001 or not r.od_custom):
		_fail("%s: il risultato non registra l'OD scelto (od_used %.1f, atteso %.1f)" % [name, r.od_used, want_od])
	print("  OK      %s  acc %.2f%%  combo %d/%d  grado %s" % [name, r.accuracy * 100.0, r.max_combo, r.max_possible_combo, r.grade] if r != null else name)


## v0.7: apre "Precisione e vita", sposta l'OD di un passo e controlla riga e impostazioni.
## Restituisce l'OD base atteso in partita.
func check_od_hp_panel(select: SongSelectScreen, info: BeatmapInfo, name: String) -> float:
	select._open_od_hp()
	var panel: OdHpPanel = select._od_hp_panel
	if panel == null or not panel.is_open:
		_fail(name + ": il pannello Precisione e vita non si apre")
		return -1.0
	panel._step_od(-1 if info.overall_difficulty >= 5.0 else 1)
	var want: float = panel.current_od()
	if count_texts_containing(select._stats, "*") != 1:
		_fail(name + ": la riga OD · HP non segnala il valore cambiato")
	panel.close_panel()
	if panel.is_open:
		_fail(name + ": il pannello Precisione e vita non si chiude")
	return want


## Quanti pulsanti o Label (ancora vivi) hanno un testo che contiene part.
static func count_texts_containing(root: Node, part: String) -> int:
	var n: int = 0
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		if node.is_queued_for_deletion():
			continue
		if (node is Label and (node as Label).text.contains(part)) or (node is Button and (node as Button).text.contains(part)):
			n += 1
		for c in node.get_children():
			stack.append(c)
	return n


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
	# v0.7: con un OD scelto a mano le bande seguono l'OD giocato (od_used), non quello della mappa.
	var custom := PlayResult.new()
	custom.mode = b.mode
	custom.od_used = 9.5
	var played: BeatmapData = b.duplicate_beatmap()
	played.overall_difficulty = 9.5
	var pw: HitWindows = HitWindows.create(played, PlaySettings.new())
	var cb: Array[Dictionary] = ResultsScreen.bands_for(b, custom)
	if absf(float(cb[0]["ms"]) - pw.window(pw.order[0])) > 0.01:
		out.append("bande dei Risultati: OD scelto (od_used) ignorato")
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
