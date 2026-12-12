## Flusso di una skin importata dall'utente, con gli autoload veri (QA v0.3). Non fa parte del
## quality gate: si lancia a mano, in finestra o headless, con una cartella user di prova.
##   godot --path . res://tests/smoke/qa_flusso_skin.tscn -- --qa-fase=importa|esci|cache [--qa-foto=x.png]
## Fasi:
##   importa: crea un .osk dalla skin sintetica completa dei test di rendering, lo "trascina" sulla
##            schermata Importa (segnale files_dropped della finestra, come fa Windows), aspetta la
##            fine, la sceglie dalla scheda Skin delle Impostazioni e gioca 4K e Tamburo in automatico
##            controllando che il campo di gioco disegni dall'atlas della skin;
##   esci:    avvia l'importazione di una skin e chiude il gioco subito (niente "Thread destroyed",
##            niente risorse in uso all'uscita: lo si legge nell'output di Godot);
##   cache:   con la skin già importata e scelta, la partita la apre dalla cache su disco.
## Ogni problema stampa "QA FALLITO"; alla fine "QA: n problemi".
extends Node

const RenderFixtures := preload("res://tests/unit/render/render_skin_fixtures.gd")
const SKIN_NAME := "qa_skin_completa"
const MANIA := "res://songs/ritmo_tenute_140/ritmo_tenute_140_note_lunghe.osu"
const TAIKO := "res://songs/ritmo_tamburo_160/ritmo_tamburo_160_tamburo.osu"
const MAX_FRAMES := 1200

var _failures: int = 0
var _args: Dictionary = {}


func _ready() -> void:
	_args = UiScreen.user_args()
	var holder := Node.new()
	holder.name = "SegnapostoScena"
	get_tree().root.add_child.call_deferred(holder)
	await get_tree().process_frame
	get_tree().current_scene = holder
	var fase: String = str(_args.get("qa-fase", "importa"))
	print("=== QA flusso skin: ", fase, " ===")
	match fase:
		"importa":
			await _import_and_play()
		"esci":
			await _quit_during_import()
			return
		"cache":
			await _play_from_cache()
	print("=== QA: %d problemi ===" % _failures)
	get_tree().quit(0 if _failures == 0 else 1)


func _fail(msg: String) -> void:
	_failures += 1
	print("  QA FALLITO ", msg)


## .osk della skin sintetica completa, nella cartella di importazione del gioco.
func _make_osk(file_name: String) -> String:
	var src: String = RenderFixtures.render_complete()
	var osk: String = ImportScreen.IMPORT_DIR.path_join(file_name)
	DirAccess.make_dir_recursive_absolute(ImportScreen.IMPORT_DIR)
	var zip := ZIPPacker.new()
	if zip.open(ProjectSettings.globalize_path(osk)) != OK:
		_fail("non riesco a creare " + osk)
		return ""
	ImportScreen._zip_dir(zip, src, "")
	zip.close()
	return osk


func _import_and_play() -> void:
	var osk: String = _make_osk(SKIN_NAME + ".osk")
	if osk == "":
		return
	Router.goto(Router.IMPORT)
	var imp: ImportScreen = await _wait_scene(Router.IMPORT) as ImportScreen
	if imp == null:
		_fail("schermata Importa non aperta")
		return
	get_window().files_dropped.emit(PackedStringArray([ProjectSettings.globalize_path(osk)]))
	var frames: int = 0
	while (imp._busy or frames < 2) and frames < MAX_FRAMES:
		frames += 1
		await get_tree().process_frame
	if imp._busy:
		_fail("importazione non finita dopo %d frame" % frames)
		return
	if not SKIN_NAME in SkinLoader.list_skins():
		_fail("la skin non è in user://skins dopo l'importazione: %s" % ", ".join(SkinLoader.list_skins()))
		return
	print("  OK      importata in %d frame" % frames)
	await _photo_if_requested("importa")

	# Scelta dalla scheda Skin delle Impostazioni (lo stesso pulsante che preme l'utente).
	SettingsScreen.initial_tab = SettingsScreen.TAB_SKIN
	Router.goto(Router.SETTINGS)
	var set_screen: Node = await _wait_scene(Router.SETTINGS)
	var button: Button = _find_button(set_screen, SKIN_NAME)
	if button == null:
		_fail("la skin importata non compare nella scheda Skin")
		return
	button.pressed.emit()
	await get_tree().process_frame
	if Settings.skin_name != SKIN_NAME or Game.skin == null or Game.skin.pages.is_empty():
		_fail("skin non attiva dopo la scelta (skin_name='%s')" % Settings.skin_name)
		return
	print("  OK      scelta nelle Impostazioni (%d pagine atlas)" % Game.skin.pages.size())
	await _photo_if_requested("impostazioni")
	for path in [MANIA, TAIKO]:
		await _play(path)


func _play(path: String) -> void:
	Game.select(Library.build_info(path))
	Game.play_settings = Settings.make_play_settings(path)
	Game.play_settings.mods.append(ModId.Id.AUTOPLAY)
	Router.goto(Router.GAMEPLAY)
	var gp: Node = await _wait_scene(Router.GAMEPLAY)
	if gp == null:
		_fail("la partita non parte: " + path.get_file())
		return
	var field: Node = gp.get("_taiko") if gp.get("_taiko") != null else gp.get("_mania")
	# qualche secondo di partita vera (orologio audio), poi la foto
	var clock: SongClock = gp.get("_clock")
	var end_usec: int = Time.get_ticks_usec() + 15_000_000
	while clock.time_ms() < 6000.0 and Time.get_ticks_usec() < end_usec:
		await get_tree().process_frame
	if field == null or not bool(field.get("_skinned")):
		_fail("il campo di gioco non usa la skin importata: " + path.get_file())
	else:
		print("  OK      partita con la skin: ", path.get_file())
	await _photo_if_requested(path.get_file().get_basename())
	gp.call("_quit")
	await get_tree().process_frame


func _quit_during_import() -> void:
	var osk: String = _make_osk("qa_skin_uscita.osk")
	Router.goto(Router.IMPORT)
	var imp: ImportScreen = await _wait_scene(Router.IMPORT) as ImportScreen
	if imp == null:
		_fail("schermata Importa non aperta")
		return
	get_window().files_dropped.emit(PackedStringArray([ProjectSettings.globalize_path(osk)]))
	await get_tree().process_frame
	print("  importazione avviata (in corso: %s), chiudo il gioco" % imp._busy)
	# Come la X della finestra: il Router riceve NOTIFICATION_WM_CLOSE_REQUEST.
	get_tree().root.propagate_notification(NOTIFICATION_WM_CLOSE_REQUEST)
	await get_tree().process_frame
	get_tree().quit(0)


func _play_from_cache() -> void:
	if not SKIN_NAME in SkinLoader.list_skins():
		_fail("manca la skin: lancia prima --qa-fase=importa")
		return
	Settings.skin_name = SKIN_NAME
	Game.skin = SkinLoader.load_by_name(SKIN_NAME)
	if not bool(SkinLoader.last_stats.get("from_cache", false)):
		_fail("la skin non viene dalla cache su disco (%s)" % SkinLoader.last_stats)
	else:
		print("  OK      skin aperta dalla cache: ", SkinLoader.last_stats)
	await _play(MANIA)


func _photo_if_requested(tag: String) -> void:
	if not _args.has("qa-foto") or DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	var base: String = str(_args["qa-foto"]).get_basename()
	var out: String = "%s_%s.png" % [base, tag]
	get_viewport().get_texture().get_image().save_png(out)
	print("  foto ", out)


static func _find_button(root: Node, text: String) -> Button:
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is Button and (n as Button).text.contains(text):
			return n as Button
		for c in n.get_children():
			stack.append(c)
	return null


func _wait_scene(path: String) -> Node:
	for i in 600:
		var cur: Node = get_tree().current_scene
		if cur != null and cur.scene_file_path == path and cur.is_node_ready():
			for k in 3:
				await get_tree().process_frame
			return get_tree().current_scene if get_tree().current_scene == cur else null
		await get_tree().process_frame
	return null
