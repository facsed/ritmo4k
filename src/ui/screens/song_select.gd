## Libreria Resonance con selezione per percorso e trasporto condiviso.
class_name SongSelectScreen
extends UiScreen

var _requested_path := ""
var _filter_mode := SongListLogic.FILTER_ALL
var _published_filters: Dictionary = {}
var _menu_track: BeatmapInfo
var _menu_position := -1.0
var _resume: Dictionary = {}

const Catalog := preload("res://src/ui/logic/song_catalog.gd")
const Latest := preload("res://src/ui/logic/latest_job.gd")
const Loader := preload("res://src/ui/logic/preview_loader.gd")
const SEARCH_DELAY_USEC := 120_000
const SEEK_DEBOUNCE_USEC := 40_000
## Attesa prima di caricare l'anteprima: scorrendo veloce con le frecce non parte un
## caricamento per ogni mappa attraversata.
const LOAD_DELAY_USEC := 90_000
const VISUAL_MODS: Array[int] = [ModId.Id.HIDDEN, ModId.Id.FADE_IN, ModId.Id.FLASHLIGHT, ModId.Id.CONSTANT_SPEED]


# --- stato ---
var _catalog: Catalog
var _queries := Latest.new()
var _loader := Loader.new()
var _search_due := 0
var _initial := true
var _restore_path := ""
var _current: BeatmapInfo = null
var _beatmap: BeatmapData = null           ## mappa completa dell'anteprima (null finché carica)
var _loaded_audio_path: String = ""        ## audio attualmente nel SongClock
var _load_due_usec: int = 0
var _mods: Array[int] = []
var _custom_rate: float = 1.0
var _practice: bool = false
var _loop_a: float = -1.0
var _loop_b: float = -1.0
var _pending_seek: float = -1.0
var _last_seek_usec: int = 0
var _skin: SkinConfig = null
var _history: ResultsScreen

# --- nodi ---
var _clock: SongClock
var _search: LineEdit
var _seeking := false
var _ignore_drag := false
var _candidate_slot := -1
var _details: VBoxContainer
var _candidate_panel: VBoxContainer
var _candidate_name: Label
var _candidate_artist: Label
var _candidate_version: Label
var _candidate_stats: Label
var _candidate_index: Label
var _sort: OptionButton
var _list: SongListView
var _status_label: Label
var _preview: ChartPreviewWidget
var _preview_frame: PanelContainer
var _records: UiDrawer
var _pack_line: Control
var _preview_head: HBoxContainer
var _close_preview: Button
var _preview_actions: HBoxContainer
var _pause_button: Button
var _preview_bound: BeatmapData
var _resume_paused := false
var _mapper: Label
var _values: Array[Label] = []
var _difficulty_editor: UiDrawer
var _edit_buttons: Array[Button] = []
var _edit_labels: Array[Label] = []
var _window_hint: Label
var _graph: ChartDensityGraph
var _graph_caption: Label
var _title: Label
var _subtitle: Label
var _stats: GridContainer
var _best_box: VBoxContainer
var _bar: HBoxContainer
var _rate_group: HBoxContainer
var _mods_button: Button
var _rate_label: Button
var _practice_button: Button
var _skin_button: Button
var _play_button: Button
var _drawer: UiDrawer
var _drawer_multiplier: Label
## true dopo GIOCA: uscendo non si passa la canzone all'hub.


func _build() -> void:
	_skin = Game.skin if Game.skin != null else SkinLoader.load_by_name(Settings.skin_name)
	if Game.play_settings != null:
		_mods = Game.play_settings.mods.duplicate()
		_custom_rate = Game.play_settings.custom_rate
	_clock = SongClock.new()
	add_child(_clock)
	_clock.finished.connect(_restart_preview)

	_filter_mode = Settings.song_filter_mode
	_build_browser()
	_build_drawer()
	_build_difficulty()
	_requested_path = Game.library_request
	Game.library_request = ""
	if user_args().has("mappa"):
		_requested_path = String(user_args()["mappa"])
	_restore_skin_view()

	# Segnali dell'autoload collegati a METODI (non lambda): quando la schermata viene
	# liberata Godot li scollega da solo, niente chiamate su nodi morti.
	Library.library_changed.connect(_reindex)
	Library.scan_started.connect(_on_scan_started)
	Library.scan_progress.connect(_on_scan_progress)

	# Cache verificata una volta per sessione (anche quando la lista dalla cache non è vuota).
	Library.verify_once()
	_reindex()
	_update_rate_ui()
	_update_mods_ui()


# ------------------------------------------------------------------ costruzione

const Style := preload("res://src/ui/widgets/library_controls.gd")
const Strip := preload("res://src/ui/widgets/library_strip.gd")
var _all: Catalog.Layout
var _view: Catalog.Layout
var _pack_key := ""
var _remember: Dictionary = {}
var _pack_strip: Strip
var _art: Strip
var _pack_counter: Button
var _chart_counter: Button
var _seek: HSlider
var _normal: VBoxContainer
var _preview_col: VBoxContainer
var _main: HBoxContainer
var _grid_scroll: ScrollContainer
var _grid: Style.PackGrid
var _pack_row: HBoxContainer
var _page_head: HBoxContainer
var _page_title: Label
var _song_nav: HBoxContainer
var _name: Label
var _artist: Label
var _difficulty: OptionButton
var _band: OptionButton
var _numbers: Label
var _toggle: Button
const CoverJob := preload("res://src/ui/logic/cover_job.gd")
var _icons := Latest.new()
var _icon_cache := LruCache.new(64)
var _icon_rows: Dictionary = {}
var _icon_paths: Array[String] = []
var _variants: Array[BeatmapInfo] = []
var _tabs: Array[Button] = []
var _expanded := false


func _add_backdrop() -> void:
	var sky := HubBackdrop.new()
	sky.home = false
	add_child(sky)


func _build_browser() -> void:
	body.add_theme_constant_override("separation", 6)
	var top := Ui.hbox(10)
	body.add_child(top)
	top.draw.connect(func() -> void:
		top.draw_rect(Rect2(-160,-100,top.size.x+320,top.size.y+106),Color("101326f0")))
	var back := Style.button("‹  Libreria", handle_back, 160, 30)
	back.add_theme_font_override("font", Style.SERIF)
	back.add_theme_color_override("font_color", Palette.IVORY)
	back.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
	top.add_child(back)
	for i in 3:
		var tab := Style.button(["Tutte", "4K", "Tamburo"][i], _on_mode_filter.bind(i), [92, 82, 130][i], 22)
		top.add_child(tab)
		_tabs.append(tab)
	_mark_tab([SongListLogic.FILTER_ALL, BeatmapData.Mode.MANIA, BeatmapData.Mode.TAIKO].find(_filter_mode))
	top.add_child(Ui.spacer())
	_search = LineEdit.new()
	_search.placeholder_text = "Cerca"
	_search.right_icon = Style.icon("search")
	_search.clear_button_enabled = true
	_search.custom_minimum_size = Vector2(188, 56)
	_search.expand_to_text_length = false
	_search.add_theme_stylebox_override("normal", UiTheme.box(Color("191d32"),Color("53536a"),1,7,10,4))
	_search.text_changed.connect(_on_search_changed)
	top.add_child(_search)
	_sort = Style.option(SongListLogic.SORT_LABELS, 128)
	_sort.select(maxi(0, SongListLogic.SORT_KEYS.find(Settings.song_sort)))
	_sort.tooltip_text = "Ordina per"
	_sort.item_selected.connect(func(i: int) -> void:
		Settings.set_value("song_sort", SongListLogic.SORT_KEYS[i])
		_refresh_list())
	top.add_child(_sort)
	_band = Style.option(["Difficoltà", "< 5 NPS", "5 – <10 NPS", "≥ 10 NPS"], 174)
	_band.tooltip_text = "Filtra per NPS a velocità originale"
	_band.item_selected.connect(func(_i: int) -> void: _refresh_list())
	top.add_child(_band)
	body.add_child(Style.rule())
	_pack_row = Ui.hbox(14)
	body.add_child(_pack_row)
	_pack_counter = Style.button("Pack", _page.bind(1), 252, 24, true)
	_pack_counter.tooltip_text = "Griglia pack"
	_pack_row.add_child(_pack_counter)
	_pack_strip = Strip.new()
	_pack_strip.chosen.connect(_choose_pack)
	_pack_strip.opened.connect(_page.bind(1))
	_pack_row.add_child(Ui.expand(_pack_strip))
	_pack_line = Style.rule()
	body.add_child(_pack_line)
	_page_head = Ui.hbox(10)
	body.add_child(_page_head)
	_page_title = Style.label(28, true)
	_page_head.add_child(Ui.expand(_page_title))
	_song_nav = Ui.hbox(8)
	_page_head.add_child(_song_nav)
	for step in [-1, 1]:
		var arrow := Style.button("‹" if step < 0 else "›", _step_song.bind(step), 64, 30, true)
		arrow.tooltip_text = "Brano precedente" if step < 0 else "Brano successivo"
		_song_nav.add_child(arrow)
	_page_head.add_child(Style.button("×  Chiudi", _page.bind(0), 150, 22, true))
	_grid_scroll = ScrollContainer.new()
	_grid_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_grid_scroll.scroll_deadzone = 8
	body.add_child(Ui.expand(_grid_scroll,true,true))
	_grid = Style.PackGrid.new()
	_grid_scroll.add_child(_grid)
	_grid.chosen.connect(_choose_pack)
	_list = SongListView.new()
	_list.item_selected.connect(_on_item_selected)
	_list.item_activated.connect(func(_i: BeatmapInfo) -> void: _on_play())
	body.add_child(Ui.expand(_list,true,true))
	_main = Ui.hbox(34)
	body.add_child(Ui.expand(_main,true,true))
	_normal = Ui.vbox(6)
	_main.add_child(Ui.expand(_normal,true,true,1.15))
	_art = Strip.new()
	_list.thumbnails = _art
	_art.thumbnail_ready.connect(_list.queue_redraw)
	_art.artwork = true
	_art.chosen.connect(_choose_chart)
	_art.browsing.connect(_show_candidate.bind(false))
	_art.opened.connect(_toggle_preview)
	_normal.add_child(Ui.expand(_art,true,true))
	var slider_row := Ui.hbox(24)
	_normal.add_child(slider_row)
	_chart_counter = Style.button("Chart", _page.bind(2), 244, 22, true)
	_chart_counter.tooltip_text = "Lista chart"
	slider_row.add_child(_chart_counter)
	_seek = HSlider.new()
	_seek.step = 1
	for state in ["grabber","grabber_highlight","grabber_disabled"]:
		_seek.add_theme_icon_override(state,Style.icon("diamond"))
	_seek.custom_minimum_size = Vector2(120,56)
	_seek.value_changed.connect(_seek_chart)
	_seek.drag_started.connect(_begin_seek)
	_seek.drag_ended.connect(_end_seek)
	get_window().focus_exited.connect(_cancel_browse)
	_seek.add_theme_stylebox_override("slider",UiTheme.box(Color(Palette.MIST,0.75),Palette.MIST,0,3,0,3))
	for state in ["grabber_area", "grabber_area_highlight"]:
		_seek.add_theme_stylebox_override(state,UiTheme.box(Palette.LAVENDER,Palette.LAVENDER,0,3,0,3))
	slider_row.add_child(Ui.expand(_seek))
	_preview_col = Ui.vbox(6)
	_main.add_child(Ui.expand(_preview_col,true,true,1.15))
	_build_preview(_preview_col)
	_build_candidate_panel()
	var right := Ui.vbox(4)
	_details = right
	_main.add_child(Ui.expand(right,true,true))
	right.add_child(Ui.spacer(true))
	_preview_head = Ui.hbox(14)
	right.add_child(_preview_head)
	_title = Style.song_title(51)
	_preview_head.add_child(Ui.expand(_title,true,false,1.3))
	_subtitle = Style.label(24)
	_subtitle.add_theme_color_override("font_color", Palette.MIST)
	_subtitle.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_preview_head.add_child(Ui.expand(_subtitle))
	_close_preview = Style.button("×  Chiudi", _toggle_preview, 148, 23, true)
	_close_preview.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_preview_head.add_child(_close_preview)
	_name = Style.song_title(56)
	right.add_child(_name)
	_artist = Style.label(22)
	right.add_child(_artist)
	_difficulty = Style.option([], 120)
	var popup := _difficulty.get_popup()
	popup.about_to_popup.connect(_prepare_icons)
	popup.popup_hide.connect(_clear_icons)
	popup.id_focused.connect(_focus_icon)
	_difficulty.alignment = HORIZONTAL_ALIGNMENT_LEFT
	_difficulty.add_theme_font_size_override("font_size", 39)
	_difficulty.add_theme_stylebox_override("normal", UiTheme.box(Color("14192d99"), Color("baa9db66"), 1, 7, 10, 0))
	_difficulty.add_theme_color_override("font_color", Palette.LAVENDER)
	_difficulty.item_selected.connect(func(i: int) -> void:
		if i == _variants.size() and _current != null and SongListLogic.is_etterna(_current):
			_difficulty.select(_variants.find(_current))
			_page(2)
			return
		if i >= 0 and i < _variants.size():
			_list.select_path(_variants[i].osu_path, true, false))
	right.add_child(_difficulty)
	_mapper = Style.label(21)
	_mapper.add_theme_color_override("font_color",Palette.MIST)
	right.add_child(_mapper)
	_stats = GridContainer.new()
	_stats.columns = 4
	_stats.add_theme_constant_override("h_separation", 12)
	_stats.add_theme_constant_override("v_separation", 10)
	right.add_child(_stats)
	for i in 8:
		if i == 2 or i == 3:
			var edit := Style.button("", _difficulty_open.bind(i - 2), 96, 20, true)
			edit.custom_minimum_size.y = 46
			_stats.add_child(Ui.expand(edit, true, false))
			_edit_buttons.append(edit)
			_values.append(null)
			continue
		var value := Style.label(23)
		value.mouse_filter = Control.MOUSE_FILTER_PASS
		_stats.add_child(Ui.expand(value, true, false, 1.4 if i % 4 == 0 else 1.0))
		_values.append(value)
	_numbers = Style.label(24)
	right.add_child(_numbers)
	_graph = ChartDensityGraph.new()
	_graph.scrubbed.connect(_on_scrubbed)
	_graph.scrub_ended.connect(_on_scrub_ended)
	_graph.range_selected.connect(_on_range_selected)
	right.add_child(_graph)
	_graph.custom_minimum_size.y = 106
	_graph_caption = Style.label(16)
	_graph_caption.visible = false
	right.add_child(_graph_caption)
	_toggle = Style.button("Anteprima chart", _toggle_preview, 180, 30, true)
	_toggle.custom_minimum_size.y = 68
	right.add_child(_toggle)
	_preview_actions = Ui.hbox(14)
	right.add_child(_preview_actions)
	_pause_button = Style.button("Pausa", _toggle_pause, 130, 21, true)
	_preview_actions.add_child(_pause_button)
	_preview_actions.add_child(Ui.spacer())
	_preview_actions.add_child(Style.button("Record locali", _open_records, 174, 21, true))
	_status_label = Style.label(15)
	_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_status_label.add_theme_color_override("font_color", Palette.MIST)
	right.add_child(_status_label)
	right.add_child(Ui.spacer(true))
	body.add_child(Style.rule())
	_build_bar()
	_page(0)


func _build_candidate_panel() -> void:
	_candidate_panel = Ui.vbox(8)
	_candidate_panel.alignment = BoxContainer.ALIGNMENT_CENTER
	_candidate_panel.hide()
	_main.add_child(Ui.expand(_candidate_panel, true, true))
	_candidate_index = Style.label(19)
	_candidate_name = Style.song_title(52)
	_candidate_artist = Style.label(22)
	_candidate_version = Style.label(37, true)
	_candidate_stats = Style.label(21)
	_candidate_index.add_theme_color_override("font_color", Palette.MIST)
	_candidate_version.add_theme_color_override("font_color", Palette.LAVENDER)
	for control in [_candidate_index, Style.rule(), _candidate_name, _candidate_artist, _candidate_version, _candidate_stats]:
		_candidate_panel.add_child(control)


func _mark_tab(active: int) -> void:
	for i in _tabs.size():
		var box := UiTheme.box(Color("373250a6") if i == active else Color.TRANSPARENT, Palette.IVORY, 0, 0, 0, 0)
		box.border_width_bottom = 3 if i == active else 0
		_tabs[i].add_theme_stylebox_override("normal",box)
		_tabs[i].add_theme_color_override("font_color", Palette.MOONLIGHT if i == active else Palette.MIST)


func _build_bar() -> void:
	var bar := Ui.hbox(18)
	_bar = bar
	bar.draw.connect(Style.draw_footer.bind(bar))
	body.add_child(bar)
	_mods_button = Style.button("Mod", _open_mods, 146)
	bar.add_child(Ui.expand(_mods_button))
	_rate_group = Ui.hbox(0)
	bar.add_child(Ui.expand(_rate_group))
	_rate_group.add_child(Style.button("−", _change_rate.bind(-1), 56, 27))
	_rate_label = Style.button("1,00×", _set_rate.bind(1.0), 104)
	_rate_label.tooltip_text = "Ripristina 1,00×"
	_rate_group.add_child(Ui.expand(_rate_label))
	_rate_group.add_child(Style.button("+", _change_rate.bind(1), 56, 27))
	_skin_button = Style.button("Skin", _on_skin, 115)
	bar.add_child(Ui.expand(_skin_button))
	_practice_button = Style.button("Pratica", Callable(), 145)
	_practice_button.toggle_mode = true
	_practice_button.toggled.connect(_on_practice_toggled)
	_practice_button.add_theme_color_override("font_pressed_color",Palette.LAVENDER)
	bar.add_child(Ui.expand(_practice_button))
	_play_button = Style.Play.new()
	_play_button.pressed.connect(_on_play)
	bar.add_child(_play_button)
	for b: Button in [_mods_button, _skin_button, _practice_button]:
		b.draw.connect(Style.draw_separator.bind(b))


func _build_preview(left: VBoxContainer) -> void:
	left.alignment = BoxContainer.ALIGNMENT_CENTER
	_preview_frame = PanelContainer.new()
	var frame := UiTheme.box(Color(Palette.NIGHT,0.65), Color(Palette.LAVENDER,0.6), 1, 12, 4, 4)
	frame.shadow_color = Color(Palette.LAVENDER,0.18)
	frame.shadow_size = 8
	_preview_frame.add_theme_stylebox_override("panel", frame)
	_preview_frame.gui_input.connect(_on_preview_input)
	_preview_frame.tooltip_text = "Tocca per mettere in pausa o riprendere"
	_preview = ChartPreviewWidget.new()
	_preview_frame.add_child(_preview)
	left.add_child(Ui.expand(_preview_frame,true,true))
	_records = UiDrawer.new("Record locali", 540.0)
	add_child(_records)
	_best_box = _records.content
	_records.closed.connect(_restore_records_focus)


func _restore_records_focus() -> void:
	for target: Control in [_close_preview, _toggle, _search]:
		if target.is_visible_in_tree() and (not target is BaseButton or not target.disabled):
			target.grab_focus()
			return


func _open_records() -> void:
	if _current != null:
		_fill_best(_current)
		_records.open()


func _page(page: int) -> void:
	_cancel_browse()
	_page_head.visible = page != 0
	_page_title.text = "Pack" if page == 1 else "Lista chart"
	_grid_scroll.visible = page == 1
	_list.visible = page == 2
	_update_song_header()
	_main.visible = page == 0
	_normal.visible = not _expanded
	_preview_col.visible = _expanded
	Style.set_footer_mode(_bar, _rate_group, _expanded)
	_difficulty.add_theme_color_override("font_color", Color("f2dfc0") if _expanded else Palette.LAVENDER)
	_pack_row.visible = not _expanded and page != 1
	_pack_line.visible = _pack_row.visible
	for node in [_preview_head, _mapper, _stats, _preview_actions]:
		node.visible = _expanded
	for node in [_name, _artist, _numbers, _toggle]:
		node.visible = not _expanded
	_graph.expanded = _expanded
	_graph.custom_minimum_size.y = 150 if _expanded else 106
	_graph.size_flags_vertical = Control.SIZE_EXPAND_FILL if _expanded else Control.SIZE_FILL
	if page == 1:
		_grid.refresh()
		_grid.grab_focus()
	elif page == 2:
		_list.grab_focus()
		_focus_chart.call_deferred()
	elif _toggle.is_inside_tree() and not _search.has_focus() and _toggle.is_visible_in_tree():
		_toggle.release_focus()


func _focus_chart() -> void:
	if _current != null and _list.visible and _resume.is_empty():
		_list.select_path(_current.osu_path)
		_list.center_selected()


func _toggle_preview() -> void:
	if _current == null and not _expanded:
		return
	var keyboard := _toggle.has_focus() or _close_preview.has_focus()
	_expanded = not _expanded
	_page(0)
	if _expanded:
		_bind_preview()
		_update_preview_time()
	if keyboard:
		(_close_preview if _expanded else _toggle).grab_focus()


func _bind_preview() -> void:
	if not _expanded or _current == null:
		return
	_preview.set_mode(_current.mode == BeatmapData.Mode.TAIKO)
	if _preview_bound != _beatmap or _beatmap == null:
		_preview.set_beatmap(_beatmap, _skin, _visual_mods())
		_preview_bound = _beatmap
		if _beatmap == null and (_load_due_usec > 0 or _loader.queue.active != null):
			_preview.show_status("Caricamento…")
	_sync_pause()


func _choose_pack(i: int) -> void:
	if _all == null or i < 0 or i >= _all.pack_keys.size() or _queries.active != null or _search_due > 0:
		return
	_pack_key = _all.pack_keys[i]
	_publish(_remember.get(_pack_key, ""))
	if _grid_scroll.visible:
		_page(0)


func _update_song_header() -> void:
	_song_nav.visible = _list.visible and _view != null and not _view.slots.is_empty()
	if _list.visible:
		_page_title.text = "Brani del pack  ·  %d chart" % _view.charts.size() if _song_nav.visible else "Lista chart"


func _step_song(delta: int) -> void:
	if _current == null or _play_button.disabled:
		return
	var i: int = _view.slot_of[_view.index[_current.osu_path]]
	_choose_chart(posmod(i + delta, _view.slots.size()))
	_list.center_selected()


func _choose_chart(i: int) -> void:
	if _view == null or i < 0 or i >= _view.slots.size() or _play_button.disabled:
		_cancel_browse()
		return
	var candidate := _view.preferred(i, _list.remembered)
	if candidate == _current:
		_cancel_browse()
		return
	_list.select_path(candidate.osu_path, true)


func _counter_text(i: int) -> String:
	var label := "Brano" if _view.has_etterna and _view.slots.size() == _view.groups.size() else "Chart"
	return "%s  %d / %d" % [label, i + 1, _view.slots.size()]


func _begin_seek() -> void:
	_ignore_drag = false
	_seeking = true
	_seek_chart(_seek.value)


func _end_seek(_changed: bool) -> void:
	var commit := _seeking and not _ignore_drag
	_ignore_drag = false
	_seeking = false
	if commit:
		_choose_chart(roundi(_seek.value))
	elif _view != null:
		_seek.set_value_no_signal(_art.index)


func _show_candidate(i: int, from_slider: bool) -> void:
	if _play_button.disabled or _view == null or i < 0 or i >= _view.slots.size():
		return
	var info := _view.preferred(i, _list.remembered)
	_art.browse(i, info, from_slider)
	if _candidate_slot == i:
		return
	_candidate_slot = i
	_details.hide()
	_candidate_panel.show()
	_chart_counter.text = _counter_text(i)
	_seek.set_value_no_signal(i)
	_candidate_index.text = _chart_counter.text + "   ·   " + Ui.mode_name(info.mode)
	_candidate_name.text = info.display_title()
	_candidate_artist.text = info.display_artist().to_upper()
	_candidate_version.text = info.version if info.version != "" else "Standard"
	var rate := _effective_rate()
	_candidate_stats.text = "%d BPM     %s     %s NPS" % [roundi(info.bpm_dominant),
			UiFormat.mm_ss(DensityGraphMath.real_time(info.duration_ms, rate)),
			UiFormat.decimal(SongListLogic.nps_of(info) * rate, 1)]


func _cancel_browse() -> void:
	if _candidate_slot < 0 and not _seeking:
		return
	if _seeking:
		_ignore_drag = true
		_seeking = false
	_candidate_slot = -1
	_candidate_panel.hide()
	_details.show()
	_art.select(_art.index, _current)
	_seek.set_value_no_signal(_art.index)
	if _view != null:
		_chart_counter.text = _counter_text(_art.index)


func _seek_chart(value: float) -> void:
	if _ignore_drag:
		return
	if _view == null or _view.charts.is_empty():
		return
	var i := clampi(roundi(value), 0, _view.slots.size() - 1)
	if _seeking:
		_show_candidate(i, true)
	else:
		_choose_chart(i)


func _clear_icons() -> void:
	_icons.invalidate()
	_icon_paths.clear()
	var menu := _difficulty.get_popup()
	for rows: Array in _icon_rows.values():
		for i: int in rows:
			if i < menu.item_count:
				menu.set_item_icon(i, null)
	_icon_rows.clear()


func _focus_icon(id: int) -> void:
	if _variants.size() > 64 and not _icon_rows.is_empty():
		_prepare_icons(id)


func _prepare_icons(focus: int = -1) -> void:
	if _current == null or SongListLogic.is_etterna(_current):
		return
	_clear_icons()
	var center := _difficulty.selected if focus < 0 else focus
	var start := clampi(center - 32, 0, maxi(0, _variants.size() - 64))
	for i in range(start, mini(start + 64, _variants.size())):
		var path := _variants[i].background_path
		if path.is_empty():
			continue
		if not _icon_rows.has(path):
			_icon_paths.append(path)
		_icon_rows.get_or_add(path, []).append(i)
	_poll_icons()


func _poll_icons() -> void:
	var job: CoverJob = _icons.poll()
	if job != null:
		_icon_cache.put(job.path, ImageTexture.create_from_image(job.image) if job.image != null else null)
	while _icons.active == null and not _icon_paths.is_empty():
		var path: String = _icon_paths.back()
		if not _icon_cache.has(path):
			_icons.submit(CoverJob.new(path, 44))
			return
		_icon_paths.pop_back()
		var texture := _icon_cache.get_value(path) as Texture2D
		if texture != null:
			for i: int in _icon_rows[path]:
				_difficulty.get_popup().set_item_icon(i, texture)


func _sync_browser() -> void:
	if _view == null:
		return
	if _seeking:
		_ignore_drag = true
		_seeking = false
	_candidate_slot = -1
	_candidate_panel.hide()
	_details.show()
	var n := _view.slots.size()
	var i: int = _view.slot_of[_view.index[_current.osu_path]] if _current != null else 0
	_art.covers = _view.artwork
	_art.charts = _view.slots
	_art.select(i, _current)
	_chart_counter.text = _counter_text(i if n else -1)
	_update_song_header()
	_seek.set_value_no_signal(0)
	_seek.max_value = maxi(1,n-1)
	_seek.editable = n > 1
	_seek.set_value_no_signal(i)
	_toggle.disabled = n == 0
	_difficulty.disabled = n == 0
	_clear_icons()
	_difficulty.clear()
	_name.text = "Nessun risultato" if n == 0 else _current.display_title()
	_name.tooltip_text = _name.text
	_name.mouse_filter = Control.MOUSE_FILTER_PASS
	_artist.text = "Cambia i filtri o importa un brano" if n == 0 else _current.display_artist().to_upper()
	if n == 0:
		_numbers.text = ""
		return
	_remember[_pack_key] = _current.osu_path
	var folder := SongListLogic.set_key(_current)
	_variants = _view.by_folder[folder]
	for variant in _variants:
		_difficulty.add_item(variant.version if variant.version != "" else "Standard")
	if SongListLogic.is_etterna(_current):
		_difficulty.add_item("‹ Brani del pack")
	_difficulty.select(_variants.find(_current))
	_difficulty.tooltip_text = _current.version + " · " + _current.osu_path
	_status_label.text = _current.warning if _current.warning != "" else "%s  ·  %d chart" % [Ui.mode_name(_current.mode), _view.charts.size()]


func _publish(previous: String) -> void:
	_cancel_browse()
	# Non consumare il ritorno su un catalogo ancora parziale.
	var wanted := _requested_path if _resume.is_empty() else String(_resume.path)
	if wanted != "" and not _all.index.has(wanted) and Library.is_scanning():
		return
	if not _resume.is_empty() and not _all.index.has(_resume.path):
		UiToast.show_on(self, "Brano non disponibile nella selezione attuale", Palette.ACCENT_GOLD)
		_finish_return()
		if _all.charts.is_empty() and not Library.get_all().is_empty():
			_search.text = ""
			_band.select(0)
			_filter_mode = SongListLogic.FILTER_ALL
			_mark_tab(0)
			_refresh_list()
			return
	_published_filters = {"query": _search.text, "mode": _filter_mode, "band": _band.selected}
	var p := _all.pack_keys.find(_pack_key)
	if p < 0 or (wanted != "" and _all.index.has(wanted) and not _all.view(_pack_key).index.has(wanted)):
		p = 0
		_pack_key = ""
	_view = _all.view(_pack_key)
	_pack_strip.labels = _all.pack_names
	_pack_strip.select(p)
	_pack_counter.text = "Pack  %d / %d" % [p+1,_all.pack_keys.size()]
	_grid.layout = _all
	_grid.selected = p
	_grid.refresh()
	_list.set_layout(_view)
	_list.mouse_filter = Control.MOUSE_FILTER_STOP
	_play_button.disabled = _view.charts.is_empty()
	if _play_button.disabled:
		_clear_selection()
		_sync_browser()
		_status_label.text = "0 chart"
		return
	if _initial:
		_initial = false
		var preferred := _requested_path if _resume.is_empty() else String(_resume.path)
		_requested_path = ""
		var priorities := [preferred] if wanted != "" else [Game.selected_info.osu_path if Game.selected_info != null else "", Settings.last_played_osu]
		for path in priorities:
			if path != "" and _view.index.has(path):
				previous = path
				break
	_restore_path = ""
	var path := previous if _view.index.has(previous) else _view.preferred(0, _list.remembered).osu_path
	var old := _current
	_list.select_path(path, true)
	if old == _current:
		_sync_browser()


func _build_difficulty() -> void:
	_difficulty_editor = UiDrawer.new("Difficoltà della chart", 490.0)
	add_child(_difficulty_editor)
	for i in 2:
		var row := HBoxContainer.new()
		_difficulty_editor.content.add_child(row)
		var label := Style.label(24)
		_edit_labels.append(label)
		row.add_child(Ui.expand(label, true, false))
		row.add_child(Style.button("−", _adjust.bind(i, -1), 60))
		row.add_child(Style.button("+", _adjust.bind(i, 1), 60))
		row.add_child(Style.button("Reset", _adjust.bind(i, 0), 96, 20))
	_window_hint = Style.label(20)
	_window_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_window_hint.clip_text = false
	_window_hint.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	_window_hint.custom_minimum_size.y = 96
	_difficulty_editor.content.add_child(_window_hint)
	_difficulty_editor.content.add_child(Ui.button("Fatto", _difficulty_editor.close_drawer))


func _difficulty_open(i: int) -> void:
	if _current != null:
		_difficulty_editor.open()
		(_edit_labels[i].get_parent().get_child(2) as Button).grab_focus()


func _adjust(i: int, step: int) -> void:
	if _current == null:
		return
	var path := _current.osu_path
	var original := _current.overall_difficulty if i == 0 else _current.hp_drain
	var pair: Vector2 = Game.chart_overrides.get(path, Vector2(-1, -1))
	var previous := original if pair[i] < 0 else pair[i]
	var next := clampf(snappedf(previous + step * 0.1, 0.1), 0.0, 10.0)
	pair[i] = -1.0 if step == 0 or is_equal_approx(next, original) else next
	if pair == Vector2(-1, -1):
		Game.chart_overrides.erase(path)
	else:
		Game.chart_overrides[path] = pair
	_fill_stats()


func _apply_difficulty(s: PlaySettings) -> void:
	if _current == null:
		return
	var pair: Vector2 = Game.chart_overrides.get(_current.osu_path, Vector2(-1, -1))
	s.od_override = pair.x
	s.hp_override = pair.y


func _build_drawer() -> void:
	_drawer = UiDrawer.new("Modificatori", 470.0)
	add_child(_drawer)
	_drawer_multiplier = Ui.mono("×1,00", 20, Palette.ACCENT_GOLD)
	_drawer_multiplier.tooltip_text = "Moltiplicatore del punteggio"
	_drawer.header().add_child(_drawer_multiplier)
	_drawer.header().move_child(_drawer_multiplier, 1)


# ------------------------------------------------------------------ lista

func _on_scan_started() -> void:
	_status_label.text = "Scansione della libreria…"


func _on_scan_progress(done: int, total: int) -> void:
	_status_label.text = "Scansione %d/%d…" % [done, total]


func _on_search_changed(_text: String) -> void:
	_cancel_browse()
	_queries.invalidate()
	_list.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_search_due = Time.get_ticks_usec() + SEARCH_DELAY_USEC
	_play_button.disabled = true


func _reindex() -> void:
	_catalog = Catalog.new(Library.get_all())
	_loader.reset()
	if _current != null and Library.find_by_path(_current.osu_path) != _current:
		_resume = _snapshot()
		_clear_selection()
	elif _current != null and _beatmap == null:
		_load_due_usec = Time.get_ticks_usec() + LOAD_DELAY_USEC
	_refresh_list()


func _on_mode_filter(index: int) -> void:
	var values: Array[int] = [SongListLogic.FILTER_ALL, BeatmapData.Mode.MANIA, BeatmapData.Mode.TAIKO]
	_mark_tab(index)
	_filter_mode = values[index]
	Settings.set_value("song_filter_mode", _filter_mode)
	_refresh_list()


func _refresh_list() -> void:
	_cancel_browse()
	_search_due = 0
	_play_button.disabled = true
	_list.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_status_label.text = "Ricerca…"
	var query := _catalog.prepare(_search.text, _filter_mode, Settings.song_sort)
	query.band = _band.selected
	_queries.submit(query)
	_poll_query()


func _poll_query() -> void:
	var result: Catalog.Query = _queries.poll()
	if result == null:
		return
	_all = result.layout
	_publish(_current.osu_path if _current != null else _restore_path)


func _clear_selection() -> void:
	if _current != null:
		_restore_path = _current.osu_path
	_loader.queue.invalidate()
	_current = null
	_beatmap = null
	_load_due_usec = 0
	_pending_seek = -1.0
	_loaded_audio_path = ""
	_clock.stop()
	_title.text = "Nessun brano trovato"
	_subtitle.text = ""
	if _expanded:
		_toggle_preview()
	_preview_bound = null
	if _preview.playfield != null:
		_preview.set_beatmap(null, _skin, _visual_mods())
	_graph.set_density(null, false)
	_graph.set_loop(-1.0, -1.0)
	_loop_a = -1.0
	_loop_b = -1.0
	_refresh_range_caption()
	_graph.bpm_at = Callable()
	# Senza selezione la modalità torna 4K: il totale delle mod deve seguirla come le righe.
	_update_mods_ui()


func _on_item_selected(info: BeatmapInfo) -> void:
	if _search_due > 0 or _queries.active != null or _current == info:
		return
	_current = info
	_sync_browser()
	_loader.queue.invalidate()
	_pending_seek = -1.0
	_resume_paused = false
	_load_due_usec = Time.get_ticks_usec() + LOAD_DELAY_USEC
	_beatmap = null
	if not _expanded and _preview_bound != null:
		_preview.set_beatmap(null, _skin, _visual_mods())
		_preview_bound = null
	_loop_a = -1.0
	_loop_b = -1.0
	if not _resume.is_empty():
		if _resume.path == info.osu_path and _resume.modified == info.modified_time:
			_loop_a = _resume.a
			_loop_b = _resume.b
			_pending_seek = _resume.position
			_resume_paused = _resume.paused
			if _resume.expanded and not _expanded:
				_expanded = true
				_page(0)
		_restore_page(_resume, info.osu_path)
		_finish_return()
	_graph.set_loop(_loop_a, _loop_b)
	_fill_info(info)
	var taiko: bool = info.mode == BeatmapData.Mode.TAIKO
	_preview_col.size_flags_stretch_ratio = 0.79 if taiko else 0.42
	_preview_frame.size_flags_vertical = Control.SIZE_SHRINK_CENTER if taiko else Control.SIZE_EXPAND_FILL
	_preview_frame.custom_minimum_size.y = 220 if taiko else 0
	_title.add_theme_font_size_override("font_size", 34 if taiko else 51)
	_title.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_title.size_flags_stretch_ratio = 1.8 if taiko else 1.3
	_subtitle.add_theme_font_size_override("font_size", 20 if taiko else 24)
	_graph.set_density(info.density, taiko)
	_graph.fallback_bpm = info.bpm_dominant
	_graph.bpm_at = Callable()
	_graph.set_playhead(_pending_seek if _pending_seek >= 0 else info.safe_preview_time_ms())
	_update_mods_ui()
	# Mappa e audio già in cache: anteprima immediata, senza attese né sfarfallii.
	if _loader.ready(info):
		_load_due_usec = 0
		_apply_loaded(info)
		return
	# Altrimenti "Caricamento…"; se cambia la canzone la musica vecchia si ferma subito.
	if info.audio_path != _loaded_audio_path:
		_clock.stop()
	_bind_preview()


func _fill_info(info: BeatmapInfo) -> void:
	_title.text = info.display_title()
	_subtitle.text = info.display_artist().to_upper()
	for l in [_title, _subtitle]:
		l.tooltip_text = l.text
		l.mouse_filter = Control.MOUSE_FILTER_PASS
	_mapper.text = "Mappa di " + (info.creator if info.creator != "" else "—")
	var off := Settings.map_offset(info.osu_path)
	if off != 0:
		_mapper.text += "  ·  Offset " + UiFormat.signed_ms(off)
	if info.source_format in ["sm", "ssc"]:
		_mapper.text += "  ·  OD e HP convenzionali"
	_mapper.tooltip_text = _mapper.text
	_mapper.mouse_filter = Control.MOUSE_FILTER_PASS
	_fill_stats()


func _fill_stats() -> void:
	if _current == null:
		return
	var info: BeatmapInfo = _current
	var r: float = _effective_rate()
	var bpm_text: String = str(roundi(info.bpm_dominant))
	if absf(info.bpm_max - info.bpm_min) > 0.5:
		bpm_text = "%d–%d (%d)" % [roundi(info.bpm_min), roundi(info.bpm_max), roundi(info.bpm_dominant)]
	_numbers.text = "%s BPM     %s     %s NPS" % [bpm_text, UiFormat.mm_ss(DensityGraphMath.real_time(info.duration_ms, r)), UiFormat.decimal(SongListLogic.nps_of(info) * r, 1)]
	_numbers.tooltip_text = _numbers.text
	_numbers.mouse_filter = Control.MOUSE_FILTER_PASS
	_numbers.add_theme_font_size_override("font_size", 21 if bpm_text.length() > 5 else 25)
	var peak := UiFormat.decimal(info.density.peak_nps * r, 1) if info.density != null else "—"
	var mania := info.mode == BeatmapData.Mode.MANIA
	var cells := [
		bpm_text + " BPM", UiFormat.mm_ss(DensityGraphMath.real_time(info.duration_ms, r)),
		"OD " + UiFormat.decimal(info.overall_difficulty, 1), "HP " + UiFormat.decimal(info.hp_drain, 1),
		UiFormat.decimal(SongListLogic.nps_of(info) * r, 1) + " NPS", "Picco " + peak,
		"%d %s" % [info.object_count, "note" if mania else "oggetti"], "%d lunghe" % info.hold_count if mania else ""
	]
	var settings := _preview_settings()
	settings.scoring_mode = Settings.scoring_mode as PlaySettings.ScoringMode
	var od := settings.od_override if settings.od_override >= 0 else info.overall_difficulty
	var hp := settings.hp_override if settings.hp_override >= 0 else info.hp_drain
	var windows := ManiaHitWindows.make(od, settings) as HitWindows
	var caption := "4K"
	if not mania:
		windows = TaikoHitWindows.make(od, settings)
		caption = "Tamburo · OD effettivo " + UiFormat.decimal(TaikoHitWindows.adjusted_od(od, settings), 1)
	_window_hint.text = "Originali · %s · %s\n%s · GREAT ±%s ms" % [cells[2], cells[3], caption, UiFormat.decimal(windows.window(Judgement.Type.GREAT) / r, 2)]
	for j in 2:
		var caption_value := ("OD " if j == 0 else "HP ") + UiFormat.decimal(od if j == 0 else hp, 1)
		_edit_buttons[j].text = caption_value + " ±"
		_edit_labels[j].text = caption_value
	for i in cells.size():
		var l := _values[i]
		if l == null:
			continue
		l.text = cells[i]
		l.tooltip_text = l.text
		l.add_theme_font_size_override("font_size", 18 if l.text.length() > 13 or not mania else 22)
	_refresh_range_caption()


func _fill_best(info: BeatmapInfo) -> void:
	for c in _best_box.get_children():
		c.queue_free()
	var best := Game.best_scores(info.osu_path, 2147483647, int(info.mode))
	if best.is_empty():
		_best_box.add_child(Ui.label("Nessun punteggio: sii il primo!", "MutedLabel"))
		return
	for i in best.size():
		var r: PlayResult = best[i]
		var extra: String = GradeStyle.mods_text(r.mods)
		if not is_equal_approx(r.rate, 1.0):
			extra += " " + UiFormat.rate(r.rate)
		if r.custom_od:
			extra += " OD " + UiFormat.decimal(r.chart_od, 1)
		var caption := "%s   %s   %s   %s" % [r.grade, UiFormat.score(r.score), UiFormat.percent(r.accuracy), extra]
		if r.guest_name != "":
			caption += "\n" + r.guest_name + " · " + r.guest_datetime
		var button := Ui.button(caption, _show_record.bind(r), "GhostButton", 64)
		button.clip_text = true
		button.tooltip_text = caption
		_best_box.add_child(button)


func _show_record(result: PlayResult) -> void:
	if is_instance_valid(_history):
		return
	_history = ResultsScreen.new()
	_history.historical = result
	_history.z_index = 40
	var focus := get_viewport().gui_get_focus_owner()
	if focus != null:
		focus.release_focus()
		_history.tree_exited.connect(func() -> void:
			if is_instance_valid(focus) and focus.is_inside_tree():
				focus.grab_focus())
	add_child(_history)


# ------------------------------------------------------------------ caricamento anteprima

func _process(_delta: float) -> void:
	if _icons.active != null:
		_poll_icons()
	if _search_due > 0 and Time.get_ticks_usec() >= _search_due:
		_refresh_list()
	elif _queries.active != null:
		_poll_query()
	if _candidate_slot < 0 and _current != null and _load_due_usec > 0 and Time.get_ticks_usec() >= _load_due_usec:
		_load_due_usec = 0
		_loader.request(_current)
	if _candidate_slot < 0 and _loader.queue.active != null and _loader.poll() and _current != null and _loader.ready(_current):
		_apply_loaded(_current)
	_flush_seek(false)
	_update_preview_time()


func _apply_loaded(info: BeatmapInfo) -> void:
	_beatmap = _loader.maps.get_value(info.osu_path) as BeatmapData
	_bind_preview()
	if _beatmap != null:
		var b: BeatmapData = _beatmap
		_graph.bpm_at = func(t: float) -> float: return b.bpm_at(t)
	var start: float = info.safe_preview_time_ms()
	if info.audio_path != "" and info.audio_path == _loaded_audio_path and (_clock.is_playing() or _clock.is_paused()):
		# Stesso audio (altra difficoltà dello stesso set): la musica continua senza interruzioni.
		_apply_clock_settings()
		_sync_pause()
		return
	_clock.stop()
	var stream: AudioStream = _loader.audio.get_value(info.audio_path) as AudioStream if info.audio_path != "" else null
	_clock.load_stream(stream)
	_loaded_audio_path = info.audio_path if stream != null else ""
	_apply_clock_settings()
	# L'anteprima passa da MusicService: se nell'hub suonava questa canzone si continua dallo
	# stesso punto (niente ripartenza dal PreviewTime), altrimenti la musica dell'hub sfuma mentre
	# l'anteprima entra (crossfade).
	var continue_ms: float = MusicService.take_over(info.audio_path if stream != null else "")
	start += _clock.judge_offset_ms()
	if continue_ms >= 0.0:
		start = continue_ms
	if _pending_seek >= 0.0:
		start = _pending_seek + _clock.judge_offset_ms()
		_pending_seek = -1.0
	_clock.play(start)
	if _resume_paused:
		_clock.pause()
	_resume_paused = false
	_sync_pause()
	if stream == null and info.audio_path != "":
		UiToast.show_on(self, "Audio non trovato: anteprima senza suono", Palette.ACCENT_GOLD)


func _apply_clock_settings() -> void:
	var s: PlaySettings = _preview_settings()
	_clock.set_rate(ModSystem.effective_rate(s), not ModSystem.changes_pitch(s))
	_clock.set_volume_linear(Settings.music_volume)
	Settings.apply_offsets_to(_clock, _current.osu_path if _current != null else "")


func _restart_preview() -> void:
	if _current != null and _beatmap != null:
		var start: float = _loop_a if _practice and _loop_a >= 0 else _current.safe_preview_time_ms()
		_clock.play(start + _clock.judge_offset_ms())


## A ogni frame: tempo dell'anteprima = posizione del dito sul grafico (se trascina) o orologio.
func _update_preview_time() -> void:
	if _current == null:
		return
	var t: float
	var clock_active: bool = _clock.is_playing() or _clock.is_paused()
	if (_graph.is_dragging() and not _graph.range_mode) or _beatmap == null or not clock_active:
		t = _graph.playhead_ms
	else:
		t = _clock.time_ms()
		var end_ms: float = float(_current.duration_ms) + 1500.0
		if _practice and _loop_b > _loop_a and _loop_a >= 0.0:
			end_ms = _loop_b
		# Anteprima in loop: arrivati alla fine (o a B in pratica) si riparte.
		if _clock.is_playing() and t >= end_ms:
			_restart_preview()
			t = _clock.time_ms()
		_graph.set_playhead(t)
	if _preview_col.is_visible_in_tree() and _beatmap != null:
		_preview.set_time(_clock.visual_time_at(t))


# ------------------------------------------------------------------ scrubbing

func _on_scrubbed(t: float) -> void:
	_pending_seek = t
	if _expanded and _beatmap != null:
		_preview.set_time(_clock.visual_time_at(t))


func _on_scrub_ended(t: float) -> void:
	_pending_seek = t
	_flush_seek(true)


## Esegue il seek in attesa al massimo ogni 40 ms (niente scricchiolii durante il trascinamento).
func _flush_seek(force: bool) -> void:
	if _pending_seek < 0.0 or _beatmap == null:
		return
	var now: int = Time.get_ticks_usec()
	if not force and now - _last_seek_usec < SEEK_DEBOUNCE_USEC:
		return
	_last_seek_usec = now
	if _clock.is_playing() or _clock.is_paused():
		_clock.seek(_pending_seek + _clock.judge_offset_ms())
	elif _beatmap != null:
		_clock.play(_pending_seek + _clock.judge_offset_ms())
	_pending_seek = -1.0


func _on_range_selected(a: float, b: float) -> void:
	_loop_a = a
	_loop_b = b
	_graph.set_loop(a,b)
	_refresh_range_caption()
	# Il segnale scrub_ended conferma la posizione una sola volta.


func _refresh_range_caption() -> void:
	if not _practice:
		return
	if _loop_a < 0 or _loop_b <= _loop_a:
		_graph_caption.text = "Pratica · trascina sul grafico per selezionare A–B"
		return
	var rate := _effective_rate()
	_graph_caption.text = "A  %s      B  %s     ·     trascina per cambiare" % [
		UiFormat.mm_ss(DensityGraphMath.real_time(_loop_a, rate)),
		UiFormat.mm_ss(DensityGraphMath.real_time(_loop_b, rate))]


func _sync_pause() -> void:
	_pause_button.text = "Riprendi" if _clock.is_paused() else "Pausa"
	_pause_button.disabled = _beatmap == null
	if _expanded:
		_preview.set_paused_icon(_clock.is_paused())


func _on_preview_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
		_toggle_pause()


func _toggle_pause() -> void:
	if _clock.is_paused():
		_clock.resume()
	elif _clock.is_playing():
		_clock.pause()
	_sync_pause()


func _on_practice_toggled(on: bool) -> void:
	_graph_caption.visible = on
	_practice = on
	_graph.range_mode = on
	if on:
		_refresh_range_caption()
	else:
		_loop_a = -1.0
		_loop_b = -1.0
		_graph.set_loop(-1.0, -1.0)
		_graph_caption.text = "Trascina sul grafico per scorrere la mappa"


# ------------------------------------------------------------------ mod e rate

func _preview_settings() -> PlaySettings:
	var s := PlaySettings.new()
	s.mods = _mods.duplicate()
	s.custom_rate = _custom_rate
	_apply_difficulty(s)
	s.keep_pitch = Settings.keep_pitch
	# Il moltiplicatore mostrato dipende dalla modalità di punteggio scelta dall'utente.
	s.scoring_mode = Settings.scoring_mode as PlaySettings.ScoringMode
	return s


func _effective_rate() -> float:
	return ModSystem.effective_rate(_preview_settings())


func _visual_mods() -> Array[int]:
	var out: Array[int] = []
	for m in _mods:
		if m in VISUAL_MODS:
			out.append(m)
	return out


func _change_rate(steps: int) -> void:
	_set_rate(UiFormat.step_rate(_custom_rate, steps))


func _set_rate(r: float) -> void:
	_custom_rate = r
	_update_rate_ui()


func _update_rate_ui() -> void:
	var eff: float = _effective_rate()
	_rate_label.text = UiFormat.rate(_custom_rate)
	_rate_label.add_theme_color_override("font_color", Palette.TEXT_PRIMARY if is_equal_approx(_custom_rate, 1.0) else Palette.ACCENT_GOLD)
	_graph.rate = eff
	_preview.rate = eff
	_graph.queue_redraw()
	_list.rate = eff
	_list.queue_redraw()
	_fill_stats()
	if _current != null and (_clock.is_playing() or _clock.is_paused()):
		_apply_clock_settings()


func _current_mode() -> int:
	return int(_current.mode) if _current != null else BeatmapData.Mode.MANIA


func _open_mods() -> void:
	_rebuild_mod_rows()
	_drawer.open()


## Una riga per mod disponibile nella modalità della mappa selezionata.
func _rebuild_mod_rows() -> void:
	for c in _drawer.content.get_children():
		c.queue_free()
	var mode: int = _current_mode()
	for d in ModSystem.definitions():
		if not mode in (d["modes"] as Array):
			continue
		var id: int = int(d["id"])
		var row := Button.new()
		row.toggle_mode = true
		row.button_pressed = id in _mods
		row.custom_minimum_size = Vector2(0, 66)
		row.focus_mode = Control.FOCUS_ALL
		row.theme_type_variation = "ChipButton"
		row.add_theme_stylebox_override("normal", UiTheme.box(Palette.SURFACE_CARD, Palette.BORDER, 1, 12))
		var line := Ui.hbox(12)
		line.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		line.offset_left = 12
		line.offset_right = -12
		line.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(line)
		var acr := Ui.badge(String(d["acronym"]), Palette.ACCENT_MANIA if id != ModId.Id.AUTOPLAY else Palette.ACCENT_GOLD)
		acr.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		acr.custom_minimum_size.x = 44
		line.add_child(acr)
		var texts := Ui.vbox(0)
		texts.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		texts.mouse_filter = Control.MOUSE_FILTER_IGNORE
		Ui.expand(texts)
		var n := Ui.label(String(d["name"]))
		n.mouse_filter = Control.MOUSE_FILTER_IGNORE
		texts.add_child(n)
		var desc := Ui.label(String(d["description"]), "SmallLabel")
		desc.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		desc.clip_text = true
		desc.mouse_filter = Control.MOUSE_FILTER_IGNORE
		texts.add_child(desc)
		line.add_child(texts)
		var mult: float = ModSystem.mod_multiplier(mode as BeatmapData.Mode, id, Settings.scoring_mode as PlaySettings.ScoringMode)
		var ml := Ui.mono("×" + UiFormat.decimal(mult, 2), 15,
				Palette.ACCENT_GOLD if mult > 1.0 else (Palette.TEXT_MUTED if mult == 1.0 else Palette.ACCENT_DON))
		ml.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		line.add_child(ml)
		row.toggled.connect(func(on: bool) -> void: _on_mod_toggled(id, on))
		row.set_meta("mod_id", id)
		_drawer.content.add_child(row)
	_drawer.content.add_child(Ui.button("Togli tutte le mod", _clear_mods))


func _clear_mods() -> void:
	_mods.clear()
	_sync_mod_rows()
	_on_mods_changed()


func _on_mod_toggled(id: int, on: bool) -> void:
	if on and not id in _mods:
		# Le mod incompatibili (in entrambe le direzioni) vengono tolte, con un avviso.
		var removed: PackedStringArray = []
		var incompatible: Array = ModSystem.definition(id).get("incompatible", [])
		for m in _mods.duplicate():
			var other: Array = ModSystem.definition(m).get("incompatible", [])
			if m in incompatible or id in other:
				_mods.erase(m)
				removed.append(String(ModSystem.definition(m).get("name", "?")))
		_mods.append(id)
		if not removed.is_empty():
			UiToast.show_on(self, "Tolta perché incompatibile: " + ", ".join(removed), Palette.ACCENT_GOLD)
	elif not on:
		_mods.erase(id)
	_sync_mod_rows()
	_on_mods_changed()


func _sync_mod_rows() -> void:
	for row in _drawer.content.get_children():
		if row is Button and row.has_meta("mod_id"):
			(row as Button).set_pressed_no_signal(int(row.get_meta("mod_id")) in _mods)


func _on_mods_changed() -> void:
	_update_mods_ui()
	_update_rate_ui()
	_preview.set_visual_mods(_visual_mods())


func _update_mods_ui() -> void:
	# Le mod non disponibili nella modalità corrente non contano (es. Specchio sul Tamburo).
	var mode: int = _current_mode()
	var s: PlaySettings = _preview_settings()
	s.mods = _active_mods_for_mode(mode)
	var mult: float = ModSystem.score_multiplier(mode as BeatmapData.Mode, s)
	var acr: String = GradeStyle.mods_text(_active_mods_for_mode(mode))
	_mods_button.text = "Mod" if acr == "" else "Mod ×%s" % UiFormat.decimal(mult, 2)
	_mods_button.tooltip_text = "Modificatori: " + (acr if acr != "" else "nessuno")
	_mods_button.add_theme_color_override("font_color", Palette.TEXT_PRIMARY if acr == "" else Palette.ACCENT_GOLD)
	_drawer_multiplier.text = "×" + UiFormat.decimal(mult, 2)


func _active_mods_for_mode(mode: int) -> Array[int]:
	var out: Array[int] = []
	for m in _mods:
		if mode in (ModSystem.definition(m).get("modes", []) as Array):
			out.append(m)
	return out


# ------------------------------------------------------------------ gioca / navigazione

func _on_play() -> void:
	if _candidate_slot >= 0:
		return
	if _play_button.disabled:
		return
	if _current == null:
		UiToast.show_on(self, "Scegli prima un brano", Palette.ACCENT_DON)
		return
	var info: BeatmapInfo = _current
	Game.select(info)
	var s: PlaySettings = Settings.make_play_settings(info.osu_path)
	_apply_difficulty(s)
	s.mods = _active_mods_for_mode(int(info.mode))
	s.custom_rate = _custom_rate
	if _practice:
		s.practice = true
		var a: float = _loop_a if _loop_a >= 0.0 else float(info.first_object_ms)
		var b: float = _loop_b if _loop_b > a else float(info.duration_ms)
		s.loop_start_ms = int(a)
		s.loop_end_ms = int(b)
	Game.play_settings = s
	Game.library_return = _snapshot()
	# La mappa già caricata per l'anteprima evita un secondo parsing.
	if _beatmap != null and _beatmap.osu_path == info.osu_path:
		Game.selected_beatmap = _beatmap
	_clock.stop()
	Router.goto(Router.GAMEPLAY)


func _restore_skin_view() -> void:
	var state := Game.library_return
	if not state.is_empty():
		# La card cambia il brano, non le impostazioni della sessione.
		_mods = state.mods.duplicate()
		_custom_rate = state.rate
	if not _requested_path.is_empty():
		Game.library_return = {}
		# La richiesta del lettore prevale anche su un filtro incompatibile.
		var requested := Library.find_by_path(_requested_path)
		if requested == null or (_filter_mode != SongListLogic.FILTER_ALL and requested.mode != _filter_mode):
			_filter_mode = SongListLogic.FILTER_ALL
			_mark_tab(0)
		return
	if state.is_empty():
		return
	_resume = state
	_filter_mode = state.get("mode", _filter_mode)
	_mark_tab([SongListLogic.FILTER_ALL, BeatmapData.Mode.MANIA, BeatmapData.Mode.TAIKO].find(_filter_mode))
	_pack_key = state.pack
	_remember = state.remember.duplicate()
	_list.opened = state.opened.duplicate()
	_list.remembered = state.difficulties.duplicate()
	_search.text = state.query
	_band.select(state.band)
	_practice_button.button_pressed = state.practice


func _finish_return() -> void:
	# Solo il proprietario di questa istantanea può consumarla.
	if is_same(Game.library_return, _resume):
		Game.library_return = {}
	_resume = {}


func _restore_page(state: Dictionary, path: String) -> void:
	if state.path != path:
		return
	_page(state.page)
	_restore_navigation.call_deferred(state, path)


func _restore_navigation(state: Dictionary, path: String) -> void:
	if _current == null or _current.osu_path != path or _queries.active != null:
		return
	if state.page == 2 and _list.visible:
		_list.restore_scroll(state.scroll)
	elif state.page == 1 and _grid_scroll.visible:
		_grid_scroll.scroll_vertical = state.grid_scroll
	if state.focus and _skin_button.is_visible_in_tree():
		_skin_button.grab_focus()


func _snapshot() -> Dictionary:
	var position := _pending_seek
	var paused := _resume_paused
	if _current.audio_path == _loaded_audio_path and (_clock.is_playing() or _clock.is_paused()):
		if position < 0:
			position = _clock.time_ms()
		paused = _clock.is_paused()
	return {
		"path": _current.osu_path, "modified": _current.modified_time, "pack": _pack_key,
		"remember": _remember.duplicate(), "page": 2 if _list.visible else (1 if _grid_scroll.visible else 0),
		"scroll": _list.scroll_position(), "grid_scroll": _grid_scroll.scroll_vertical,
		"opened": _list.opened.duplicate(), "difficulties": _list.remembered.duplicate(),
		"focus": _skin_button.has_focus(),
		"query": _search.text, "mode": _filter_mode, "band": _band.selected, "expanded": _expanded,
		"mods": _mods.duplicate(), "rate": _custom_rate, "practice": _practice,
		"a": _loop_a, "b": _loop_b, "paused": paused, "position": position
	}


func _on_skin() -> void:
	# Rientro rapido: il catalogo può essere ancora sul worker. Conservare
	# la selezione in attesa anche se questa scena riceve un ultimo callback.
	Game.library_return = _snapshot() if _current != null else _resume.duplicate()
	SettingsScreen.initial_tab = SettingsScreen.TAB_SKIN
	_leave_preview()
	Router.goto(Router.SETTINGS)


func _leave_preview() -> void:
	# La coda musicale può avanzare senza cambiare la selezione manuale.
	if _current != null:
		Game.library_return = _snapshot()
		# Una ricerca ancora in corso non deve nascondere la chart al rientro.
		if _queries.active != null or _search_due > 0:
			Game.library_return.merge(_published_filters, true)
	_menu_track = _current
	if _current != null and _current.audio_path == _loaded_audio_path:
		if _clock.is_playing() or _clock.is_paused():
			# Il lettore riprende dalla posizione audio, senza offset di giudizio.
			_menu_position = maxf(0.0, _clock.raw_time_ms())
	_clock.stop()


func handle_back() -> bool:
	if is_instance_valid(_history):
		return _history.handle_back()
	if _candidate_slot >= 0 or _seeking:
		_cancel_browse()
		return true
	if _difficulty_editor.is_open:
		_difficulty_editor.close_drawer()
		return true
	if _records.is_open:
		_records.close_drawer()
		return true
	if _drawer.is_open:
		_drawer.close_drawer()
		return true
	if _page_head.visible:
		if _list.visible and _list.close_group():
			return true
		_page(0)
		return true
	if _expanded:
		_toggle_preview()
		return true
	_leave_preview()
	Router.goto(Router.HUB, false)
	return true


## Scorciatoie da tastiera in `_input`: le frecce altrimenti sposterebbero solo il focus
## tra i pulsanti. Se si sta scrivendo nella ricerca, Spazio e Invio restano al campo di testo.
func _input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed) or _difficulty_editor.is_open or _drawer.is_open or _records.is_open or _play_button.disabled:
		return
	var typing: bool = get_viewport().gui_get_focus_owner() is LineEdit
	match (event as InputEventKey).keycode:
		KEY_DOWN:
			if _grid_scroll.visible:
				return
			_list.move_selection(1)
		KEY_UP:
			if _grid_scroll.visible:
				return
			_list.move_selection(-1)
		KEY_ENTER, KEY_KP_ENTER:
			if event.is_echo() or typing or _grid_scroll.visible or get_viewport().gui_get_focus_owner() is BaseButton:
				return
			if not _list.visible or not _list.toggle_current():
				_on_play()
		KEY_SPACE:
			if event.is_echo() or typing or get_viewport().gui_get_focus_owner() is BaseButton:
				return
			_toggle_pause()
		_:
			return
	get_viewport().set_input_as_handled()


func _exit_tree() -> void:
	# Musica: tornando all'hub prosegue la canzone dell'anteprima da dove era arrivata.
	MusicService.release_exclusive(MusicService.Owner.SONG_SELECT, _menu_track, _menu_position)
	for queue in [_queries, _loader.queue, _icons]:
		var job: RefCounted = queue.detach()
		if job != null:
			Library.retire_job(job)
	if _clock != null:
		_clock.stop()
	_loader.reset()


func _on_before_photo() -> void:
	var action: String = String(user_args().get("azione", ""))
	match action:
		"griglia":
			_page(1)
		"lista":
			_page(2)
		"anteprima":
			_toggle_preview()
		"mod":
			_mods = [ModId.Id.DOUBLE_TIME, ModId.Id.HIDDEN]
			_on_mods_changed()
			_open_mods()
		"pratica":
			_toggle_preview()
			_practice_button.button_pressed = true
			if _current != null:
				var a: float = _current.first_object_ms + (_current.duration_ms - _current.first_object_ms) * 0.3
				_on_range_selected(a, a + (_current.duration_ms - _current.first_object_ms) * 0.25)
				_on_scrub_ended(a)
		"scorri":
			_graph.show_tooltip_at(0.62)
		"rate":
			_set_rate(1.25)
			_graph.show_tooltip_at(0.4)
