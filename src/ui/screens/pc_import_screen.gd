## Importa dal PC: elenca i set .osu e i pack .sm/.ssc già installati, li fa scegliere e li passa
## alla coda di importazione. Solo su PC: la apre ImportScreen.
##
## Lettura in background, un lavoro per cartella. Dopo la conferma si torna alla schermata di
## importazione, che mostra avanzamento, errori e arresto.
## Prove (dopo "--"): --osu=<cartella> --sm=<cartella>, più quelle di UiScreen.
class_name PcImportScreen
extends UiScreen

const Menu := preload("res://src/ui/theme/resonance_menu.gd")
const KINDS: Array[String] = [SongSources.KIND_OSU, SongSources.KIND_SM]
const LABELS: Dictionary = {"osu": "Mappe .osu", "sm": "Pack .sm e .ssc"}
const SETTINGS_KEYS: Dictionary = {"osu": "pc_osu_folder", "sm": "pc_sm_folder"}
const STATUS_LABELS: Array[String] = ["Nuovo", "Già presente", "Da aggiornare"]
enum Column { TITLE, ARTIST, COUNT, SIZE, STATUS }
## A sinistra di qui, nelle righe di sezione, c'è la freccia che le apre e chiude.
const ARROW_WIDTH := 26.0


## Lettura di una cartella su un thread. Lo stato condiviso passa dal mutex.
class ScanJob extends RefCounted:
	var kind: String
	var folder: String
	var entries: Array[Dictionary] = []
	var excluded: int = 0
	var _stop: bool = false
	var _done: int = 0
	var _total: int = 0
	var _task: int = -1
	var _lock := Mutex.new()

	func start() -> void:
		_task = WorkerThreadPool.add_task(_run, false, "Lettura delle mappe del PC")

	func is_done() -> bool:
		return WorkerThreadPool.is_task_completed(_task)

	## Chiede l'arresto e aspetta: il lavoro controlla a ogni cartella.
	func finish(cancel: bool) -> void:
		_lock.lock()
		_stop = _stop or cancel
		_lock.unlock()
		WorkerThreadPool.wait_for_task_completion(_task)

	func progress() -> Vector2i:
		_lock.lock()
		var p := Vector2i(_done, _total)
		_lock.unlock()
		return p

	func _run() -> void:
		if kind == SongSources.KIND_OSU:
			var stats: Dictionary = {}
			entries = OsuFolderImporter.find_sets(folder, OsuFolderImporter.SONGS_ROOT, _report, _should_stop, stats)
			excluded = stats["excluded"]
		else:
			entries = PackImporter.find_packs(folder, PackImporter.SONGS_ROOT, _report, _should_stop)

	func _report(_phase: String, done: int, total: int, _entry: String, _bytes: int) -> void:
		_lock.lock()
		_done = done
		_total = total
		_lock.unlock()

	func _should_stop() -> bool:
		_lock.lock()
		var s: bool = _stop
		_lock.unlock()
		return s


var selection := ImportSelection.new()
var _folders: Dictionary = {}
var _jobs: Dictionary = {}
var _path_labels: Dictionary = {}
var _state_labels: Dictionary = {}
var _sections: Dictionary = {}
var _rows: Array[TreeItem] = []
var _tree: Tree
var _search: LineEdit
var _summary: Label
var _confirm: Button
var _dialog: FileDialog
var _anchor: int = -1
var _icons: Array[Texture2D] = []


func _add_backdrop() -> void:
	Menu.install(self)


func portrait_width() -> int:
	return 1000


func _build() -> void:
	_icons = [_check_icon(0), _check_icon(1), _check_icon(2)]
	var head := Ui.hbox(12)
	body.add_child(head)
	var back := Ui.button("‹", func() -> void: handle_back(), "GhostButton")
	back.custom_minimum_size = Vector2(UiTheme.BUTTON_HEIGHT, UiTheme.BUTTON_HEIGHT)
	back.add_theme_font_size_override("font_size", 30)
	back.accessibility_name = "Indietro"
	head.add_child(back)
	head.add_child(Menu.heading("Importa dal PC", 40))
	body.add_child(Menu.divider())
	var sources := BoxContainer.new()
	sources.add_theme_constant_override("separation", 28)
	body.add_child(sources)
	for kind in KINDS:
		_build_source(kind, sources)
	# Finestra stretta: una cartella sopra l'altra.
	var orient := func() -> void: sources.vertical = size.y > size.x
	resized.connect(orient)
	orient.call()
	_build_tools()
	_build_tree()
	var foot := Ui.hbox(16)
	body.add_child(foot)
	_summary = Ui.label("", "MutedLabel")
	_summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	foot.add_child(Ui.expand(_summary))
	_confirm = Ui.button("Importa", _on_confirm, "AccentButton")
	_confirm.custom_minimum_size.x = 260
	foot.add_child(_confirm)
	for kind in KINDS:
		var forced: String = String(user_args().get(kind, ""))
		_open_folder(kind, forced if forced != "" else SongSources.locate(kind, String(Settings.get(SETTINGS_KEYS[kind]))))


func _build_source(kind: String, parent: BoxContainer) -> void:
	var row := Ui.hbox(14)
	parent.add_child(Ui.expand(row))
	var texts := Ui.vbox(0)
	row.add_child(Ui.expand(texts))
	var state := Ui.label("")
	texts.add_child(state)
	var path := Ui.label("", "SmallLabel")
	path.clip_text = true
	path.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	path.mouse_filter = Control.MOUSE_FILTER_PASS
	texts.add_child(path)
	row.add_child(Ui.button("Scegli cartella", _pick_folder.bind(kind)))
	_state_labels[kind] = state
	_path_labels[kind] = path


func _build_tools() -> void:
	var row := Ui.hbox(10)
	body.add_child(row)
	_search = LineEdit.new()
	_search.placeholder_text = "Cerca titolo, artista o cartella"
	_search.clear_button_enabled = true
	_search.custom_minimum_size.y = UiTheme.TOUCH_MIN
	_search.text_changed.connect(_on_search)
	row.add_child(Ui.expand(_search))
	row.add_child(Ui.button("Tutti", func() -> void: _choose(selection.set_visible.bind(true)), "", UiTheme.TOUCH_MIN))
	row.add_child(Ui.button("Nessuno", func() -> void: _choose(selection.set_visible.bind(false)), "", UiTheme.TOUCH_MIN))
	row.add_child(Ui.button("Solo nuovi", func() -> void: _choose(selection.only_new), "", UiTheme.TOUCH_MIN))


func _build_tree() -> void:
	_tree = Tree.new()
	_tree.hide_root = true
	_tree.columns = 5
	_tree.column_titles_visible = true
	_tree.select_mode = Tree.SELECT_ROW
	_tree.allow_search = false
	var titles: Array[String] = ["Titolo", "Artista", "Contenuto", "Dimensione", "Stato"]
	var widths: Array[int] = [0, 250, 130, 130, 150]
	for c in titles.size():
		_tree.set_column_title(c, titles[c])
		_tree.set_column_title_alignment(c, HORIZONTAL_ALIGNMENT_LEFT)
		_tree.set_column_expand(c, c == Column.TITLE)
		_tree.set_column_clip_content(c, true)
		if widths[c] > 0:
			_tree.set_column_custom_minimum_width(c, widths[c])
	_tree.add_theme_stylebox_override("panel", UiTheme.box(Color(Palette.NIGHT, 0.72), Color(Palette.MIST, 0.4), 1, 8, 8, 8))
	_tree.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	for state in ["selected", "selected_focus", "hovered", "hovered_selected", "hovered_selected_focus"]:
		_tree.add_theme_stylebox_override(state, UiTheme.box(Color(Palette.LAVENDER, 0.14), Color.TRANSPARENT, 0, 4, 4, 2))
	for state in ["title_button_normal", "title_button_hover", "title_button_pressed"]:
		_tree.add_theme_stylebox_override(state, UiTheme.box(Color(Palette.OCEAN, 0.7), Color.TRANSPARENT, 0, 4, 8, 6))
	_tree.add_theme_color_override("font_color", Palette.MOONLIGHT)
	_tree.add_theme_color_override("font_selected_color", Palette.MOONLIGHT)
	_tree.add_theme_color_override("font_hovered_color", Palette.MOONLIGHT)
	_tree.add_theme_color_override("title_button_color", Palette.MIST)
	_tree.add_theme_color_override("guide_color", Color(Palette.MIST, 0.08))
	_tree.add_theme_constant_override("v_separation", 8)
	_tree.gui_input.connect(_on_tree_input)
	body.add_child(Ui.expand(_tree, true, true))


## Casella: 0 vuota, 1 scelta, 2 scelta in parte.
static func _check_icon(state: int) -> Texture2D:
	var ink: String = Palette.LAVENDER.to_html(false)
	var shapes: String = '<rect x="2" y="2" width="18" height="18" rx="4" fill="#%s" fill-opacity="%s" stroke="#%s" stroke-width="1.6"/>' % [
			ink, "1" if state == 1 else "0", ink]
	if state == 1:
		shapes += '<path d="M6 11l4 4l7-8" fill="none" stroke="#%s" stroke-width="2.4"/>' % Palette.NIGHT.to_html(false)
	elif state == 2:
		shapes += '<path d="M6.5 11h9" stroke="#%s" stroke-width="2.6"/>' % ink
	return UiTheme.svg(shapes, Vector2i(22, 22))


# ------------------------------------------------------------------ cartelle

func _pick_folder(kind: String) -> void:
	if _dialog != null:
		_dialog.queue_free()
	_dialog = FileDialog.new()
	_dialog.access = FileDialog.ACCESS_FILESYSTEM
	_dialog.file_mode = FileDialog.FILE_MODE_OPEN_DIR
	_dialog.use_native_dialog = true
	_dialog.title = "Scegli la cartella: " + String(LABELS[kind])
	if _folders[kind] != "":
		_dialog.current_dir = _folders[kind]
	_dialog.dir_selected.connect(_on_folder_picked.bind(kind))
	add_child(_dialog)
	_dialog.popup_centered_ratio(0.8)


func _on_folder_picked(folder: String, kind: String) -> void:
	var songs: String = SongSources.songs_folder(folder)
	if SongSources.is_own_library(songs):
		UiToast.show_on(self, "Questa è già la libreria di Ritmo4K", Palette.ACCENT_GOLD)
		return
	Settings.set_value(SETTINGS_KEYS[kind], songs)
	_open_folder(kind, songs)


func _open_folder(kind: String, folder: String) -> void:
	if _jobs.has(kind):
		(_jobs[kind] as ScanJob).finish(true)
		_jobs.erase(kind)
	_folders[kind] = folder
	selection.replace_kind(kind, [])
	var label: Label = _path_labels[kind]
	label.text = folder if folder != "" else "Cartella non trovata: sceglila a mano."
	label.tooltip_text = folder
	if folder != "":
		var job := ScanJob.new()
		job.kind = kind
		job.folder = folder
		_jobs[kind] = job
		job.start()
	else:
		(_state_labels[kind] as Label).text = LABELS[kind]
	_rebuild()


func _process(_delta: float) -> void:
	for kind: String in _jobs.keys():
		var job: ScanJob = _jobs[kind]
		var p: Vector2i = job.progress()
		if not job.is_done():
			(_state_labels[kind] as Label).text = "%s · lettura %s" % [LABELS[kind],
					"%d/%d" % [p.x, p.y] if p.y > 0 else ("%d cartelle" % p.x if p.x > 0 else "…")]
			continue
		job.finish(false)
		_jobs.erase(kind)
		var text: String = "%s · %d %s" % [LABELS[kind], job.entries.size(), "set 4K" if kind == SongSources.KIND_OSU else "pack"]
		if job.excluded > 0:
			text += " · %d senza chart 4K" % job.excluded
		(_state_labels[kind] as Label).text = text
		job.entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			return String(a["title"]).naturalnocasecmp_to(b["title"]) < 0)
		selection.replace_kind(kind, job.entries)
		_rebuild()


# ------------------------------------------------------------------ elenco

func _rebuild() -> void:
	_tree.clear()
	_rows.clear()
	_sections.clear()
	_anchor = -1
	var root: TreeItem = _tree.create_item()
	for i in selection.items.size():
		var entry: Dictionary = selection.items[i]
		var kind: String = entry["kind"]
		if not _sections.has(kind):
			var section: TreeItem = _tree.create_item(root)
			section.set_text(Column.TITLE, LABELS[kind])
			for c in _tree.columns:
				section.set_custom_color(c, Palette.IVORY)
				section.set_custom_bg_color(c, Color(Palette.OCEAN, 0.45))
			_sections[kind] = section
		var row: TreeItem = _tree.create_item(_sections[kind])
		var n: int = entry["charts"]
		var unit: String = ("brano" if n == 1 else "brani") if kind == SongSources.KIND_SM else "chart"
		row.set_metadata(Column.TITLE, i)
		row.set_text(Column.TITLE, entry["title"])
		row.set_tooltip_text(Column.TITLE, entry["source"])
		row.set_text(Column.ARTIST, entry["artist"])
		row.set_text(Column.COUNT, "%d %s" % [n, unit])
		row.set_text(Column.SIZE, String.humanize_size(entry["bytes"]))
		row.set_text(Column.STATUS, "Audio mancante" if n == 0 else STATUS_LABELS[entry["status"]])
		var muted: bool = not ImportSelection.is_new(entry)
		row.set_custom_color(Column.STATUS, Palette.MUTED if muted else Palette.LAVENDER)
		_rows.append(row)
	_apply_filter()


func _on_search(text: String) -> void:
	selection.query = text
	_anchor = -1
	_apply_filter()


func _apply_filter() -> void:
	for i in _rows.size():
		_rows[i].visible = selection.is_visible(i)
	_sync()


func _choose(action: Callable) -> void:
	action.call()
	_sync()


## Aggiorna caselle e riepilogo dopo ogni scelta.
func _sync() -> void:
	for i in _rows.size():
		_rows[i].set_icon(Column.TITLE, _icons[1 if selection.is_on(i) else 0])
	for kind: String in _sections:
		var shown: PackedInt32Array = selection.visible(kind)
		var on: int = 0
		for i in shown:
			on += 1 if selection.is_on(i) else 0
		var section: TreeItem = _sections[kind]
		section.visible = not shown.is_empty()
		section.set_icon(Column.TITLE, _icons[0 if on == 0 else (1 if on == shown.size() else 2)])
		section.set_text(Column.COUNT, "%d di %d" % [on, shown.size()])
	var n: int = selection.chosen().size()
	var need: int = selection.pending_bytes()
	var free: int = _free_bytes()
	var fits: bool = free < 0 or need <= free
	if n == 0:
		_summary.text = "Nessuna voce selezionata"
	else:
		_summary.text = "%d %s · %s da copiare" % [n, "voce selezionata" if n == 1 else "voci selezionate", String.humanize_size(need)]
		if free >= 0:
			_summary.text += " · %s liberi" % String.humanize_size(free)
		if not fits:
			_summary.text = "Spazio insufficiente · " + _summary.text
	_summary.add_theme_color_override("font_color", Palette.MIST if fits else Palette.ACCENT_GOLD)
	_confirm.text = "Importa" if n == 0 else "Importa %d" % n
	_confirm.disabled = n == 0 or not fits or not _jobs.is_empty()


## Spazio libero sul disco della libreria, -1 se non si può sapere.
func _free_bytes() -> int:
	var dir: DirAccess = DirAccess.open("user://")
	return dir.get_space_left() if dir != null else -1


## Un clic su qualunque punto della riga la seleziona, con Maiusc tutto l'intervallo.
## Barra spaziatrice: la riga attiva.
func _on_tree_input(event: InputEvent) -> void:
	var click := event as InputEventMouseButton
	if click != null and click.pressed and click.button_index == MOUSE_BUTTON_LEFT:
		var item: TreeItem = _tree.get_item_at_position(click.position)
		if item != null and not (item in _sections.values() and click.position.x < ARROW_WIDTH):
			_toggle(item, click.shift_pressed)
	elif event is InputEventKey and event.is_pressed() and not event.is_echo() \
			and (event as InputEventKey).keycode == KEY_SPACE and _tree.get_selected() != null:
		_toggle(_tree.get_selected(), (event as InputEventKey).shift_pressed)
		_tree.accept_event()


func _toggle(item: TreeItem, extend: bool) -> void:
	for kind: String in _sections:
		if _sections[kind] == item:
			var all_on: bool = true
			for i in selection.visible(kind):
				all_on = all_on and selection.is_on(i)
			selection.set_visible(not all_on, kind)
			_sync()
			return
	var index: int = item.get_metadata(Column.TITLE)
	if extend and _anchor >= 0:
		selection.set_range(_anchor, index)
	else:
		selection.set_on(index, not selection.is_on(index))
		_anchor = index
	_sync()


func _on_confirm() -> void:
	if _confirm.disabled:
		return
	Imports.submit_osu_sets(selection.chosen(SongSources.KIND_OSU))
	var packs: PackedStringArray = PackedStringArray()
	for entry in selection.chosen(SongSources.KIND_SM):
		packs.append(entry["source"])
	Imports.submit(packs)
	Router.back()


func handle_back() -> bool:
	Router.back()
	return true


func _exit_tree() -> void:
	for kind: String in _jobs:
		(_jobs[kind] as ScanJob).finish(true)
	_jobs.clear()
