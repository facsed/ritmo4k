## Song Select: layout bipartito (docs/SPEC.md "Song Select Avanzato").
## Sinistra: ricerca istantanea, chip modalità, ordinamento, anteprima live (renderer del
## gameplay in sola lettura) e grafico di densità scorribile. Destra: lista brani
## virtualizzata raggruppata per set e barra azioni (MOD, RATE, SKIN, PRATICA, GIOCA).
##
## Prevenzione dei bug storici dell'anteprima:
## - la mappa completa e l'audio si caricano in un thread (WorkerThreadPool): la UI non si blocca;
## - ogni selezione incrementa un "token": i caricamenti arrivati tardi per una mappa non più
##   selezionata finiscono in cache ma NON toccano l'anteprima (niente sfarfallio);
## - cache LRU di 15 mappe e 15 stream audio: scorrendo la lista la memoria resta limitata;
## - il seek dell'audio durante il trascinamento è "debounced" (max uno ogni 40 ms).
class_name SongSelectScreen
extends UiScreen

## Percorso .osu da selezionare all'apertura (scorciatoia "Continua" dell'hub).
static var preselect_path: String = ""

const CACHE_SIZE := 15
const SEEK_DEBOUNCE_USEC := 40_000
## Attesa prima di caricare l'anteprima: scorrendo veloce con le frecce non parte un
## caricamento per ogni mappa attraversata.
const LOAD_DELAY_USEC := 90_000
const VISUAL_MODS: Array[int] = [ModId.Id.HIDDEN, ModId.Id.FADE_IN, ModId.Id.FLASHLIGHT, ModId.Id.CONSTANT_SPEED]


## Un caricamento in background (mappa e/o audio). Il thread scrive solo qui dentro.
## L'audio importato da Godot (res://) passa invece da `ResourceLoader.load_threaded_request`,
## il canale asincrono ufficiale: chiamare `load()` da un thread del pool lascia risorse
## appese all'uscita. I file esterni (user://, mappe importate) si leggono nel thread.
class LoadJob extends RefCounted:
	var osu_path: String = ""
	var audio_path: String = ""
	var need_map: bool = false
	var need_audio: bool = false      ## audio esterno letto nel thread
	var res_request: bool = false     ## audio res:// chiesto al ResourceLoader
	var task_id: int = -1
	var beatmap: BeatmapData = null
	var stream: AudioStream = null

	func run() -> void:
		if need_map:
			beatmap = OsuParser.parse_file(osu_path)
		if need_audio and audio_path != "":
			stream = AudioLoader.load_audio(audio_path)

	## True quando sia il thread sia l'eventuale richiesta al ResourceLoader hanno finito.
	func is_done() -> bool:
		if task_id >= 0 and not WorkerThreadPool.is_task_completed(task_id):
			return false
		if res_request and ResourceLoader.load_threaded_get_status(audio_path) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			return false
		return true

	## Raccoglie i risultati (blocca se non ha finito: usato anche all'uscita dalla schermata).
	func collect() -> void:
		if task_id >= 0:
			WorkerThreadPool.wait_for_task_completion(task_id)
			task_id = -1
		if res_request:
			stream = ResourceLoader.load_threaded_get(audio_path) as AudioStream
			res_request = false
			need_audio = true


# --- stato ---
var _current: BeatmapInfo = null
var _beatmap: BeatmapData = null           ## mappa completa dell'anteprima (null finché carica)
var _loaded_audio_path: String = ""        ## audio attualmente nel SongClock
var _token: int = 0
var _applied_token: int = -1               ## ultima selezione per cui l'anteprima è stata applicata
var _load_due_usec: int = 0
var _jobs: Array[LoadJob] = []
var _map_cache := LruCache.new(CACHE_SIZE)     ## osu_path -> BeatmapData
var _audio_cache := LruCache.new(CACHE_SIZE)   ## audio_path -> AudioStream (o null se mancante)
var _mods: Array[int] = []
var _custom_rate: float = 1.0
var _practice: bool = false
var _loop_a: float = -1.0
var _loop_b: float = -1.0
var _pending_seek: float = -1.0
var _last_seek_usec: int = 0
var _skin: SkinConfig = null
var _best_cache: Dictionary = {}             ## osu_path -> Array[PlayResult]

# --- nodi ---
var _clock: SongClock
var _search: LineEdit
var _mode_chips: UiChoiceChips
var _sort: OptionButton
var _flat_toggle: Button
var _list: SongListView
var _status_label: Label
var _preview: ChartPreviewWidget
var _preview_frame: PanelContainer
var _taiko_slot: Control
var _mania_slot: Control
var _graph: ChartDensityGraph
var _graph_caption: Label
## Titolo selezionato: scorre se non entra (v0.6), non allarga mai il pannello.
var _title: MarqueeLabel
var _subtitle: Label
var _badges: HFlowContainer
## Tag della mappa (v0.6): al massimo 4 pill + "+N".
var _tags: HFlowContainer
var _stats: GridContainer
var _best_box: VBoxContainer
var _mods_button: Button
var _rate_label: Button
var _practice_button: Button
var _play_button: Button
var _drawer: UiDrawer
var _drawer_multiplier: Label
## true dopo GIOCA: uscendo non si passa la canzone all'hub.
var _leaving_to_play: bool = false
## v0.7: OD/HP scelti per la mappa selezionata (si azzerano al cambio di mappa) e il loro pannello.
var _od_hp := OdHpOverrides.new()
var _od_hp_panel: OdHpPanel = null


func _build() -> void:
	_skin = Game.skin if Game.skin != null else SkinLoader.load_by_name(Settings.skin_name)
	if Game.play_settings != null:
		_mods = Game.play_settings.mods.duplicate()
		_custom_rate = Game.play_settings.custom_rate
	_clock = SongClock.new()
	add_child(_clock)
	_clock.finished.connect(_restart_preview)

	var columns := Ui.hbox(int(UiTheme.GAP) + 4)
	Ui.expand(columns, true, true)
	body.add_child(columns)
	var left := Ui.vbox(10)
	Ui.expand(left, true, true, 0.8)
	columns.add_child(left)
	var right := Ui.vbox(10)
	Ui.expand(right, true, true, 1.0)
	columns.add_child(right)

	_build_left(left)
	_build_right(right)
	_build_drawer()

	# Segnali dell'autoload collegati a METODI (non lambda): quando la schermata viene
	# liberata Godot li scollega da solo, niente chiamate su nodi morti.
	Library.library_changed.connect(_refresh_list)
	Library.scan_started.connect(_on_scan_started)
	Library.scan_progress.connect(_on_scan_progress)
	Library.scan_finished.connect(_on_scan_finished)
	_refresh_list()
	# Cache verificata una volta per sessione (anche quando la lista dalla cache non è vuota).
	Library.verify_once()
	# Prove e foto: `-- --mappa=res://songs/.../x.osu` apre la schermata su quella mappa.
	if user_args().has("mappa"):
		preselect_path = String(user_args()["mappa"])
	_select_initial()
	_update_rate_ui()
	_update_mods_ui()


# ------------------------------------------------------------------ costruzione

func _build_left(left: VBoxContainer) -> void:
	# Riga 1: indietro + ricerca istantanea.
	var top := Ui.hbox(10)
	left.add_child(top)
	var back := Ui.button("‹", func() -> void: handle_back(), "GhostButton")
	back.custom_minimum_size = Vector2(UiTheme.BUTTON_HEIGHT, UiTheme.BUTTON_HEIGHT)
	back.add_theme_font_size_override("font_size", 30)
	back.tooltip_text = "Indietro"
	top.add_child(back)
	_search = LineEdit.new()
	_search.placeholder_text = "Cerca titolo, artista, mapper, tag…"
	_search.clear_button_enabled = true
	_search.custom_minimum_size.y = UiTheme.BUTTON_HEIGHT
	Ui.expand(_search)
	_search.text_changed.connect(func(_t: String) -> void: _refresh_list())
	top.add_child(_search)

	# Riga 2: chip modalità + ordinamento.
	var filters := Ui.hbox(10)
	left.add_child(filters)
	var mode_index: int = 0
	if Settings.song_filter_mode == BeatmapData.Mode.MANIA:
		mode_index = 1
	elif Settings.song_filter_mode == BeatmapData.Mode.TAIKO:
		mode_index = 2
	_mode_chips = UiChoiceChips.new(["Tutte", "4K", "Tamburo"], mode_index)
	_mode_chips.selected.connect(_on_mode_filter)
	filters.add_child(_mode_chips)
	filters.add_child(Ui.spacer())
	# Vista: un tocco passa da "per pacchetto/set" alla lista piatta (comoda per cercare per difficoltà).
	_flat_toggle = Ui.button("Piatta", Callable(), "ChipButton")
	_flat_toggle.toggle_mode = true
	_flat_toggle.button_pressed = Settings.song_group_mode == SongListLogic.GROUP_FLAT
	_flat_toggle.custom_minimum_size = Vector2(84, UiTheme.TOUCH_MIN)
	_flat_toggle.tooltip_text = "Lista piatta: tutte le mappe senza gruppi"
	_flat_toggle.toggled.connect(func(on: bool) -> void:
		Settings.set_value("song_group_mode", SongListLogic.GROUP_FLAT if on else SongListLogic.GROUP_PACK)
		_refresh_list())
	filters.add_child(_flat_toggle)
	_sort = OptionButton.new()
	_sort.custom_minimum_size = Vector2(150, UiTheme.TOUCH_MIN)
	# Larghezza fissa: "Giocate di recente" non deve allargare la colonna sinistra.
	_sort.fit_to_longest_item = false
	_sort.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_sort.clip_text = true
	for i in SongListLogic.SORT_LABELS.size():
		_sort.add_item(SongListLogic.SORT_LABELS[i], i)
	_sort.select(maxi(0, SongListLogic.SORT_KEYS.find(SongListLogic.normalize_sort_key(Settings.song_sort))))
	_sort.item_selected.connect(func(i: int) -> void:
		Settings.set_value("song_sort", SongListLogic.SORT_KEYS[i])
		_refresh_list())
	_sort.tooltip_text = "Ordina per"
	filters.add_child(_sort)

	# Scheda dettagli: anteprima live + informazioni.
	var detail := Ui.card("CardPanel")
	Ui.expand(detail, true, true)
	left.add_child(detail)
	var detail_col := Ui.vbox(10)
	detail.add_child(detail_col)
	_taiko_slot = Ui.vbox(0)
	_taiko_slot.custom_minimum_size.y = 130
	_taiko_slot.visible = false
	detail_col.add_child(_taiko_slot)
	var detail_row := Ui.hbox(14)
	Ui.expand(detail_row, true, true)
	detail_col.add_child(detail_row)
	_mania_slot = Ui.vbox(0)
	_mania_slot.custom_minimum_size.x = 150
	detail_row.add_child(_mania_slot)

	_preview_frame = PanelContainer.new()
	_preview_frame.add_theme_stylebox_override("panel", UiTheme.box(Palette.BG_CANVAS, Palette.BORDER, 1, 10, 2, 2))
	Ui.expand(_preview_frame, true, true)
	_preview_frame.gui_input.connect(_on_preview_input)
	_preview_frame.tooltip_text = "Tocca per mettere in pausa / riprendere l'anteprima"
	_preview = ChartPreviewWidget.new()
	_preview_frame.add_child(_preview)
	_mania_slot.add_child(_preview_frame)

	# Le informazioni stanno in uno scroll verticale e i valori delle statistiche si accorciano
	# con "…": così la loro lunghezza (es. BPM "120–180 (150)") non allarga più la colonna
	# sinistra spingendo la barra azioni fuori dallo schermo, e la scheda non "salta" tra una
	# mappa e l'altra.
	var info_scroll := ScrollContainer.new()
	info_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	Ui.expand(info_scroll, true, true)
	detail_row.add_child(info_scroll)
	var info_col := Ui.vbox(6)
	Ui.expand(info_col, true, true)
	info_scroll.add_child(info_col)
	info_scroll.resized.connect(func() -> void:
		_stats.columns = stats_columns_for(info_scroll.size.x))
	_title = MarqueeLabel.new("—", "HeaderLabel")
	info_col.add_child(_title)
	_subtitle = UiTextPolicy.title(Ui.label("", "MutedLabel"))
	info_col.add_child(_subtitle)
	# Badge e tag in righe che vanno a capo: un nome di difficoltà lunghissimo resta una pill
	# troncata (140 px) invece di allargare tutta la schermata.
	_badges = HFlowContainer.new()
	_badges.add_theme_constant_override("h_separation", 6)
	_badges.add_theme_constant_override("v_separation", 4)
	info_col.add_child(_badges)
	_tags = HFlowContainer.new()
	_tags.add_theme_constant_override("h_separation", 6)
	_tags.add_theme_constant_override("v_separation", 4)
	info_col.add_child(_tags)
	_stats = GridContainer.new()
	_stats.columns = 2
	_stats.add_theme_constant_override("h_separation", 18)
	_stats.add_theme_constant_override("v_separation", 4)
	info_col.add_child(_stats)
	info_col.add_child(Ui.label("Migliori punteggi", "SmallLabel"))
	_best_box = Ui.vbox(2)
	info_col.add_child(_best_box)

	# Grafico di densità scorribile.
	var graph_card := Ui.card("CardPanel")
	graph_card.custom_minimum_size.y = 150
	left.add_child(graph_card)
	var gcol := Ui.vbox(4)
	graph_card.add_child(gcol)
	_graph_caption = Ui.label("Trascina sul grafico per scorrere la mappa", "SmallLabel")
	gcol.add_child(_graph_caption)
	_graph = ChartDensityGraph.new()
	Ui.expand(_graph, true, true)
	_graph.scrubbed.connect(_on_scrubbed)
	_graph.scrub_ended.connect(_on_scrub_ended)
	_graph.range_selected.connect(_on_range_selected)
	gcol.add_child(_graph)


func _build_right(right: VBoxContainer) -> void:
	var head := Ui.hbox(10)
	right.add_child(head)
	head.add_child(Ui.label("Brani", "HeaderLabel"))
	_status_label = Ui.label("", "SmallLabel")
	_status_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	Ui.expand(_status_label)
	_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	head.add_child(_status_label)

	_list = SongListView.new()
	Ui.expand(_list, true, true)
	_list.item_selected.connect(_on_item_selected)
	_list.item_activated.connect(func(_i: BeatmapInfo) -> void: _on_play())
	right.add_child(_list)

	# Barra azioni: tutti pulsanti alti 64 px, comodi per i pollici.
	var bar := Ui.hbox(6)
	right.add_child(bar)
	_mods_button = Ui.button("MOD", func() -> void: _open_mods(), "", 64)
	_mods_button.custom_minimum_size.x = 100
	bar.add_child(_mods_button)
	var minus := Ui.button("−", func() -> void: _change_rate(-1), "", 64)
	minus.custom_minimum_size.x = 48
	minus.tooltip_text = "Rate −0,05"
	bar.add_child(minus)
	_rate_label = Ui.button("1,00×", func() -> void: _set_rate(1.0), "GhostButton", 64)
	_rate_label.custom_minimum_size.x = 78
	_rate_label.tooltip_text = "Rate della canzone (tocca per tornare a 1,00×)"
	_rate_label.add_theme_font_override("font", UiTheme.mono_font())
	bar.add_child(_rate_label)
	var plus := Ui.button("+", func() -> void: _change_rate(1), "", 64)
	plus.custom_minimum_size.x = 48
	plus.tooltip_text = "Rate +0,05"
	bar.add_child(plus)
	var skin := Ui.button("SKIN", _on_skin, "", 64)
	skin.custom_minimum_size.x = 76
	bar.add_child(skin)
	_practice_button = Ui.button("PRATICA", Callable(), "", 64)
	_practice_button.toggle_mode = true
	_practice_button.toggled.connect(_on_practice_toggled)
	_practice_button.custom_minimum_size.x = 104
	_practice_button.tooltip_text = "Modalità pratica: scegli la sezione A–B sul grafico"
	bar.add_child(_practice_button)
	_play_button = Ui.button("GIOCA", _on_play, "AccentButton", 64)
	_play_button.add_theme_font_size_override("font_size", 22)
	Ui.expand(_play_button)
	_play_button.custom_minimum_size.x = 96
	bar.add_child(_play_button)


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


func _on_scan_finished(_count: int) -> void:
	_refresh_list()


func _on_mode_filter(index: int) -> void:
	var values: Array[int] = [SongListLogic.FILTER_ALL, BeatmapData.Mode.MANIA, BeatmapData.Mode.TAIKO]
	Settings.set_value("song_filter_mode", values[index])
	_refresh_list()


func _refresh_list() -> void:
	# Ricerca tollerante ai refusi (Library.search_all), poi filtro di modalità, gruppi e ordinamento.
	# Le ultime partite servono solo all'ordinamento "Giocate di recente": altrimenti non si chiedono.
	var sort_key: String = SongListLogic.normalize_sort_key(Settings.song_sort)
	var last_played: Dictionary = Game.last_played_map() if sort_key == "recent" else {}
	var groups: Array[SongGroup] = SongListLogic.build_from_search(Library.search_all(_search.text),
			Settings.song_filter_mode, sort_key, Settings.song_group_mode, last_played)
	_list.set_groups(groups, _search.text)
	var n: int = _list.chart_count()
	_status_label.text = "Scansione…" if Library.is_scanning() else "%d mappe" % n
	# Se la mappa selezionata è sparita dal filtro, si passa alla prima della lista.
	# select_path apre il gruppo della mappa: svuotando la ricerca la selezione resta visibile.
	if _current != null and _list.select_path(_current.osu_path):
		return
	if n > 0:
		_list.select_path(_list.all_infos()[0].osu_path, true)


func _select_initial() -> void:
	var candidates: Array[String] = [preselect_path]
	if Game.selected_info != null:
		candidates.append(Game.selected_info.osu_path)
	candidates.append(Settings.last_played_osu)
	preselect_path = ""
	# All'apertura i gruppi sono chiusi: si apre solo quello della mappa selezionata.
	_list.collapse_all()
	for p in candidates:
		if p != "" and _list.select_path(p, true):
			return
	if not _list.is_empty() and _current == null:
		_list.select_path(_list.all_infos()[0].osu_path, true)
	elif _current != null:
		_list.select_path(_current.osu_path)


func _on_item_selected(info: BeatmapInfo) -> void:
	if _current != null and _current.osu_path == info.osu_path:
		return
	_current = info
	_sync_od_hp(info)
	_token += 1
	_load_due_usec = Time.get_ticks_usec() + LOAD_DELAY_USEC
	_beatmap = null
	_loop_a = -1.0
	_loop_b = -1.0
	_graph.set_loop(-1.0, -1.0)
	_fill_info(info)
	var taiko: bool = info.mode == BeatmapData.Mode.TAIKO
	_place_preview(taiko)
	_graph.set_density(info.density, taiko)
	_graph.fallback_bpm = info.bpm_dominant
	_graph.bpm_at = Callable()
	_graph.set_playhead(info.safe_preview_time_ms())
	_update_mods_ui()
	# Mappa e audio già in cache: anteprima immediata, senza attese né sfarfallii.
	if _is_ready(info):
		_load_due_usec = 0
		_try_apply(_token)
		return
	# Altrimenti "Caricamento…"; se cambia la canzone la musica vecchia si ferma subito.
	if info.audio_path != _loaded_audio_path:
		_clock.stop()
	_preview.set_mode(taiko)
	_preview.set_beatmap(null, _skin, _visual_mods())
	_preview.show_status("Caricamento…")


## Sposta l'anteprima nello slot giusto: colonna a sinistra per 4K, striscia in alto per il Tamburo.
func _place_preview(taiko: bool) -> void:
	var target: Control = _taiko_slot if taiko else _mania_slot
	if _preview_frame.get_parent() != target:
		_preview_frame.reparent(target, false)
	_taiko_slot.visible = taiko
	_mania_slot.visible = not taiko


## v0.6: mappa appena importata (trascinata qui o dal selettore): la si seleziona subito.
## Chiamata da ImportService a scansione finita. true se la mappa è nella lista.
func select_imported(osu_path: String) -> bool:
	Settings.last_played_osu = osu_path
	if _list == null:
		return false
	_refresh_list()
	return _list.select_path(osu_path, true)


func _fill_info(info: BeatmapInfo) -> void:
	_title.text = info.display_title()
	_subtitle.text = "%s  ·  mappa di %s" % [info.display_artist(), info.creator if info.creator != "" else "?"]
	_subtitle.tooltip_text = _subtitle.text
	for box: Container in [_badges, _tags]:
		for c in box.get_children():
			box.remove_child(c)
			c.queue_free()
	_badges.add_child(Ui.badge(Ui.mode_name(info.mode, info.key_count), Ui.mode_color(info.mode)))
	_badges.add_child(Ui.badge(info.version if info.version != "" else "—", Palette.TEXT_PRIMARY))
	var map_off: float = Settings.map_offset(info.osu_path)
	if map_off != 0.0:
		_badges.add_child(Ui.badge("offset " + UiFormat.signed_ms(map_off, 0), Palette.ACCENT_GOLD))
	for tag in info.tags.split(" ", false):
		_tags.add_child(Ui.badge(tag, Palette.TEXT_MUTED))
	UiTextPolicy.cap_flow(_tags, UiTextPolicy.TAG_MAX_VISIBLE_COUNT,
			func(n: int) -> Control: return Ui.badge("+%d" % n, Palette.TEXT_MUTED))
	_fill_stats()
	_fill_best(info)


## Statistiche (ricalcolate al cambio di rate senza riparsare: NPS × rate, durata ÷ rate).
func _fill_stats() -> void:
	for c in _stats.get_children():
		c.queue_free()
	if _current == null:
		return
	var info: BeatmapInfo = _current
	var r: float = _effective_rate()
	var bpm_text: String = str(roundi(info.bpm_dominant * r))
	if absf(info.bpm_max - info.bpm_min) > 0.5:
		bpm_text = "%d–%d (%d)" % [roundi(info.bpm_min * r), roundi(info.bpm_max * r), roundi(info.bpm_dominant * r)]
	var peak: float = info.density.peak_nps if info.density != null else 0.0
	var rows: Array = [
		["BPM", bpm_text],
		["Durata", UiFormat.mm_ss(DensityGraphMath.real_time(info.duration_ms, r))],
		["NPS medio", UiFormat.decimal(SongListLogic.nps_of(info) * r, 1)],
		["NPS picco", UiFormat.decimal(peak * r, 1)],
		["Note", "%d (lunghe %d)" % [info.object_count, info.hold_count] if info.mode == BeatmapData.Mode.MANIA else str(info.object_count)],
		["OD · HP", OdHpPanel.row_text(info.overall_difficulty, info.hp_drain, _od_hp.od_override, _od_hp.hp_override, int(info.mode))],
	]
	for row in rows:
		if String(row[0]) == "OD · HP":
			_stats.add_child(_od_hp_cell(String(row[1])))  # v0.7: riga toccabile
			continue
		var cell := Ui.hbox(8)
		Ui.expand(cell)
		var k := Ui.label(String(row[0]), "SmallLabel")
		k.custom_minimum_size.x = 82
		cell.add_child(k)
		var v := Ui.mono(String(row[1]), 16)
		v.clip_text = true
		v.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		v.tooltip_text = String(row[1])
		v.mouse_filter = Control.MOUSE_FILTER_PASS
		Ui.expand(v)
		cell.add_child(v)
		_stats.add_child(cell)


# ------------------------------------------------------------------ v0.7: OD e HP scelti

## Cambio di mappa: OD/HP tornano a quelli della mappa. Alla prima selezione dopo che la
## schermata è stata ricreata (ritorno da Risultati) si riprendono quelli dell'ultima partita,
## se è la stessa mappa: chi rigioca con OD 9 non deve reimpostarlo ogni volta.
func _sync_od_hp(info: BeatmapInfo) -> void:
	if _od_hp.map_path == "":
		var last_path: String = Game.selected_info.osu_path if Game.selected_info != null else ""
		_od_hp.restore(info.osu_path, last_path, Game.play_settings)
	else:
		_od_hp.select(info.osu_path)


## Cella "OD · HP": un pulsante alto 48 px (bersaglio touch) che apre il pannello. Se un valore
## è stato cambiato il testo passa al colore d'accento e il valore ha l'asterisco.
func _od_hp_cell(text: String) -> Control:
	var cell := Ui.hbox(8)
	Ui.expand(cell)
	var k := Ui.label("OD · HP", "SmallLabel")
	k.custom_minimum_size.x = 82
	cell.add_child(k)
	# Pulsante normale (con sfondo), non "fantasma": deve vedersi che si può toccare.
	var b := Ui.button(text, _open_od_hp, "", UiTheme.TOUCH_MIN)
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.add_theme_font_override("font", UiTheme.mono_font())
	b.add_theme_font_size_override("font_size", 16)
	var color: Color = Palette.ACCENT_GOLD if text.contains("*") else Palette.TEXT_PRIMARY
	for state in ["font_color", "font_hover_color", "font_focus_color", "font_pressed_color"]:
		b.add_theme_color_override(state, color)
	b.tooltip_text = "Precisione e vita: scegli OD e HP per la prossima partita"
	b.clip_text = true
	Ui.expand(b)
	cell.add_child(b)
	return cell


func _open_od_hp() -> void:
	if _current == null:
		return
	if _od_hp_panel == null:
		_od_hp_panel = OdHpPanel.new()
		add_child(_od_hp_panel)
		_od_hp_panel.changed.connect(_on_od_hp_changed)
	var mode: int = int(_current.mode)
	# Stesse impostazioni della partita (mod della modalità, rate, punteggio classico/moderno):
	# così la finestra in ms mostrata nel pannello è esattamente quella che si giocherà.
	var s: PlaySettings = Settings.make_play_settings(_current.osu_path)
	s.mods = _active_mods_for_mode(mode)
	s.custom_rate = _custom_rate
	_od_hp_panel.open_for(mode, _current.overall_difficulty, _current.hp_drain,
			_od_hp.od_override, _od_hp.hp_override, s, _current.source_format)


func _on_od_hp_changed(od_override: float, hp_override: float) -> void:
	_od_hp.od_override = od_override
	_od_hp.hp_override = hp_override
	_fill_stats()


## Colonne della griglia delle statistiche: due solo se c'è spazio per i valori interi.
static func stats_columns_for(width: float) -> int:
	return 2 if width >= 440.0 else 1


func _fill_best(info: BeatmapInfo) -> void:
	for c in _best_box.get_children():
		c.queue_free()
	if not _best_cache.has(info.osu_path):
		_best_cache[info.osu_path] = Game.best_scores(info.osu_path, 3)
	var best: Array = _best_cache[info.osu_path]
	if best.is_empty():
		_best_box.add_child(Ui.label("Nessun punteggio: sii il primo!", "MutedLabel"))
		return
	for i in best.size():
		var r: PlayResult = best[i]
		var row := Ui.hbox(10)
		var g := Ui.mono(r.grade, 16, GradeStyle.color(r.grade, r.mods))
		g.custom_minimum_size.x = 30
		row.add_child(g)
		row.add_child(Ui.mono(UiFormat.score(r.score), 16))
		row.add_child(Ui.mono(UiFormat.percent(r.accuracy), 16, Palette.TEXT_MUTED))
		var extra: String = GradeStyle.mods_text(r.mods)
		if not is_equal_approx(r.rate, 1.0):
			extra += " " + UiFormat.rate(r.rate)
		extra += " " + DifficultyResolver.format_od_badge(r.od_used, r.od_custom)  # v0.7: "OD 8,5"
		if extra.strip_edges() != "":
			row.add_child(Ui.label(extra.strip_edges(), "SmallLabel"))
		_best_box.add_child(row)


# ------------------------------------------------------------------ caricamento anteprima

func _process(_delta: float) -> void:
	_poll_jobs()
	if _current != null and _load_due_usec > 0 and Time.get_ticks_usec() >= _load_due_usec:
		_load_due_usec = 0
		_request_load(_current, _token)
	_flush_seek(false)
	_update_preview_time()


func _request_load(info: BeatmapInfo, token: int) -> void:
	if _is_ready(info):
		_try_apply(token)
		return
	# Non si ricarica ciò che è già in cache o in arrivo da un altro caricamento.
	var need_map: bool = not _map_cache.has(info.osu_path) and not _is_pending(info.osu_path, true)
	var need_audio: bool = info.audio_path != "" and not _audio_cache.has(info.audio_path) \
			and not _is_pending(info.audio_path, false)
	if not need_map and not need_audio:
		return  # arriverà da un job già partito: _poll_jobs applicherà l'anteprima
	var job := LoadJob.new()
	job.osu_path = info.osu_path
	job.audio_path = info.audio_path if need_audio else ""
	job.need_map = need_map
	if need_audio and ResourceLoader.exists(info.audio_path):
		job.res_request = ResourceLoader.load_threaded_request(info.audio_path) == OK
	job.need_audio = need_audio and not job.res_request
	if job.need_map or job.need_audio:
		job.task_id = WorkerThreadPool.add_task(job.run, false, "Anteprima " + info.osu_path.get_file())
	_jobs.append(job)


## True se mappa e audio della voce sono già in cache.
func _is_ready(info: BeatmapInfo) -> bool:
	return _map_cache.has(info.osu_path) and (info.audio_path == "" or _audio_cache.has(info.audio_path))


func _is_pending(path: String, is_map: bool) -> bool:
	for job in _jobs:
		if is_map and job.need_map and job.osu_path == path:
			return true
		if not is_map and job.audio_path == path and (job.need_audio or job.res_request):
			return true
	return false


## Raccoglie i caricamenti finiti e li mette in cache. L'anteprima si aggiorna solo se la
## selezione ATTUALE è pronta: i job di selezioni vecchie (token superato) restano solo in cache.
func _poll_jobs() -> void:
	var i: int = 0
	var finished: bool = false
	while i < _jobs.size():
		var job: LoadJob = _jobs[i]
		if not job.is_done():
			i += 1
			continue
		_jobs.remove_at(i)
		_store_job(job)
		finished = true
	if finished and _current != null and _is_ready(_current):
		_try_apply(_token)


func _store_job(job: LoadJob) -> void:
	job.collect()
	if job.need_map:
		_map_cache.put(job.osu_path, job.beatmap)
	if job.need_audio and job.audio_path != "":
		_cache_audio(job.audio_path, job.stream)


## Applica l'anteprima una sola volta per selezione (token).
func _try_apply(token: int) -> void:
	if token != _token or token == _applied_token or _current == null:
		return
	_applied_token = token
	_apply_loaded(_current)


func _cache_audio(path: String, stream: AudioStream) -> void:
	# Non si scarta mai lo stream che sta suonando adesso: lo si "tocca" per tenerlo recente.
	if _loaded_audio_path != "" and _audio_cache.has(_loaded_audio_path):
		_audio_cache.get_value(_loaded_audio_path)
	_audio_cache.put(path, stream)


func _apply_loaded(info: BeatmapInfo) -> void:
	_beatmap = _map_cache.get_value(info.osu_path) as BeatmapData
	var taiko: bool = info.mode == BeatmapData.Mode.TAIKO
	_preview.set_mode(taiko)
	_preview.set_beatmap(_beatmap, _skin, _visual_mods())
	if _beatmap != null:
		var b: BeatmapData = _beatmap
		_graph.bpm_at = func(t: float) -> float: return b.bpm_at(t)
	var start: float = info.safe_preview_time_ms()
	if info.audio_path != "" and info.audio_path == _loaded_audio_path and _clock.is_playing():
		# Stesso audio (altra difficoltà dello stesso set): la musica continua senza interruzioni.
		_apply_clock_settings()
		return
	_clock.stop()
	var stream: AudioStream = _audio_cache.get_value(info.audio_path) as AudioStream if info.audio_path != "" else null
	_clock.load_stream(stream)
	_loaded_audio_path = info.audio_path if stream != null else ""
	_apply_clock_settings()
	# L'anteprima passa da MusicService: se nell'hub suonava questa canzone si continua dallo
	# stesso punto (niente ripartenza dal PreviewTime), altrimenti la musica dell'hub sfuma mentre
	# l'anteprima entra (crossfade).
	var continue_ms: float = MusicService.take_over(info.audio_path if stream != null else "")
	if continue_ms >= 0.0:
		start = continue_ms
	_clock.play(start)
	_preview.set_paused_icon(false)
	if stream == null and info.audio_path != "":
		UiToast.show_on(self, "Audio non trovato: anteprima senza suono", Palette.ACCENT_GOLD)


func _apply_clock_settings() -> void:
	var s: PlaySettings = _preview_settings()
	_clock.set_rate(ModSystem.effective_rate(s), not ModSystem.changes_pitch(s))
	_clock.set_volume_linear(Settings.music_volume)
	Settings.apply_offsets_to(_clock, _current.osu_path if _current != null else "")


func _restart_preview() -> void:
	if _current != null and _beatmap != null:
		_clock.play(_current.safe_preview_time_ms())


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
		if _clock.is_playing() and t > end_ms:
			_clock.play(_loop_a if _practice and _loop_a >= 0.0 else _current.safe_preview_time_ms())
			t = _clock.time_ms()
		_graph.set_playhead(t)
	_preview.set_time(t)


# ------------------------------------------------------------------ scrubbing

func _on_scrubbed(t: float) -> void:
	_pending_seek = t
	_preview.set_time(t)


func _on_scrub_ended(t: float) -> void:
	_pending_seek = t
	_flush_seek(true)


## Esegue il seek in attesa al massimo ogni 40 ms (niente scricchiolii durante il trascinamento).
func _flush_seek(force: bool) -> void:
	if _pending_seek < 0.0:
		return
	var now: int = Time.get_ticks_usec()
	if not force and now - _last_seek_usec < SEEK_DEBOUNCE_USEC:
		return
	_last_seek_usec = now
	if _clock.is_playing() or _clock.is_paused():
		_clock.seek(_pending_seek)
	elif _beatmap != null:
		_clock.play(_pending_seek)
	_pending_seek = -1.0


func _on_range_selected(a: float, b: float) -> void:
	_loop_a = a
	_loop_b = b
	_graph_caption.text = "Pratica: sezione A %s – B %s (trascina di nuovo per cambiarla)" % [
			UiFormat.mm_ss(DensityGraphMath.real_time(a, _effective_rate())),
			UiFormat.mm_ss(DensityGraphMath.real_time(b, _effective_rate()))]
	_pending_seek = a
	_flush_seek(true)


func _on_preview_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
		_toggle_pause()


func _toggle_pause() -> void:
	if _clock.is_paused():
		_clock.resume()
		_preview.set_paused_icon(false)
	elif _clock.is_playing():
		_clock.pause()
		_preview.set_paused_icon(true)


func _on_practice_toggled(on: bool) -> void:
	_practice = on
	_graph.range_mode = on
	if on:
		_graph_caption.text = "Pratica: trascina sul grafico per scegliere la sezione A–B"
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
	s.keep_pitch = Settings.keep_pitch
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
	var key: String = "multiplier_taiko" if mode == BeatmapData.Mode.TAIKO else "multiplier_mania"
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
		var mult: float = float(d.get(key, 1.0))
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
	_mods_button.text = "MOD" if acr == "" else "MOD ×%s" % UiFormat.decimal(mult, 2)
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
	if _current == null:
		UiToast.show_on(self, "Scegli prima un brano", Palette.ACCENT_DON)
		return
	var info: BeatmapInfo = _current
	Game.select(info)
	var s: PlaySettings = Settings.make_play_settings(info.osu_path)
	s.mods = _active_mods_for_mode(int(info.mode))
	s.custom_rate = _custom_rate
	_od_hp.copy_to(s)  # v0.7: OD/HP scelti nel pannello "Precisione e vita"
	if _practice:
		s.practice = true
		var a: float = _loop_a if _loop_a >= 0.0 else float(info.first_object_ms)
		var b: float = _loop_b if _loop_b > a else float(info.duration_ms)
		s.loop_start_ms = int(a)
		s.loop_end_ms = int(b)
	Game.play_settings = s
	# La mappa già caricata per l'anteprima evita un secondo parsing.
	if _beatmap != null and _beatmap.osu_path == info.osu_path:
		Game.selected_beatmap = _beatmap
	_leaving_to_play = true  # la musica dell'hub non deve ricaricarsi durante la partita
	# v0.7: MusicService deve sapere COSA si gioca, così i Risultati fanno sentire questa canzone
	# (nella v0.6 ripartiva il brano vecchio dell'hub).
	MusicService.record_started_chart(info)
	_clock.stop()
	Router.goto(Router.GAMEPLAY)


func _on_skin() -> void:
	SettingsScreen.initial_tab = SettingsScreen.TAB_SKIN
	_hand_music_back()
	_clock.stop()
	Router.goto(Router.SETTINGS)


func handle_back() -> bool:
	if _od_hp_panel != null and _od_hp_panel.is_open:
		_od_hp_panel.close_panel()
		return true
	if _drawer.is_open:
		_drawer.close_drawer()
		return true
	_hand_music_back()
	_clock.stop()
	Router.goto(Router.HUB, false)
	return true


## Scorciatoie da tastiera in `_input`: le frecce altrimenti sposterebbero solo il focus
## tra i pulsanti. Se si sta scrivendo nella ricerca, Spazio e Invio restano al campo di testo.
func _input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed) or _drawer.is_open:
		return
	var typing: bool = get_viewport().gui_get_focus_owner() is LineEdit
	match (event as InputEventKey).keycode:
		KEY_DOWN:
			_list.move_focus(1)
		KEY_UP:
			_list.move_focus(-1)
		KEY_RIGHT:
			# Nella ricerca le frecce laterali muovono il cursore del testo.
			if typing or not _list.focus_right():
				return
		KEY_LEFT:
			if typing or not _list.focus_left():
				return
		KEY_ENTER, KEY_KP_ENTER:
			if typing:
				return
			# Invio su un'intestazione apre il gruppo; su una mappa avvia la partita.
			if not _list.activate_focused():
				_on_play()
		KEY_SPACE:
			if typing:
				return
			_toggle_pause()
		_:
			return
	get_viewport().set_input_as_handled()


## Uscendo verso un menu la canzone dell'anteprima passa a MusicService dal punto in cui era
## arrivata: l'hub (o le impostazioni) la continuano senza ripartire.
func _hand_music_back() -> void:
	if _clock != null and _current != null and (_clock.is_playing() or _clock.is_paused()) and _loaded_audio_path != "":
		MusicService.release_from_clock(_current, maxf(0.0, _clock.time_ms()))


func _exit_tree() -> void:
	# Musica: tornando all'hub prosegue la canzone dell'anteprima da dove era arrivata.
	# (v0.7: il passaggio della canzone si fa PRIMA di fermare l'orologio, in _hand_music_back;
	# qui l'orologio è già fermo e la v0.6 non passava mai niente)
	# I thread non si possono abbandonare: si aspetta la fine dei caricamenti in corso.
	for job in _jobs:
		job.collect()
	_jobs.clear()
	if _clock != null:
		_clock.stop()
	_map_cache.clear()
	_audio_cache.clear()


func _on_before_photo() -> void:
	var action: String = String(user_args().get("azione", ""))
	match action:
		"mod":
			_mods = [ModId.Id.DOUBLE_TIME, ModId.Id.HIDDEN]
			_on_mods_changed()
			_open_mods()
		"pratica":
			_practice_button.button_pressed = true
			if _current != null:
				var a: float = _current.first_object_ms + (_current.duration_ms - _current.first_object_ms) * 0.3
				_on_range_selected(a, a + (_current.duration_ms - _current.first_object_ms) * 0.25)
				_graph.set_loop(_loop_a, _loop_b)
		"scorri":
			_graph.show_tooltip_at(0.62)
		"rate":
			_set_rate(1.25)
			_graph.show_tooltip_at(0.4)
