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

var _log: RichTextLabel
var _folder_list: VBoxContainer
var _scan_button: Button
var _dialog: FileDialog
var _cancel: Button
var _from_pc: Button
var _retry: Button
var _skins_root := SkinLoader.SKINS_ROOT
var _busy: bool:
	get: return Imports.busy
var _maps_found: int:
	get: return Imports.maps
var _skins_added: int:
	get: return Imports.skins
var _errors: int:
	get: return Imports.errors
var _progress_box: VBoxContainer
var _progress_label: Label
var _progress_bar: ProgressBar


const Menu := preload("res://src/ui/theme/resonance_menu.gd")
var _summary: Label


func portrait_width() -> int:
	return 800


func _add_backdrop() -> void:
	Menu.install(self)


func _build() -> void:
	DirAccess.make_dir_recursive_absolute(IMPORT_DIR)
	var head := Ui.hbox(12)
	body.add_child(head)
	var back := Ui.button("‹", func() -> void: handle_back(), "GhostButton")
	back.custom_minimum_size = Vector2(UiTheme.BUTTON_HEIGHT, UiTheme.BUTTON_HEIGHT)
	back.add_theme_font_size_override("font_size", 30)
	head.add_child(back)
	head.add_child(Menu.heading("Importa mappe e skin", 40))
	body.add_child(Menu.divider())

	var row := BoxContainer.new()
	row.add_theme_constant_override("separation", 26)
	Ui.expand(row, true, true)
	body.add_child(row)

	# Sinistra: come importare.
	var left := ScrollContainer.new()
	left.follow_focus = true
	left.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	row.add_child(Ui.expand(left,true,true,1.1))
	var lcol := Ui.vbox(16)
	left.add_child(Ui.expand(lcol))
	if _is_mobile():
		_build_mobile_help(lcol)
	else:
		_build_pc(lcol)
	_build_folder_section(lcol)

	# Destra: esito delle importazioni.
	var split := Menu.vertical_line()
	row.add_child(split)
	# Finestra più alta che larga: istruzioni sopra, esito sotto.
	var orient := func() -> void:
		row.vertical = size.y > size.x
		split.custom_minimum_size = Vector2(0, 1) if row.vertical else Vector2(1, 0)
	resized.connect(orient)
	orient.call()
	var rcol := Ui.vbox(12)
	row.add_child(Ui.expand(rcol,true,true,0.9))
	var activity := PanelContainer.new()
	activity.add_theme_stylebox_override("panel",UiTheme.box(Palette.tint("101329bf"),Color.TRANSPARENT,0,10,14,12))
	rcol.add_child(activity)
	var summary_column := Ui.vbox(10)
	activity.add_child(summary_column)
	summary_column.add_child(Menu.heading("Attività", 32))
	_summary = Ui.label("In attesa di file", "MutedLabel")
	_summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	summary_column.add_child(_summary)
	rcol.add_child(Menu.divider())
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
	_progress_bar.show_percentage = false
	_progress_bar.custom_minimum_size.y = 8
	_progress_box.add_child(_progress_bar)
	var actions := Ui.hbox(10)
	rcol.add_child(actions)
	_cancel = Ui.button("Ferma dopo questo file", Imports.cancel)
	_retry = Ui.button("Riprova errori", Imports.retry)
	actions.add_child(_cancel)
	actions.add_child(_retry)
	_log = RichTextLabel.new()
	_log.selection_enabled = true
	_log.add_theme_font_size_override("normal_font_size", 17)
	rcol.add_child(Ui.expand(_log, true, true))
	Imports.changed.connect(_sync_import)
	Imports.finished.connect(_refresh_folder_list)
	_sync_import()

	# Trascinamento dei file sulla finestra (PC). Collegato a un metodo: lo scolleghiamo in uscita.
	get_window().files_dropped.connect(_on_files_dropped)
	Library.scan_progress.connect(_on_scan_progress)
	Library.scan_finished.connect(_on_scan_finished)
	if not _busy and Library.get_all().is_empty() and not Library.is_scanning():
		_rescan()


func _is_mobile() -> bool:
	return OS.has_feature("mobile") or OS.get_name() in ["Android", "iOS"]


func _build_pc(col: VBoxContainer) -> void:
	var drop := PanelContainer.new()
	drop.add_theme_stylebox_override("panel", UiTheme.box(Color(Palette.OCEAN, 0.42), Palette.MIST, 1, 6, 18, 24))
	drop.custom_minimum_size.y = 150
	drop.draw.connect(_draw_drop_border.bind(drop))
	col.add_child(drop)
	var dcol := Ui.vbox(6)
	dcol.alignment = BoxContainer.ALIGNMENT_CENTER
	drop.add_child(dcol)
	dcol.add_child(Ui.label("Trascina qui i file o le cartelle", "HeaderLabel", HORIZONTAL_ALIGNMENT_CENTER))
	var formats := Ui.label("Mappe .osz e .osu   ·   Pack .zip (.sm e .ssc)   ·   Skin .osk", "MutedLabel", HORIZONTAL_ALIGNMENT_CENTER)
	formats.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	dcol.add_child(formats)
	var buttons := Ui.hbox(10)
	col.add_child(buttons)
	var maps := Ui.button("Scegli mappe o pack", func() -> void: _open_dialog("*.osz, *.zip ; Mappe e pack .sm/.ssc"), "AccentButton", 64)
	Ui.expand(maps)
	buttons.add_child(maps)
	var skins := Ui.button("Scegli skin (.osk)", func() -> void: _open_dialog("*.osk ; Skin"), "", 64)
	Ui.expand(skins)
	buttons.add_child(skins)
	_from_pc = Ui.button("Scegli dalle cartelle del PC", func() -> void: Router.goto(Router.PC_IMPORT), "", 64)
	_from_pc.tooltip_text = "Mappe .osu già estratte e pack .sm/.ssc già installati"
	col.add_child(_from_pc)


func _build_mobile_help(col: VBoxContainer) -> void:
	var l := Ui.label("Come importare sul telefono", "HeaderLabel")
	col.add_child(l)
	var t := Ui.label("1. Scarica i pacchetti .osz (mappe), .zip (pack) o .osk (skin) dal browser: finiscono nella cartella Download.\n2. Oppure copiali via USB nella cartella di importazione del gioco indicata qui sotto.\n3. Tocca \"Importa tutti\".", "")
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
	col.add_child(Menu.divider())
	col.add_child(Menu.heading("Cartelle di importazione", 26))
	for d in _import_dirs():
		var p := Ui.label(ProjectSettings.globalize_path(d), "MonoLabel")
		p.add_theme_font_size_override("font_size", 16)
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
	var txt: String = "Nessun file .osz, .zip o .osk in attesa." if files.is_empty() else "%d file pronti da importare." % files.size()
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


func _draw_drop_border(drop: Control) -> void:
	var r := Rect2(Vector2(8,8),drop.size-Vector2(16,16))
	var corners := [r.position, Vector2(r.end.x,r.position.y), r.end, Vector2(r.position.x,r.end.y)]
	for i in 4:
		drop.draw_dashed_line(corners[i],corners[(i+1)%4],Color(Palette.LAVENDER,0.54),1.4,6)


func _on_files_dropped(files: PackedStringArray) -> void:
	_import_files(files)


func _import_files(paths: PackedStringArray) -> void:
	Imports.submit(paths, _skins_root)
	_sync_import()


func _sync_import() -> void:
	_summary.text = Imports.summary
	_progress_box.visible = _busy
	_progress_label.text = Imports.detail
	_progress_bar.indeterminate = Imports.unknown
	_progress_bar.value = Imports.fraction
	_cancel.visible = _busy and not Imports._scan
	_cancel.disabled = Imports.stopping
	_retry.visible = not _busy and not Imports.failed.is_empty()
	_scan_button.disabled = _busy or Library.is_scanning()
	var lines := Imports.events.duplicate()
	lines.reverse()
	var text := "\n".join(lines)
	if _log.text != text:
		_log.text = text


func _import_from_folders() -> void:
	var files: PackedStringArray = _pending_files()
	if files.is_empty():
		UiToast.show_on(self, "Nessun file da importare nelle cartelle", Palette.ACCENT_GOLD)
		return
	_import_files(files)


func _rescan() -> void:
	if Library.is_scanning():
		return
	_summary.text = "Scansione della libreria…"
	_scan_button.disabled = true
	Library.scan_async()


func _on_scan_progress(done: int, total: int) -> void:
	_scan_button.text = "Scansione %d/%d" % [done, total]


func _on_scan_finished(count: int) -> void:
	_scan_button.disabled = _busy
	_scan_button.text = "Riscansiona libreria"
	if not _busy:
		_summary.text = "Libreria aggiornata · %d chart" % count


func _exit_tree() -> void:
	# La finestra sopravvive al cambio di schermata: il segnale va scollegato a mano.
	var w: Window = get_window()
	if w != null and w.files_dropped.is_connected(_on_files_dropped):
		w.files_dropped.disconnect(_on_files_dropped)


func handle_back() -> bool:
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
