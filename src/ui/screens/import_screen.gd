## Importazione di mappe (.osz) e skin (.osk).
## PC: selettore di file del sistema + trascinamento dei file sulla finestra.
## Android/iOS: spiega dove mettere i file e scansiona le cartelle di importazione
## (Download se accessibile, altrimenti user://import/). Su tutte le piattaforme c'è anche
## "Riscansiona libreria".
class_name ImportScreen
extends UiScreen

const IMPORT_DIR := "user://import"
## Modalità foto: skin di prova costruite al volo e installate in una cartella a parte.
const DEMO_SKIN_SOURCE := "res://tests/data/skins/skin_prova"
const DEMO_DIR := "user://import_demo"

var _log: VBoxContainer
var _folder_list: VBoxContainer
var _scan_button: Button
var _dialog: FileDialog

var _current_name: String = ""
var _retry_button: Button
var _progress_box: VBoxContainer
var _progress_label: Label
var _progress_bar: ProgressBar


func _build() -> void:
	# v0.7: la musica continua (anche arrivando dal Song Select, che la teneva in silenzio).
	MusicService.apply_intent(MusicIntent.keep(&"import"))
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

	# Il trascinamento sulla finestra lo gestisce ImportService da qualsiasi schermata.
	_connect_service()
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
	var folder := Ui.button("Importa cartella", func() -> void: _open_dialog("", true), "", 64)
	Ui.expand(folder)
	buttons.add_child(folder)


func _build_mobile_help(col: VBoxContainer) -> void:
	var l := Ui.label("Come importare sul telefono", "HeaderLabel")
	col.add_child(l)
	var t := Ui.label("1. Scarica i pacchetti .osz (mappe) o .osk (skin) dal browser: finiscono nella cartella Download.\n2. Oppure copiali via USB nella cartella di importazione del gioco indicata qui sotto.\n3. Tocca \"Importa tutti\".", "")
	t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(t)
	# Selettore di sistema (SAF su Android): si può scegliere anche più di un file.
	var pick := Ui.button("Scegli file dal telefono", func() -> void: _open_dialog("*.osz, *.osk, *.zip ; Mappe, skin e pack"), "AccentButton", 64)
	col.add_child(pick)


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
	_retry_button = Ui.button("Riprova falliti", _retry_failed)
	Ui.expand(_retry_button)
	buttons.add_child(_retry_button)
	_scan_button = Ui.button("Riscansiona libreria", _rescan)
	Ui.expand(_scan_button)
	buttons.add_child(_scan_button)
	_refresh_folder_list()
	_refresh_retry()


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
# La coda vera vive in ImportService (autoload): qui restano i pulsanti e la lista "Attività".

func _open_dialog(filter: String, folder: bool = false) -> void:
	if _dialog != null:
		_dialog.queue_free()
	_dialog = FileDialog.new()
	_dialog.access = FileDialog.ACCESS_FILESYSTEM
	_dialog.file_mode = FileDialog.FILE_MODE_OPEN_DIR if folder else FileDialog.FILE_MODE_OPEN_FILES
	# Su Android il dialogo nativo è il selettore di sistema (Storage Access Framework): restituisce
	# URI content:// che ImportService copia in locale. Nessun permesso di archiviazione richiesto.
	_dialog.use_native_dialog = true
	if not folder and filter != "":
		_dialog.filters = PackedStringArray([filter])
	_dialog.title = "Scegli la cartella da importare" if folder else "Scegli i file da importare"
	_dialog.files_selected.connect(func(paths: PackedStringArray) -> void: _import_files(paths))
	_dialog.dir_selected.connect(func(path: String) -> void: _import_files(PackedStringArray([path])))
	add_child(_dialog)
	_dialog.popup_centered_ratio(0.8)


## Passa i file al servizio globale (che deduplica, accoda e lavora in background).
func _import_files(paths: PackedStringArray) -> void:
	ImportService.enqueue_paths(paths)


func _connect_service() -> void:
	ImportService.show_toasts = false  # qui c'è già la lista "Attività"
	ImportService.batch_started.connect(_on_batch_started)
	ImportService.job_started.connect(_on_job_started)
	ImportService.job_progress.connect(_on_job_progress)
	ImportService.job_finished.connect(_on_job_finished)
	ImportService.batch_finished.connect(_on_batch_finished)
	if ImportService.is_busy():
		_progress_box.visible = true


func _disconnect_service() -> void:
	ImportService.show_toasts = true
	for pair in [
		[ImportService.batch_started, _on_batch_started],
		[ImportService.job_started, _on_job_started],
		[ImportService.job_progress, _on_job_progress],
		[ImportService.job_finished, _on_job_finished],
		[ImportService.batch_finished, _on_batch_finished],
	]:
		var sig: Signal = pair[0]
		var cb: Callable = pair[1]
		if sig.is_connected(cb):
			sig.disconnect(cb)


func _on_batch_started(_total: int) -> void:
	_progress_box.visible = true


func _on_job_started(job: ImportQueue.ImportJob) -> void:
	_current_name = job.display_name()
	_log_line("Importo " + _current_name + "…", Palette.TEXT_MUTED)


func _on_job_progress(index: int, total: int, fraction: float, phase: String) -> void:
	_progress_box.visible = true
	_progress_bar.value = ImportProgress.overall(index, total, fraction)
	var ph: String = (" · " + ImportProgress.phase_label(phase)) if phase != "" else ""
	_progress_label.text = "File %d di %d: %s%s" % [mini(index + 1, total), total, _current_name, ph]


func _on_job_finished(job: ImportQueue.ImportJob) -> void:
	var name: String = job.display_name()
	match job.status:
		ImportQueue.Status.DONE:
			_log_line("✓ %s: %s" % [name, job.message], Palette.ACCENT_MANIA)
		ImportQueue.Status.DUPLICATE:
			_log_line("= %s: già importato in questo gruppo" % name, Palette.TEXT_MUTED)
		ImportQueue.Status.SKIPPED:
			_log_line("– %s: ignorato (%s)" % [name, job.message if job.message != "" else "formato non supportato"], Palette.TEXT_MUTED)
		_:
			_log_line("✗ %s: %s" % [name, job.message], Palette.ACCENT_DON)


func _on_batch_finished(summary: ImportQueue.ImportBatchSummary) -> void:
	_progress_bar.value = 1.0
	_progress_label.text = "Importazione completata"
	_log_line(summary.text(), Palette.TEXT_PRIMARY)
	if summary.maps + summary.skins.size() > 0:
		UiToast.show_on(self, "Importate %d mappe e %d skin" % [summary.maps, summary.skins.size()])
	_refresh_folder_list()
	_refresh_retry()
	var hide_timer: SceneTreeTimer = get_tree().create_timer(1.5)
	hide_timer.timeout.connect(func() -> void:
		if not ImportService.is_busy() and is_instance_valid(_progress_box):
			_progress_box.visible = false)


func _retry_failed() -> void:
	if ImportService.retry_failed() == 0:
		UiToast.show_on(self, "Nessun file da riprovare", Palette.ACCENT_GOLD)


func _refresh_retry() -> void:
	if _retry_button != null:
		_retry_button.visible = not ImportService.load_failed().is_empty()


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
	_disconnect_service()
	# La modalità foto usa una cartella di skin di prova: si torna a quella vera.
	if not ImportService.is_busy():
		ImportService.skins_root = SkinLoader.SKINS_ROOT


func handle_back() -> bool:
	# L'importazione continua in background (col toast) anche uscendo da qui.
	Router.back()
	return true


## Foto di verifica (--azione=import): crea qualche .osk di prova dalla skin dei test e li
## importa in user://import_demo/skins, così si vede la barra di avanzamento in azione.
func _on_before_photo() -> void:
	if str(user_args().get("azione", "")) != "import":
		return
	ImportService.skins_root = DEMO_DIR.path_join("skins")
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
