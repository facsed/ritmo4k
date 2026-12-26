## Godot 4.8, APPDATA di prova in astra-a3. Nessun file nella libreria personale.
extends Node

const Catalog := preload("res://src/ui/logic/song_catalog.gd")
var failures := 0


func check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		push_error(label)


## Aspetta una condizione invece di un tempo fisso: la decodifica delle copertine gira su un
## thread e su un PC carico 0,2 s non bastavano. Il limite evita un blocco se non arriva mai.
func _until(condition: Callable, limit_ms: int = 5000) -> void:
	var end := Time.get_ticks_msec() + limit_ms
	while not condition.call() and Time.get_ticks_msec() < end:
		await get_tree().process_frame


func _ready() -> void:
	if not OS.get_user_data_dir().replace("\\", "/").contains("/astra-a3/"):
		get_tree().quit(2)
		return
	var root := "user://songs/Luna"
	var sample := "res://songs/ritmo_stepmania_120/ritmo_stepmania_120"
	var source := FileAccess.get_file_as_string(sample + ".ssc")
	var notes := source.substr(source.find("#NOTEDATA:"))
	for title in ["A · Alba", "B · Brezza", "C · Corrente", "D · Distanze", "E · Eclissi"]:
		var folder := root.path_join(title.left(1))
		DirAccess.make_dir_recursive_absolute(folder)
		var file := FileAccess.open(folder.path_join("map.ssc"), FileAccess.WRITE)
		file.store_string(source.replace("Ritmo StepMania 120", title) + "\n" + notes.replace("Medium","Hard").replace("#METER:4;", "#METER:8;"))
		file.close()
		DirAccess.copy_absolute(sample + ".wav", folder.path_join("ritmo_stepmania_120.wav"))
	Library.scan_now()
	var screen := preload("res://src/ui/screens/song_select.tscn").instantiate() as SongSelectScreen
	add_child(screen)
	for i in 12:
		await get_tree().process_frame
	var index := screen._all.pack_names.find("Luna")
	check(index > 0, "Pack assente")
	screen._choose_pack(index)
	var list := screen._list
	check(screen._art.count() == 5 and list._geometry.row_count() == 5, "Proiezione iniziale")
	screen._seek_chart(1)
	var b := screen._current
	screen._difficulty.item_selected.emit(screen._variants.size())
	await get_tree().process_frame
	check(list.visible, "Menu brani")
	screen._prepare_icons()
	check(screen._icon_rows.is_empty(), "Etterna senza icone nelle difficoltà")
	list._tap(Vector2(32, 100))
	check(screen._current == b and list._geometry.row_count() == 7, "Apertura")
	list._tap(Vector2(160, 226))
	var b2 := screen._current
	check(b2 != b and b2.audio_path == b.audio_path, "Selezione B2")
	screen._step_song(1)
	check(screen._current != b2, "C")
	screen._step_song(-1)
	check(screen._current == b2, "Memoria B2")
	await get_tree().create_timer(0.35).timeout
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(OS.get_environment("APPDATA").path_join("a3.png"))
	screen.handle_back()
	check(list.visible and list._geometry.row_count() == 5 and screen._current == b2, "Indietro chiude il gruppo")
	screen.handle_back()
	check(not list.visible, "Chiusura lista")
	screen._choose_chart(2)
	screen._seek_chart(1)
	check(screen._current == b2, "Memoria barra")
	await _browse(screen)
	screen._choose_pack(0)
	screen._list.select_path("res://songs/prova_120bpm/prova_120bpm_facile.osu", true)
	check(screen._variants.size() == 2 and screen._difficulty.item_count == 2, "osu!")
	screen._page(2)
	var count := list._geometry.row_count()
	check(list.toggle_current() and list._geometry.row_count() == count + 2, "Espansione osu!")
	var selected := screen._variants[1]
	list.select_path(selected.osu_path, true)
	check(list.close_group() and list._geometry.row_count() == count and screen._current == selected, "Chiusura osu!")
	screen._page(0)
	for i in 2:
		var photo := Image.create_empty(80, 60, false, Image.FORMAT_RGBA8)
		photo.fill(Color.RED if i == 0 else Color.BLUE)
		screen._variants[i].background_path = "user://variant%d.png" % i
		photo.save_png(screen._variants[i].background_path)
	screen._difficulty.show_popup()
	for i in 100:
		await get_tree().process_frame
		if screen._icons.active == null:
			break
	var popup := screen._difficulty.get_popup()
	for i in 2:
		var icon := popup.get_item_icon(i)
		check(icon != null and icon.get_image().get_pixel(0,0) == (Color.RED if i == 0 else Color.BLUE), "Icona variante %d" % i)
	popup.hide()
	screen.queue_free()
	await get_tree().process_frame
	var data := preload("res://tests/unit/ui/test_song_catalog.gd").new()._fixture(20000)
	var layout := Catalog.new(data).build_layout("", -1, "title")
	var times := PackedInt64Array()
	for i in 20:
		var key := SongListLogic.set_key(layout.slots[i])
		var start := Time.get_ticks_usec()
		var result := layout.project({key: true})
		times.append(Time.get_ticks_usec() - start)
		check(result.row_count() == 10002, "20k")
	times.sort()
	await _covers(layout.slots)
	print("A3 20k project us p50=", times[9], " p95=", times[18], " failures=", failures)
	get_tree().quit(1 if failures else 0)


func _covers(slots: Array[BeatmapInfo]) -> void:
	var strip := preload("res://src/ui/widgets/library_strip.gd").new()
	strip.artwork = true
	strip.charts = slots
	strip.size = Vector2(720, 370)
	add_child(strip)
	var img := Image.create_empty(640, 360, false, Image.FORMAT_RGBA8)
	for i in 32:
		img.fill(Color.from_hsv(float(i) / 32.0, 0.75, 0.9))
		slots[i].background_path = "user://art%d.png" % i
		check(img.save_png(slots[i].background_path) == OK, "Fixture artwork")
	strip.select(6)
	for frame in 300:
		await get_tree().process_frame
		if not strip.is_processing():
			break
	check(strip._detail.get_value(slots[6].background_path) != null, "Dettaglio centrale")
	for i in range(1, 12):
		check(strip._detail.get_value(slots[i].background_path) != null, "Precaricamento ±5")
	var hits := 0
	for i in range(7, 27):
		strip.browse(i, slots[i], true)
		if strip._detail.get_value(slots[i].background_path) != null:
			hits += 1
		await get_tree().process_frame
		await get_tree().process_frame
	strip.browse(1, slots[1], true)
	for frame in 300:
		await get_tree().process_frame
		if not strip.is_processing():
			break
	check(strip._detail.get_value(slots[1].background_path) != null, "Inversione durante caricamento")
	check(strip._cache.bytes_used <= strip._cache.max_bytes and strip._detail.bytes_used <= strip._detail.max_bytes, "Budget texture")
	print("Cover immediate ", hits, "/20 · byte ", strip._cache.bytes_used + strip._detail.bytes_used)
	strip.queue_free()


func _pointer(pos: Vector2, down: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = down
	event.position = pos
	event.global_position = pos
	get_viewport().push_input(event, true)


func _browse(screen: SongSelectScreen) -> void:
	await get_tree().create_timer(0.35).timeout
	var initial := screen._current
	var audio := screen._loaded_audio_path
	var generation: int = screen._loader.queue.generation
	var selected := [0]
	screen._list.item_selected.connect(func(_info: BeatmapInfo) -> void: selected[0] += 1)
	var cover := Image.create_empty(640, 360, false, Image.FORMAT_RGBA8)
	cover.fill(Color.SKY_BLUE)
	check(cover.save_png("user://probe.png") == OK, "Cover sintetica")
	screen._view.slots[3].background_path = "user://probe.png"
	screen._view.slots[4].background_path = "user://assente.png"
	var rect := screen._seek.get_global_rect()
	var pos := rect.position + rect.size * Vector2(0.74, 0.5)
	_pointer(pos, true)
	check(screen._seeking and screen._current == initial, "Pressione barra")
	for i in 50:
		var slot := (i * 3) % 5
		screen._seek.value = slot
		check(screen._candidate_name.text == screen._view.slots[slot].display_title(), "Titolo durante il drag")
		check(screen._art._candidate == slot, "Copertina durante il drag")
	screen._seek.value = 3
	await _until(func() -> bool: return screen._art._detail.has("user://probe.png"))
	check(screen._art._detail.get_value("user://probe.png") != null, "Cover dopo la sosta")
	# Il candidato precedente resta utile come vicino, senza sostituire il centro.
	check(cover.save_png("user://late.png") == OK, "Cover ritardata")
	screen._view.slots[2].background_path = "user://late.png"
	screen._seek.value = 2
	screen._art._process(0.0)
	check(screen._art._queue.active != null, "Richiesta pendente")
	var bad := FileAccess.open("user://broken.png", FileAccess.WRITE)
	bad.big_endian = true
	bad.store_buffer(PackedByteArray([137,80,78,71,13,10,26,10,0,0,0,13,73,72,68,82]))
	bad.store_32(99999999)
	bad.store_32(99999999)
	bad.close()
	screen._view.slots[0].background_path = "user://broken.png"
	screen._seek.value = 0
	await _until(func() -> bool: return screen._art._detail.has("user://late.png") and screen._art._cache.has("user://broken.png"))
	check(screen._art._detail.get_value("user://late.png") != null and screen._art._candidate == 0, "Vicino precaricato senza sostituire il centro")
	check(screen._art._cache.has("user://broken.png") and screen._art._cache.get_value("user://broken.png") == null, "PNG non valido")
	screen._view.slots[3].background_path = ""
	screen._seek.value = 4
	await _until(func() -> bool: return screen._art._cache.has("user://assente.png"))
	check(screen._art._candidate_info == screen._view.slots[4] and screen._art._cache.get_value("user://assente.png") == null, "Cover mancante")
	check(screen._current == initial and screen._loaded_audio_path == audio and screen._loader.queue.generation == generation, "Anteprima invariata")
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(OS.get_environment("APPDATA").path_join("a4.png"))
	screen.handle_back()
	_pointer(pos, false)
	check(screen._current == initial and selected[0] == 0 and screen._details.visible and screen._seek.value == 1, "Annullamento")
	_pointer(pos, true)
	screen._seek.value = 2
	_pointer(pos, false)
	await get_tree().create_timer(0.35).timeout
	check(selected[0] == 1 and screen._current == screen._view.slots[2] and screen._details.visible, "Conferma unica")
	check(screen._loaded_audio_path == screen._current.audio_path, "Audio finale")
	screen._art._settle(1)
	await get_tree().create_timer(0.32).timeout
	check(screen._current == initial and selected[0] == 2 and screen._candidate_slot == -1, "Ritorno a B2")
	screen._art._move(3.0)
	check(screen._candidate_slot == 3 and screen._current == initial, "Scorrimento carosello")
	screen._cancel_browse()
	check(screen._art.cursor == 1 and screen._current == initial, "Annullamento carosello")
	print("A4 50 spostamenti, annulla, rilascio, snap. Errori cumulativi ", failures)
