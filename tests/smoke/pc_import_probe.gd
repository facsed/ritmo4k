## «Importa dal PC» dall'inizio alla fine: elenco, clic, conferma, coda, libreria e nuovi tentativi.
## Vuole un profilo isolato con "pc-import" nel percorso (HOME su Unix, APPDATA su Windows).
## Con "-- --set=5000" misura anche una libreria grande.
extends Node

const SRC := "user://sorgente"
const MAP := "res://songs/prova_120bpm/prova_120bpm_facile.osu"
const PACK_MAP := "res://songs/ritmo_stepmania_120/ritmo_stepmania_120.ssc"
var errors: int = 0


## Come la schermata vera, ma sul telefono.
class PhoneImport extends ImportScreen:
	func _is_mobile() -> bool:
		return true


func check(ok: bool, label: String) -> void:
	print("  ", "OK   " if ok else "NO   ", label)
	if not ok:
		errors += 1


func write(path: String, text: String) -> void:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(text)
	f.close()


func make_set(root: String, dir: String, with_audio: bool = true) -> void:
	var map: String = FileAccess.get_file_as_string(MAP)
	write(root.path_join(dir).path_join("m.osu"), map)
	if with_audio:
		write(root.path_join(dir).path_join("prova_120bpm.wav"), "finto")


func make_pack(root: String, pack: String, songs: int) -> void:
	for i in songs:
		write(root.path_join("%s/Brano %d/m.ssc" % [pack, i]), FileAccess.get_file_as_string(PACK_MAP))


func wait_queue() -> void:
	for i in 6000:
		if not Imports.busy:
			return
		await get_tree().process_frame
	check(false, "coda finita in tempo")


func open_screen(osu: String, sm: String) -> PcImportScreen:
	Settings.pc_osu_folder = osu
	Settings.pc_sm_folder = sm
	var s := (load("res://src/ui/screens/pc_import_screen.tscn") as PackedScene).instantiate() as PcImportScreen
	add_child(s)
	Settings.pc_osu_folder = ""
	Settings.pc_sm_folder = ""
	return s


func wait_list(s: PcImportScreen) -> void:
	for i in 6000:
		if s._jobs.is_empty():
			return
		await get_tree().process_frame
	check(false, "elenco pronto in tempo")


func click(s: PcImportScreen, item: TreeItem, shift: bool = false) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.shift_pressed = shift
	var rect: Rect2 = s._tree.get_item_area_rect(item, 1)
	e.position = s._tree.get_global_position() + rect.get_center() - s._tree.get_scroll() + Vector2(0, header_height(s))
	for down in [true, false]:
		e.pressed = down
		get_viewport().push_input(e.duplicate() as InputEvent, true)
	await get_tree().process_frame


## get_item_area_rect non conta la riga dei titoli: si misura cercando la prima voce.
func header_height(s: PcImportScreen) -> float:
	for y in 120:
		if s._tree.get_item_at_position(Vector2(60, y)) != null:
			return y - s._tree.get_item_area_rect(s._sections.values()[0], 0).position.y
	return 0.0


func states(s: PcImportScreen) -> Array:
	return range(s.selection.items.size()).map(func(i: int) -> bool: return s.selection.is_on(i))


func _ready() -> void:
	if not OS.get_user_data_dir().replace("\\", "/").contains("/pc-import/"):
		push_error("Serve un profilo isolato con pc-import nel percorso")
		get_tree().quit(2)
		return
	# Dopo la conferma il Router cambia scena: la prova non deve essere quella che sostituisce.
	get_tree().current_scene = null
	var big: int = int(UiScreen.user_args().get("set", "0"))
	Library.scan_now()
	if big > 0:
		await bench(big)
	else:
		await flow()
	print("=== importa dal PC: %d problemi ===" % errors)
	get_tree().quit(1 if errors > 0 else 0)


func flow() -> void:
	var osu: String = SRC + "/osu"
	var sm: String = SRC + "/sm"
	for i in 10:
		make_set(osu, "%d Set" % i, i != 4)
	make_pack(sm, "Pack A", 2)
	make_pack(sm, "Pack B", 1)
	var base: int = Library.get_all().size()

	var s: PcImportScreen = open_screen(osu, sm)
	await wait_list(s)
	await get_tree().process_frame
	check(s.selection.items.size() == 12 and s.selection.chosen().size() == 11, "12 voci, scelte tutte tranne quella senza audio")
	await click(s, s._rows[1])
	check(not s.selection.is_on(1), "il clic toglie la scelta")
	await click(s, s._rows[1])
	check(s.selection.is_on(1), "il secondo clic la rimette")
	await click(s, s._rows[5])
	await click(s, s._rows[8], true)
	check(states(s).slice(3, 10) == [true, false, false, false, false, false, true], "Maiusc: intervallo 5-8")
	await click(s, s._sections["sm"])
	check(s.selection.chosen("sm").is_empty(), "la sezione toglie i pack")
	s._on_search("9 set")
	check(not s._rows[0].visible and s._rows[9].visible and not s._sections["sm"].visible, "filtro")
	s._on_search("")
	s._choose(s.selection.set_visible.bind(false))
	check(s._confirm.disabled, "senza scelte non si conferma")
	s._choose(s.selection.only_new)
	check(not s._confirm.disabled and s.selection.chosen().size() == 11, "solo nuovi")
	s._choose(s.selection.set_visible.bind(true))
	s._on_confirm()
	s.free()
	await wait_queue()
	check(Imports.errors == 1 and Imports.failed.size() == 1 and Imports.failed[0].ends_with("4 Set"), "un set guasto, segnalato")
	check(Library.get_all().size() == base + 12, "9 mappe e 3 brani in libreria")

	Imports.retry()
	await wait_queue()
	check(Imports.errors == 1 and Imports.failed.size() == 1 and Imports.maps == 0, "nuovo tentativo solo sul set fallito")
	write(osu.path_join("4 Set/prova_120bpm.wav"), "finto")
	Imports.retry()
	await wait_queue()
	check(Imports.errors == 0 and Library.get_all().size() == base + 13, "set riparato e importato al nuovo tentativo")
	write(osu.path_join("10 Set/prova_120bpm.wav"), "finto")
	write(osu.path_join("10 Set/m.osu"), FileAccess.get_file_as_string(MAP))

	s = open_screen(osu, sm)
	await wait_list(s)
	var present: int = s.selection.items.filter(func(e: Dictionary) -> bool: return not ImportSelection.is_new(e)).size()
	check(present == 12 and s.selection.chosen().size() == 1, "12 già presenti, scelto solo il set nuovo")
	s._on_confirm()
	s.free()
	await wait_queue()
	check(Imports.errors == 0 and Library.get_all().size() == base + 14, "importato solo il nuovo, nessun doppione")

	# Cartelle trascinate: set singolo, Songs intera, formati misti, cartella senza mappe.
	make_set(SRC + "/drop", "Singolo")
	for i in 3:
		make_set(SRC + "/misto", "Misto %d" % i)
	make_pack(SRC + "/misto", "Pack M", 1)
	write(SRC + "/vuota/leggimi.txt", "niente")
	Imports.submit(PackedStringArray([SRC + "/drop/Singolo", SRC + "/misto", SRC + "/vuota"]))
	await wait_queue()
	check(Library.get_all().size() == base + 19, "trascinati: 1 set, 3 set e 1 pack")
	check(Imports.errors == 1 and Imports.failed == PackedStringArray([SRC + "/vuota"]), "cartella senza mappe segnalata")

	# Arresto: finisce il set in corso, i successivi non partono.
	for i in 300:
		make_set(SRC + "/tanti", "Tanti %d" % i)
	Imports.submit_osu_sets(OsuFolderImporter.find_sets(SRC + "/tanti"))
	await get_tree().process_frame
	Imports.cancel()
	await wait_queue()
	var copied: int = DirAccess.get_directories_at("user://songs").size() - (11 + 2 + 1 + 3 + 1)
	check(copied < 300 and Library.get_all().size() == base + 19 + copied, "arresto dopo %d set su 300, tutti in libreria" % copied)

	var pc := (load("res://src/ui/screens/import_screen.tscn") as PackedScene).instantiate() as ImportScreen
	add_child(pc)
	check(pc._from_pc != null, "comando presente su PC")
	pc.free()
	var phone := PhoneImport.new()
	add_child(phone)
	check(phone._from_pc == null, "comando assente sul telefono")
	phone.free()
	Settings.load_settings()
	check(Settings.pc_osu_folder == "", "le cartelle automatiche non si salvano")
	Settings.set_value("pc_osu_folder", osu)
	Settings.pc_osu_folder = ""
	Settings.load_settings()
	check(Settings.pc_osu_folder == osu, "la cartella scelta si ricarica")

	# Uscita durante la lettura: nessun lavoro resta appeso.
	s = open_screen(SRC + "/tanti", sm)
	var t0: int = Time.get_ticks_msec()
	s.free()
	check(Time.get_ticks_msec() - t0 < 500, "uscita immediata durante la lettura")


func bench(n: int) -> void:
	var root: String = SRC + "/grande"
	var t0: int = Time.get_ticks_msec()
	for i in n:
		make_set(root, "%d Artista - Titolo %d" % [i, i])
	print("  preparati %d set in %d ms" % [n, Time.get_ticks_msec() - t0])
	var base: int = Library.get_all().size()
	t0 = Time.get_ticks_msec()
	var s: PcImportScreen = open_screen(root, SRC + "/niente")
	var worst: int = await frames_until(func() -> bool: return s._jobs.is_empty())
	print("  elenco: %d ms, fotogramma peggiore %d ms" % [Time.get_ticks_msec() - t0, worst])
	t0 = Time.get_ticks_usec()
	s._toggle(s._rows[0], false)
	print("  una scelta: %.1f ms" % ((Time.get_ticks_usec() - t0) / 1000.0))
	t0 = Time.get_ticks_usec()
	s._on_search("titolo 49")
	print("  una ricerca: %.1f ms" % ((Time.get_ticks_usec() - t0) / 1000.0))
	s._on_search("")
	s._choose(s.selection.only_new)
	t0 = Time.get_ticks_msec()
	s._on_confirm()
	s.free()
	worst = await frames_until(func() -> bool: return Imports._scan or not Imports.busy)
	print("  copia: %d ms, fotogramma peggiore %d ms" % [Time.get_ticks_msec() - t0, worst])
	t0 = Time.get_ticks_msec()
	worst = await frames_until(func() -> bool: return not Imports.busy)
	print("  indice: %d ms, fotogramma peggiore %d ms" % [Time.get_ticks_msec() - t0, worst])
	check(Library.get_all().size() == base + n and Imports.errors == 0, "%d mappe in libreria" % n)


func frames_until(done: Callable) -> int:
	var worst: int = 0
	var start: int = Time.get_ticks_msec()
	var last: int = start
	while not done.call():
		await get_tree().process_frame
		var now: int = Time.get_ticks_msec()
		worst = maxi(worst, now - last)
		last = now
		if now - start > 90000:
			check(false, "tempo scaduto")
			break
	return worst
