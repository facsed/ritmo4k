extends Node

var errors := 0
var screen: ImportScreen
var scan_seen := false


func check(ok: bool, label: String) -> void:
	if not ok:
		push_error(label)
		errors += 1


func view() -> ImportScreen:
	var node := preload("res://src/ui/screens/import_screen.tscn").instantiate() as ImportScreen
	add_child(node)
	return node


## La scansione può finire tra due frame: la ripresa si prova nell'istante in cui comincia, e la
## schermata diventa quella attiva perché le miniature si preparano solo da Home e Importa.
func _on_scan_started() -> void:
	if scan_seen or not Imports._scan:
		return
	screen.free()
	screen = view()
	scan_seen = screen._busy
	screen.reparent(get_tree().root)
	get_tree().current_scene = screen


func wait_end() -> void:
	for i in 3000:
		if not Imports.busy:
			return
		await get_tree().process_frame
	check(false, "Timeout")


func _ready() -> void:
	if not OS.get_user_data_dir().replace("\\","/").contains("/astra-import/"):
		get_tree().quit(2)
		return
	Library.scan_now()
	var base := Library.get_all().size()
	screen = view()
	var osk := "user://demo.osk"
	var osz := "user://demo.osz"
	check(ImportScreen._make_demo_osk(osk), "Skin")
	var zip := ZIPPacker.new()
	zip.open(osz)
	zip.start_file("test.osu")
	var data := FileAccess.get_file_as_string("res://songs/prova_120bpm/prova_120bpm_facile.osu")
	zip.write_file(data.replace("[TimingPoints]", "[Events]\n0,0,\"cover.png\",0,0\n\n[TimingPoints]").to_utf8_buffer())
	zip.close_file()
	var cover := Image.create_empty(320, 320, false, Image.FORMAT_RGBA8)
	cover.fill(Color.SKY_BLUE)
	zip.start_file("cover.png")
	zip.write_file(cover.save_png_to_buffer())
	zip.close_file()
	zip.close()
	screen._import_files(PackedStringArray([osz, osz, osk]))
	screen.free()
	screen = view()
	check(screen._busy and screen._progress_box.visible, "Ripresa OSZ")
	screen._import_files(PackedStringArray(["user://bad.xyz"]))
	var skin_seen := false
	var original := get_tree().current_scene
	Library.scan_started.connect(_on_scan_started)
	for i in 3000:
		if not Imports.busy:
			break
		if not skin_seen and Imports._skin != null:
			screen.free()
			screen = view()
			skin_seen = screen._busy
		await get_tree().process_frame
	Library.scan_started.disconnect(_on_scan_started)
	check(skin_seen and scan_seen, "Ripresa skin e scansione")
	for frame in 300:
		await get_tree().process_frame
		if not Imports.is_processing():
			break
	get_tree().current_scene = original
	screen.reparent(self)
	check(not DirAccess.get_files_at("user://resonance_thumbs").is_empty(), "Miniatura su disco")
	check(Imports.maps == 1 and Imports.skins == 1 and Imports.errors == 1 and screen._retry.visible, "Conteggi")
	Imports.retry()
	await wait_end()
	check(Imports.errors == 1 and Imports.maps == 0 and Imports.skins == 0, "Solo errori")
	Imports.submit(PackedStringArray([osz, osk]))
	Imports.cancel()
	await wait_end()
	check(Imports.maps == 1 and Imports.skins == 0 and not FileAccess.file_exists(Imports.MARKER), "Annulla")
	check(Library.get_all().size() == base + 2, "Chart installate")
	var pack := "user://demo.zip"
	zip.open(pack)
	zip.start_file("Pack/Song/map.ssc")
	zip.write_file(FileAccess.get_file_as_bytes("res://songs/ritmo_stepmania_120/ritmo_stepmania_120.ssc"))
	zip.close_file()
	zip.close()
	var broken := FileAccess.open("user://broken.zip", FileAccess.WRITE)
	broken.store_line("zip corrotto")
	broken.close()
	Imports.submit(PackedStringArray([pack, "user://broken.zip"]))
	screen.free()
	screen = view()
	check(screen._busy, "Rientro Etterna")
	await wait_end()
	check(Imports.maps == 1 and Imports.errors == 1 and Imports.failed == PackedStringArray(["user://broken.zip"]), "Archivio corrotto")
	check(Library.get_all().size() == base + 3 and Library.load_cache_file(Library.cache_path).size() == base + 3, "Cache con Etterna")
	var cache := Library.cache_path
	Library.cache_path = "user://cartella_assente/cache.bin"
	Imports.submit(PackedStringArray([pack]))
	await wait_end()
	check(Imports.errors == 1 and Imports.failed.is_empty(), "Errore cache separato dagli archivi")
	Library.cache_path = cache
	check(Library.load_cache_file(cache).size() == base + 3, "Cache precedente intatta")
	print("RESUME failures=", errors)
	get_tree().quit(1 if errors else 0)
