## Lista brani "virtualizzata": disegna in `_draw()` solo le righe visibili, quindi resta
## fluida anche con centinaia/migliaia di mappe (niente un nodo per riga).
## Righe: intestazione del set (titolo, artista, modalità) + una card per ogni difficoltà.
## Scorrimento con dito/mouse (con inerzia) e rotella; tocco = seleziona; tocco sulla
## difficoltà già selezionata = `item_activated` (avvia la partita).
class_name SongListView
extends Control

signal item_selected(info: BeatmapInfo)
signal item_activated(info: BeatmapInfo)

const Catalog := preload("res://src/ui/logic/song_catalog.gd")
const DIFF_INDENT := 22.0
const DRAG_THRESHOLD := 10.0

## Rate attuale: NPS e durata mostrati già scalati (NPS × rate, durata ÷ rate).
var rate: float = 1.0

var _layout := Catalog.Layout.new([])
var _geometry: Catalog.Geometry = _layout
var opened: Dictionary = {}
var remembered: Dictionary = {}
var _selected_key := ""
var _scroll: float = 0.0
var _velocity: float = 0.0
var _selected_path: String = ""

var _pressing: bool = false
var _drag_moved: bool = false
var _press_pos: Vector2 = Vector2.ZERO
var _last_drag_y: float = 0.0
var _last_drag_usec: int = 0

var _font: Font
var _mono: Font
const Covers := preload("res://src/ui/widgets/library_strip.gd")
const CoverPlaceholder := preload("res://src/ui/logic/cover_placeholder.gd")
var thumbnails: Covers
var _sb_header: StyleBoxFlat
var _sb_diff: StyleBoxFlat
var _sb_selected: StyleBoxFlat


func _ready() -> void:
	clip_contents = true
	focus_mode = Control.FOCUS_ALL
	mouse_filter = Control.MOUSE_FILTER_STOP
	_font = UiTheme.default_font()
	_mono = UiTheme.mono_font()
	_sb_header = UiTheme.box(Color(Palette.OCEAN,0.64), Color(Palette.MIST,0.40), 1, 4)
	_sb_diff = UiTheme.box(Color(Palette.NIGHT,0.40), Color.TRANSPARENT, 0, 0)
	_sb_selected = UiTheme.box(Color(Palette.LAVENDER,0.16), Palette.LAVENDER, 2, 4)
	resized.connect(func() -> void:
		_clamp_scroll()
		queue_redraw())


## Nuovi gruppi (da SongListLogic.build). La selezione resta se la mappa è ancora presente.
func set_groups(groups: Array[Dictionary]) -> void:
	set_layout(Catalog.Layout.new(groups))


func set_layout(layout: Catalog.Layout) -> void:
	_layout = layout
	_geometry = layout.project(opened)
	_pressing = false
	_velocity = 0.0
	if not layout.index.has(_selected_path):
		_selected_path = ""
	_clamp_scroll()
	queue_redraw()


func is_empty() -> bool:
	return _layout.charts.is_empty()


func selected_path() -> String:
	return _selected_path


func visible_infos() -> Array[BeatmapInfo]:
	return _layout.charts.duplicate()


func select_path(path: String, notify: bool = false, scroll_to: bool = true) -> bool:
	var i: int = _layout.index.get(path, -1)
	if i < 0:
		return false
	_selected_path = path
	var info := _layout.charts[i]
	_selected_key = SongListLogic.set_key(info)
	remembered[_selected_key] = path
	if scroll_to:
		ensure_visible(_geometry.chart_row(i))
	queue_redraw()
	if notify:
		item_selected.emit(_layout.charts[i])
	return true


func move_selection(delta: int) -> void:
	if is_empty():
		return
	var cur: int = _layout.index.get(_selected_path, -1)
	if cur >= 0 and visible and opened.has(_selected_key):
		var adjacent := cur + delta
		if adjacent >= 0 and adjacent < _layout.charts.size() and _layout.slot_of[adjacent] == _layout.slot_of[cur]:
			select_path(_layout.charts[adjacent].osu_path, true)
			return
	var slot := clampi(_layout.slot_of[cur] + delta, 0, _layout.slots.size() - 1) if cur >= 0 else 0
	select_path(_layout.preferred(slot, remembered).osu_path, true)


func toggle_group(key: String) -> void:
	if not opened.erase(key):
		opened[key] = true
	_geometry = _layout.project(opened)
	_velocity = 0.0
	_clamp_scroll()
	queue_redraw()


func toggle_current() -> bool:
	var i: int = _layout.index.get(_selected_path, -1)
	if i < 0:
		return false
	toggle_group(_selected_key)
	ensure_visible(_geometry.chart_row(i))
	return true


func close_group() -> bool:
	if opened.has(_selected_key):
		return toggle_current()
	var keys := opened.keys()
	keys.reverse()
	for key in keys:
		if _layout.by_folder.has(key):
			toggle_group(key)
			return true
	return false


func center_selected() -> void:
	var i: int = _layout.index.get(_selected_path, -1)
	if i >= 0:
		var row := _geometry.chart_row(i)
		restore_scroll(_geometry.offset(row) - (size.y - _geometry.row_height(row)) * 0.5)


func ensure_visible(row_index: int) -> void:
	var top := _geometry.offset(row_index) - Catalog.HEADER_H - Catalog.ROW_GAP
	var bottom := _geometry.offset(row_index) + _geometry.row_height(row_index) + 8.0
	if top < _scroll:
		_scroll = top
	elif bottom > _scroll + size.y:
		_scroll = bottom - size.y
	_velocity = 0.0
	_clamp_scroll()
	queue_redraw()


func scroll_position() -> float:
	return _scroll


func restore_scroll(value: float) -> void:
	_scroll = value
	_clamp_scroll()
	queue_redraw()


func _clamp_scroll() -> void:
	_scroll = clampf(_scroll, 0.0, maxf(0.0, _geometry.height - size.y))


# ------------------------------------------------------------------ input

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			_scroll_by(-90.0 * mb.factor if mb.factor > 0.0 else -90.0)
			accept_event()
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			_scroll_by(90.0 * mb.factor if mb.factor > 0.0 else 90.0)
			accept_event()
		elif mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_pressing = true
				_drag_moved = false
				_press_pos = mb.position
				_last_drag_y = mb.position.y
				_last_drag_usec = Time.get_ticks_usec()
				_velocity = 0.0
				grab_focus()
			elif _pressing:
				_pressing = false
				if not _drag_moved:
					_tap(mb.position)
			accept_event()
	elif event is InputEventMouseMotion and _pressing:
		var mm: InputEventMouseMotion = event
		if not _drag_moved and mm.position.distance_to(_press_pos) > DRAG_THRESHOLD:
			_drag_moved = true
		if _drag_moved:
			var dy: float = mm.position.y - _last_drag_y
			var now: int = Time.get_ticks_usec()
			var dt: float = maxf(0.001, (now - _last_drag_usec) / 1000000.0)
			# Velocità per l'inerzia: media mobile per non dipendere da un singolo evento.
			_velocity = lerpf(_velocity, -dy / dt, 0.4)
			_last_drag_y = mm.position.y
			_last_drag_usec = now
			_scroll_by(-dy)
		accept_event()


func _scroll_by(dy: float) -> void:
	_scroll += dy
	_clamp_scroll()
	queue_redraw()


func _process(delta: float) -> void:
	# Inerzia dopo il rilascio del dito: la lista continua e rallenta dolcemente.
	if _pressing or absf(_velocity) < 5.0:
		if not _pressing:
			_velocity = 0.0
		return
	_scroll_by(_velocity * delta)
	_velocity *= pow(0.04, delta)
	if _scroll <= 0.0 or _scroll >= _geometry.height - size.y:
		_velocity = 0.0


func _tap(pos: Vector2) -> void:
	var ri: int = _row_at(pos.y + _scroll)
	if ri < 0:
		return
	var entry := _geometry.entry(ri)
	var info: BeatmapInfo
	if entry < 0:
		var list: Array[BeatmapInfo] = _layout.groups[-1 - entry]["infos"]
		if list.is_empty():
			return
		info = list[0]
		if pos.x < 68.0:
			toggle_group(SongListLogic.set_key(info))
			return
		info = _layout.preferred(_layout.slot_of[_layout.index[info.osu_path]], remembered)
	else:
		info = _layout.charts[entry]
	if info.osu_path == _selected_path and not SongListLogic.is_etterna(info):
		item_activated.emit(info)
		return
	select_path(info.osu_path, true, false)


## Indice della riga alla coordinata y del contenuto (ricerca binaria), -1 se nello spazio vuoto.
func _row_at(y: float) -> int:
	var lo: int = 0
	var hi: int = _geometry.row_count() - 1
	while lo <= hi:
		var mid: int = (lo + hi) / 2
		if y < _geometry.offset(mid):
			hi = mid - 1
		elif y > _geometry.offset(mid) + _geometry.row_height(mid):
			lo = mid + 1
		else:
			return mid
	return -1


func _first_visible_row() -> int:
	var lo: int = 0
	var hi: int = _geometry.row_count() - 1
	var ans: int = _geometry.row_count()
	while lo <= hi:
		var mid: int = (lo + hi) / 2
		if _geometry.offset(mid) + _geometry.row_height(mid) >= _scroll:
			ans = mid
			hi = mid - 1
		else:
			lo = mid + 1
	return ans


# ------------------------------------------------------------------ disegno

func _draw() -> void:
	if thumbnails != null:
		thumbnails.begin_rows()
	if _geometry.row_count() == 0:
		draw_string(_font, Vector2(0, size.y * 0.4), "Nessun brano trovato", HORIZONTAL_ALIGNMENT_CENTER, size.x, 20, Palette.TEXT_MUTED)
		draw_string(_font, Vector2(0, size.y * 0.4 + 30), "Cambia la ricerca o importa un pacchetto .osz", HORIZONTAL_ALIGNMENT_CENTER, size.x, 15, Palette.TEXT_MUTED)
		return
	var w: float = size.x - 10.0  # spazio a destra per l'indicatore di scorrimento
	var i: int = _first_visible_row()
	while i < _geometry.row_count():
		var entry := _geometry.entry(i)
		var y := _geometry.offset(i) - _scroll
		if y > size.y:
			break
		if entry < 0:
			_draw_header(Rect2(0, y, w, Catalog.HEADER_H), _layout.groups[-1 - entry])
		else:
			_draw_diff(Rect2(DIFF_INDENT, y, w - DIFF_INDENT, Catalog.DIFF_H), _layout.charts[entry])
		i += 1
	# Indicatore di scorrimento (solo visivo: si scorre trascinando la lista).
	if _geometry.height > size.y:
		var bar_h: float = maxf(40.0, size.y * size.y / _geometry.height)
		var bar_y: float = (_scroll / (_geometry.height - size.y)) * (size.y - bar_h)
		draw_rect(Rect2(size.x - 5, bar_y, 4, bar_h), Color(Palette.TEXT_MUTED, 0.4))


func _draw_header(rect: Rect2, g: Dictionary) -> void:
	var active: bool = _selected_key == g.key
	draw_style_box(_sb_selected if active else _sb_header, rect)
	var infos: Array[BeatmapInfo] = g["infos"]
	var first: BeatmapInfo = infos[0] if not infos.is_empty() else null
	var mode_c: Color = Ui.mode_color(first.mode) if first != null else Palette.ACCENT_MANIA
	draw_rect(Rect2(rect.position.x + 1, rect.position.y + 10, 4, rect.size.y - 20), mode_c)
	# Badge delle modalità presenti nel set, a destra.
	var modes: Dictionary = {}
	for info in infos:
		modes[Ui.mode_name(info.mode, info.key_count)] = Ui.mode_color(info.mode)
	var bx: float = rect.end.x - 12.0
	for name in modes:
		var tw: float = _font.get_string_size(name, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x + 16
		bx -= tw
		var br := Rect2(bx, rect.position.y + 17, tw, 26)
		draw_style_box(UiTheme.box(Color(modes[name], 0.15), modes[name], 1, 8), br)
		draw_string(_font, Vector2(br.position.x + 8, br.position.y + 18), name, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, modes[name])
		bx -= 6.0
	var tx: float = rect.position.x + 18
	var center := rect.position + Vector2(35, 31)
	var points := PackedVector2Array([Vector2(-5,-9), Vector2(4,0), Vector2(-5,9)])
	for i in points.size():
		points[i] = center + points[i].rotated(PI / 2 if opened.has(g.key) else 0.0)
	draw_polyline(points, Palette.LAVENDER, 3.0, true)
	tx += 50
	var count := "%d diff." % infos.size()
	draw_string(_font, Vector2(bx - 102, rect.position.y + 37), count, HORIZONTAL_ALIGNMENT_RIGHT, 96, 17, Palette.MIST)
	bx -= 106
	if thumbnails != null and first != null:
		var texture := thumbnails.thumbnail(first)
		if texture != null:
			var side := minf(texture.get_width(), texture.get_height())
			var crop := Rect2((texture.get_size() - Vector2.ONE * side) / 2, Vector2.ONE * side)
			draw_texture_rect_region(texture, Rect2(tx, rect.position.y + 7, 48, 48), crop)
		else:
			# Senza immagine (o ancora in caricamento) la stessa copertina procedurale della
			# striscia: altrimenti resta un buco tra la freccia e il titolo.
			draw_texture_rect_region(CoverPlaceholder.ATLAS, Rect2(tx, rect.position.y + 7, 48, 48),
					CoverPlaceholder.region(first), CoverPlaceholder.tint(first))
		tx += 60
	var avail: float = bx - tx - 8.0
	draw_string(_font, Vector2(tx, rect.position.y + 27), _fit(String(g["title"]), avail, 19, _font), HORIZONTAL_ALIGNMENT_LEFT, -1, 19, Palette.TEXT_PRIMARY)
	draw_string(_font, Vector2(tx, rect.position.y + 50), _fit(String(g["artist"]), avail, 14, _font), HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Palette.TEXT_MUTED)


func _draw_diff(rect: Rect2, info: BeatmapInfo) -> void:
	var selected: bool = info.osu_path == _selected_path
	draw_style_box(_sb_selected if selected else _sb_diff, rect)
	var nps: float = SongListLogic.nps_of(info) * rate
	# Pallino colorato: intensità relativa (10 NPS medi = rosso pieno).
	var c: Color = DensityGraphMath.intensity_color(nps / 10.0)
	draw_circle(Vector2(rect.position.x + 20, rect.get_center().y), 7.0, c)
	var stats: String = "%s NPS  %s  %d BPM" % [UiFormat.decimal(nps, 1),
			UiFormat.mm_ss(DensityGraphMath.real_time(info.duration_ms, rate)), roundi(info.bpm_dominant * rate)]
	var sw: float = _mono.get_string_size(stats, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
	draw_string(_mono, Vector2(rect.end.x - sw - 14, rect.position.y + 33), stats, HORIZONTAL_ALIGNMENT_LEFT, -1, 14,
			Palette.TEXT_PRIMARY if selected else Palette.TEXT_MUTED)
	var tx: float = rect.position.x + 38
	var avail: float = rect.end.x - sw - 28 - tx
	var name: String = info.version if info.version != "" else "(senza nome)"
	draw_string(_font, Vector2(tx, rect.position.y + 34), _fit(name, avail, 17, _font), HORIZONTAL_ALIGNMENT_LEFT, -1, 17,
			Palette.LAVENDER if selected else Palette.TEXT_PRIMARY)


## Accorcia il testo con "…" finché entra in `max_w` pixel.
func _fit(text: String, max_w: float, fs: int, font: Font) -> String:
	if max_w <= 10.0:
		return ""
	if font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x <= max_w:
		return text
	var lo: int = 0
	var hi: int = text.length()
	while lo < hi:
		var mid: int = (lo + hi + 1) / 2
		if font.get_string_size(text.left(mid) + "…", HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x <= max_w:
			lo = mid
		else:
			hi = mid - 1
	return text.left(lo) + "…"
