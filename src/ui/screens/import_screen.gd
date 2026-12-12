## Importazione di mappe (.osz) e skin (.osk).
## PC: selettore di file del sistema + trascinamento dei file sulla finestra.
## Android/iOS: spiega dove mettere i file e scansiona le cartelle di importazione
## (Download se accessibile, altrimenti user://import/). Su tutte le piattaforme c'è anche
## "Riscansiona libreria".
class_name ImportScreen
extends UiScreen

const IMPORT_DIR := "user://import"
## Script della libreria (autoload "Library"): qui serve solo una funzione statica, chiamata
## dal thread di estrazione (le funzioni statiche non toccano lo stato dell'autoload).
const LibraryScript := preload("res://src/runtime/beatmap_library.gd")
## Modalità foto: skin di prova costruite al volo e installate in una cartella a parte.
const DEMO_SKIN_SOURCE := "res://tests/data/skins/skin_prova"
const DEMO_DIR := "user://import_demo"

var _log: VBoxContainer
var _folder_list: VBoxContainer
var _scan_button: Button
var _busy: bool = false
var _dialog: FileDialog

# --- coda di importazione (vedi _import_files)
var _queue: PackedStringArray = []
var _queue_index: int = 0
var _maps_found: int = 0
var _skins_added: int = 0
var _current_fraction: float = 0.0
var _current_phase: String = ""
var _skin_job: SkinJob = null
## Cartella di destinazione delle skin (user://skins; in modalità foto una cartella di prova).
var _skins_root: String = SkinLoader.SKINS_ROOT
## Estrazione .osz sul WorkerThreadPool: id del task (-1 = nessuno) e risultato protetto da mutex.
var _osz_task: int = -1
var _osz_path: String = ""
var _osz_mutex := Mutex.new()
var _osz_result: String = ""
var _osz_count: int = 0
var _osz_error: String = ""
var _progress_box: VBoxContainer
var _progress_label: Label
var _progress_bar: ProgressBar


func _build() -> void:
	DirAccess.make_dir_recursive_absolute(IMPORT_DIR)
	var head := Ui.hbox(12)
	body.add_child(head)
	var back := Ui.button("‹", func() -> void: handle_back(), "GhostButton")
	back.custom_minimum_size = Vector2(UiTheme.BUTTON_HEIGHT, UiTheme.BUTTON_HEIGHT)
	back.add_theme_font_size_override("font_size", 30)
	head.add_child(back)
	head.add_child(Ui.label("Importa mappe e skin", "HeaderLabel"))

	var row := Ui.hbox(int(UiTheme.GAP) + 4)
	Ui.expand(row, true, true)
	body.add_child(row)

	# Sinistra: come importare.
	var left := Ui.card("CardPanel")
	Ui.expand(left, true, true)
	row.add_child(left)
	var lcol := Ui.vbox(12)
	left.add_child(lcol)
	if _is_mobile():
		_build_mobile_help(lcol)
	else:
		_build_pc(lcol)
	_build_folder_section(lcol)

	# Destra: esito delle importazioni.
	var right := Ui.card("CardPanel")
	Ui.expand(right, true, true, 0.9)
	row.add_child(right)
	var rcol := Ui.vbox(8)
	right.add_child(rcol)
	rcol.add_child(Ui.label("Attività", "HeaderLabel"))
	# Avanzamento della coda: visibile solo durante un'importazione.
	_progress_box = Ui.vbox(6)
	_progress_box.visible = false
	rcol.add_child(_progress_box)
	_progress_label = Ui.label("", "SmallLabel")
	_progress_label.clip_text = true
	_progress_box.add_child(_progress_label)
	_progress_bar = ProgressBar.new()
	_progress_bar.min_value = 0.0
	_progress_bar.max_value = 1.0
	_progress_bar.step = 0.001
	_progress_bar.custom_minimum_size.y = 22
	_progress_box.add_child(_progress_bar)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	Ui.expand(scroll, true, true)
	rcol.add_child(scroll)
	_log = Ui.vbox(6)
	Ui.expand(_log)
	scroll.add_child(_log)
	_log_line("Libreria: %d mappe." % Library.get_all().size(), Palette.TEXT_MUTED)

	# Trascinamento dei file sulla finestra (PC). Collegato a un metodo: lo scolleghiamo in uscita.
	get_window().files_dropped.connect(_on_files_dropped)
	Library.scan_progress.connect(_on_scan_progress)
	Library.scan_finished.connect(_on_scan_finished)
	if Library.get_all().is_empty() and not Library.is_scanning():
		_rescan()


func _is_mobile() -> bool:
	return OS.has_feature("mobile") or OS.get_name() in ["Android", "iOS"]


func _build_pc(col: VBoxContainer) -> void:
	var drop := PanelContainer.new()
	drop.add_theme_stylebox_override("panel", UiTheme.box(Color(Palette.ACCENT_MANIA, 0.06), Palette.ACCENT_MANIA, 2, 16, 20, 26))
	drop.custom_minimum_size.y = 150
	col.add_child(drop)
	var dcol := Ui.vbox(6)
	dcol.alignment = BoxContainer.ALIGNMENT_CENTER
	drop.add_child(dcol)
	dcol.add_child(Ui.label("Trascina qui .osz, .osk, pack .zip (.sm/.ssc) o cartelle", "HeaderLabel", HORIZONTAL_ALIGNMENT_CENTER))
	dcol.add_child(Ui.label("oppure sceglili dal computer", "MutedLabel", HORIZONTAL_ALIGNMENT_CENTER))
	var buttons := Ui.hbox(10)
	col.add_child(buttons)
	var maps := Ui.button("Scegli mappe (.osz)", func() -> void: _open_dialog("*.osz, *.zip ; Mappe e pack .sm/.ssc"), "AccentButton", 64)
	Ui.expand(maps)
	buttons.add_child(maps)
	var skins := Ui.button("Scegli skin (.osk)", func() -> void: _open_dialog("*.osk ; Skin"), "", 64)
	Ui.expand(skins)
	buttons.add_child(skins)


func _build_mobile_help(col: VBoxContainer) -> void:
	var l := Ui.label("Come importare sul telefono", "HeaderLabel")
	col.add_child(l)
	var t := Ui.label("1. Scarica i pacchetti .osz (mappe) o .osk (skin) dal browser: finiscono nella cartella Download.\n2. Oppure copiali via USB nella cartella di importazione del gioco indicata qui sotto.\n3. Tocca \"Importa tutti\".", "")
	t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(t)


## Cartelle osservate: Download (se accessibile) e user://import/.
func _import_dirs() -> Array[String]:
	var dirs: Array[String] = []
	if _is_mobile():
		var dl: String = OS.get_system_dir(OS.SYSTEM_DIR_DOWNLOADS)
		if dl != "" and DirAccess.dir_exists_absolute(dl):
			dirs.append(dl)
	dirs.append(IMPORT_DIR)
	return dirs


func _build_folder_section(col: VBoxContainer) -> void:
	col.add_child(Ui.label("Cartelle di importazione", "SmallLabel"))
	for d in _import_dirs():
		var p := Ui.label(ProjectSettings.globalize_path(d), "MonoLabel")
		p.add_theme_font_size_override("font_size", 13)
		p.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
		col.add_child(p)
	_folder_list = Ui.vbox(4)
	col.add_child(_folder_list)
	var buttons := Ui.hbox(10)
	col.add_child(buttons)
	var all := Ui.button("Importa tutti", _import_from_folders)
	Ui.expand(all)
	buttons.add_child(all)
	if not _is_mobile():
		var open := Ui.button("Apri cartella", func() -> void: OS.shell_open(ProjectSettings.globalize_path(IMPORT_DIR)))
		Ui.expand(open)
		buttons.add_child(open)
	_scan_button = Ui.button("Riscansiona libreria", _rescan)
	Ui.expand(_scan_button)
	buttons.add_child(_scan_button)
	_refresh_folder_list()


func _pending_files() -> PackedStringArray:
	var out: PackedStringArray = []
	for d in _import_dirs():
		if not DirAccess.dir_exists_absolute(d):
			continue
		for f in DirAccess.get_files_at(d):
			var ext: String = f.get_extension().to_lower()
			if ext in ["osz", "osk", "zip"]:
				out.append(d.path_join(f))
	return out


func _refresh_folder_list() -> void:
	for c in _folder_list.get_children():
		c.queue_free()
	var files: PackedStringArray = _pending_files()
	var txt: String = "Nessun file .osz/.osk in attesa." if files.is_empty() else "%d file pronti da importare." % files.size()
	_folder_list.add_child(Ui.label(txt, "MutedLabel"))


# ------------------------------------------------------------------ importazione

func _open_dialog(filter: String) -> void:
	if _dialog != null:
		_dialog.queue_free()
	_dialog = FileDialog.new()
	_dialog.access = FileDialog.ACCESS_FILESYSTEM
	_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILES
	_dialog.use_native_dialog = true
	_dialog.filters = PackedStringArray([filter])
	_dialog.title = "Scegli i file da importare"
	_dialog.files_selected.connect(func(paths: PackedStringArray) -> void: _import_files(paths))
	add_child(_dialog)
	_dialog.popup_centered_ratio(0.8)


func _on_files_dropped(files: PackedStringArray) -> void:
	_import_files(files)


## Importa i file uno alla volta SENZA bloccare l'interfaccia:
## - skin (.osk): SkinLoader.import_osk_async, che estrae e compila su un thread e manda
##   l'avanzamento per fasi (segnale progress) e l'esito (segnale completed);
## - mappe (.osz): l'estrazione dello zip gira su un thread del WorkerThreadPool; a fine coda una
##   sola scansione incrementale in background (Library.scan_async) aggiunge le mappe nuove.
## La barra mostra l'avanzamento di tutta la coda (ImportProgress, logica testata).
func _import_files(paths: PackedStringArray) -> void:
	if _busy:
		# Coda già in corso: i file nuovi si aggiungono in fondo.
		for p in paths:
			_queue.append(p)
		_update_progress()
		return
	_queue = paths.duplicate()
	_queue_index = 0
	_maps_found = 0
	_skins_added = 0
	_busy = true
	_progress_box.visible = true
	_next_in_queue()


## Passa al prossimo file della coda (o chiude l'importazione).
func _next_in_queue() -> void:
	_current_fraction = 0.0
	_current_phase = ""
	if not is_inside_tree():
		return
	if _queue_index >= _queue.size():
		_finish_queue()
		return
	var p: String = _queue[_queue_index]
	var ext: String = p.get_extension().to_lower()
	_log_line("Importo " + p.get_file() + "…", Palette.TEXT_MUTED)
	_update_progress()
	if ext == "osk":
		_skin_job = SkinLoader.import_osk_async(p, _skins_root)
		_skin_job.progress.connect(_on_skin_progress)
		_skin_job.completed.connect(_on_skin_completed.bind(p))
	elif ext == "osz":
		_current_phase = "estrazione"
		_osz_path = p
		_osz_result = ""
		_osz_task = WorkerThreadPool.add_task(_extract_osz.bind(p), false, "Importazione mappa")
	elif ext in ["zip", "rar", "7z"] or DirAccess.dir_exists_absolute(p):
		# Pack di chart StepMania (.sm/.ssc): .zip o cartella già estratta. La libreria li estrae
		# su un thread e si riscansiona da sola; .rar/.7z tornano con un messaggio chiaro.
		_current_phase = "pack"
		Library.pack_import_progress.connect(_on_pack_progress)
		Library.pack_import_finished.connect(_on_pack_finished.bind(p), CONNECT_ONE_SHOT)
		Library.import_pack_async(p)
	else:
		_log_line("✗ %s: formato non supportato (servono .osz, .osk o .zip)" % p.get_file(), Palette.ACCENT_DON)
		_queue_index += 1
		_next_in_queue.call_deferred()


## Gira su un thread: solo estrazione (OszImporter è logica senza nodi). Nessun segnale qui.
func _extract_osz(path: String) -> void:
	var folder: String = OszImporter.import_osz(path)
	var count: int = 0
	if folder != "":
		var files: PackedStringArray = []
		LibraryScript.collect_osu_files(folder, files)
		count = files.size()
	_osz_mutex.lock()
	_osz_result = folder
	_osz_count = count
	_osz_error = OszImporter.last_error
	_osz_mutex.unlock()


func _process(_delta: float) -> void:
	if _osz_task < 0 or not WorkerThreadPool.is_task_completed(_osz_task):
		return
	WorkerThreadPool.wait_for_task_completion(_osz_task)
	_osz_task = -1
	_osz_mutex.lock()
	var folder: String = _osz_result
	var count: int = _osz_count
	var err: String = _osz_error
	_osz_mutex.unlock()
	if folder != "" and count > 0:
		_maps_found += count
		_log_line("✓ %s: %d mappe estratte" % [_osz_path.get_file(), count], Palette.ACCENT_MANIA)
	else:
		_log_line("✗ %s: nessuna mappa trovata (%s)" % [_osz_path.get_file(), err], Palette.ACCENT_DON)
	_queue_index += 1
	_next_in_queue()


func _on_pack_progress(done: int, total: int) -> void:
	_current_fraction = float(done) / float(maxi(1, total))
	_update_progress()


func _on_pack_finished(result: Dictionary, path: String) -> void:
	if Library.pack_import_progress.is_connected(_on_pack_progress):
		Library.pack_import_progress.disconnect(_on_pack_progress)
	if bool(result.get("ok", false)):
		_maps_found += int(result.get("songs", 0))
		_log_line("✓ %s: %d brani importati" % [path.get_file(), int(result.get("songs", 0))], Palette.ACCENT_KAT)
		for w in result.get("warnings", []):
			_log_line("  ! " + str(w), Palette.TEXT_MUTED)
	else:
		_log_line("✗ %s: %s" % [path.get_file(), str(result.get("error", "errore"))], Palette.ACCENT_DON)
	_queue_index += 1
	_next_in_queue.call_deferred()


func _on_skin_progress(done: int, total: int, phase: String) -> void:
	_current_phase = phase
	_current_fraction = ImportProgress.skin_fraction(phase, done, total)
	_update_progress()


func _on_skin_completed(skin_name: String, ok: bool, path: String) -> void:
	if not is_inside_tree():
		return
	if ok:
		_skins_added += 1
		_log_line("✓ Skin \"%s\" installata" % skin_name, Palette.ACCENT_MANIA)
	else:
		var why: String = _skin_job.error if _skin_job != null else ""
		_log_line("✗ %s: skin non valida (%s)" % [path.get_file(), why], Palette.ACCENT_DON)
	_skin_job = null
	_queue_index += 1
	_next_in_queue()


func _finish_queue() -> void:
	_busy = false
	_progress_bar.value = 1.0
	_progress_label.text = "Importazione completata"
	if _maps_found > 0:
		# Le mappe estratte entrano in libreria con una scansione incrementale in background.
		_rescan()
	if _maps_found + _skins_added > 0:
		UiToast.show_on(self, "Importate %d mappe e %d skin" % [_maps_found, _skins_added])
	_refresh_folder_list()
	var hide_timer: SceneTreeTimer = get_tree().create_timer(1.5)
	hide_timer.timeout.connect(func() -> void:
		if not _busy and is_instance_valid(_progress_box):
			_progress_box.visible = false)


func _update_progress() -> void:
	var n: int = _queue.size()
	_progress_bar.value = ImportProgress.overall(_queue_index, n, _current_fraction)
	var name: String = _queue[_queue_index].get_file() if _queue_index < n else ""
	var phase: String = (" · " + ImportProgress.phase_label(_current_phase)) if _current_phase != "" else ""
	_progress_label.text = "File %d di %d: %s%s" % [mini(_queue_index + 1, n), n, name, phase]

func _import_from_folders() -> void:
	var files: PackedStringArray = _pending_files()
	if files.is_empty():
		UiToast.show_on(self, "Nessun file da importare nelle cartelle", Palette.ACCENT_GOLD)
		return
	_import_files(files)


func _rescan() -> void:
	if Library.is_scanning():
		return
	_log_line("Scansione della libreria…", Palette.TEXT_MUTED)
	_scan_button.disabled = true
	Library.scan_async()


func _on_scan_progress(done: int, total: int) -> void:
	_scan_button.text = "Scansione %d/%d" % [done, total]


func _on_scan_finished(count: int) -> void:
	_scan_button.disabled = false
	_scan_button.text = "Riscansiona libreria"
	_log_line("✓ Libreria aggiornata: %d mappe" % count, Palette.ACCENT_MANIA)


func _log_line(text: String, color: Color) -> void:
	var l := Ui.label(text)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_color_override("font_color", color)
	_log.add_child(l)
	_log.move_child(l, 0)  # le righe più recenti in alto


func _exit_tree() -> void:
	# Un'estrazione .osz ancora in corso va attesa: il task usa questo nodo.
	if _osz_task >= 0:
		WorkerThreadPool.wait_for_task_completion(_osz_task)
		_osz_task = -1
	# La finestra sopravvive al cambio di schermata: il segnale va scollegato a mano.
	var w: Window = get_window()
	if w != null and w.files_dropped.is_connected(_on_files_dropped):
		w.files_dropped.disconnect(_on_files_dropped)


func handle_back() -> bool:
	if _busy:
		UiToast.show_on(self, "Attendi la fine dell'importazione", Palette.ACCENT_GOLD)
		return true
	Router.back()
	return true


## Foto di verifica (--azione=import): crea qualche .osk di prova dalla skin dei test e li
## importa in user://import_demo/skins, così si vede la barra di avanzamento in azione.
func _on_before_photo() -> void:
	if str(user_args().get("azione", "")) != "import":
		return
	_skins_root = DEMO_DIR.path_join("skins")
	var paths: PackedStringArray = []
	for i in 4:
		var osk: String = DEMO_DIR.path_join("skin_prova_%d.osk" % (i + 1))
		if _make_demo_osk(osk):
			paths.append(osk)
	_import_files(paths)


static func _make_demo_osk(dest: String) -> bool:
	DirAccess.make_dir_recursive_absolute(dest.get_base_dir())
	var zip := ZIPPacker.new()
	if zip.open(ProjectSettings.globalize_path(dest)) != OK:
		return false
	_zip_dir(zip, DEMO_SKIN_SOURCE, "")
	zip.close()
	return true


static func _zip_dir(zip: ZIPPacker, dir: String, prefix: String) -> void:
	for f in DirAccess.get_files_at(dir):
		if f.ends_with(".import") or f.ends_with(".uid"):
			continue
		var data: PackedByteArray = FileAccess.get_file_as_bytes(dir.path_join(f))
		zip.start_file(prefix + f)
		zip.write_file(data)
		zip.close_file()
	for d in DirAccess.get_directories_at(dir):
		_zip_dir(zip, dir.path_join(d), prefix + d + "/")
