## Importazione di mappe (.osz) e skin (.osk).
## PC: selettore di file del sistema + trascinamento dei file sulla finestra.
## Android/iOS: spiega dove mettere i file e scansiona le cartelle di importazione
## (Download se accessibile, altrimenti user://import/). Su tutte le piattaforme c'è anche
## "Riscansiona libreria".
class_name ImportScreen
extends UiScreen

const IMPORT_DIR := "user://import"

var _log: VBoxContainer
var _folder_list: VBoxContainer
var _scan_button: Button
var _busy: bool = false
var _dialog: FileDialog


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
	dcol.add_child(Ui.label("Trascina qui i file .osz e .osk", "HeaderLabel", HORIZONTAL_ALIGNMENT_CENTER))
	dcol.add_child(Ui.label("oppure sceglili dal computer", "MutedLabel", HORIZONTAL_ALIGNMENT_CENTER))
	var buttons := Ui.hbox(10)
	col.add_child(buttons)
	var maps := Ui.button("Scegli mappe (.osz)", func() -> void: _open_dialog("*.osz ; Pacchetti di mappe"), "AccentButton", 64)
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
			if ext == "osz" or ext == "osk":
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


## Importa i file uno alla volta, lasciando disegnare un frame tra l'uno e l'altro
## così l'interfaccia mostra l'avanzamento invece di bloccarsi.
func _import_files(paths: PackedStringArray) -> void:
	if _busy:
		UiToast.show_on(self, "Attendi la fine dell'importazione in corso", Palette.ACCENT_GOLD)
		return
	_busy = true
	var maps: int = 0
	var skins: int = 0
	for p in paths:
		var ext: String = p.get_extension().to_lower()
		_log_line("Importo " + p.get_file() + "…", Palette.TEXT_MUTED)
		await get_tree().process_frame
		if not is_inside_tree():
			return
		if ext == "osz":
			var n: int = Library.import_osz(p)
			if n > 0:
				maps += n
				_log_line("✓ %s: %d mappe aggiunte" % [p.get_file(), n], Palette.ACCENT_MANIA)
			else:
				_log_line("✗ %s: nessuna mappa trovata (%s)" % [p.get_file(), OszImporter.last_error], Palette.ACCENT_DON)
		elif ext == "osk":
			var name: String = SkinLoader.import_osk(p)
			if name != "":
				skins += 1
				_log_line("✓ Skin \"%s\" installata" % name, Palette.ACCENT_MANIA)
			else:
				_log_line("✗ %s: skin non valida (%s)" % [p.get_file(), OszImporter.last_error], Palette.ACCENT_DON)
		else:
			_log_line("✗ %s: formato non supportato (servono .osz o .osk)" % p.get_file(), Palette.ACCENT_DON)
	_busy = false
	if maps + skins > 0:
		UiToast.show_on(self, "Importate %d mappe e %d skin" % [maps, skins])
	_refresh_folder_list()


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
