## Lista brani "virtualizzata": disegna in `_draw()` solo le righe visibili, quindi resta
## fluida anche con centinaia/migliaia di mappe (niente un nodo per riga).
## Righe: intestazione del set (titolo, artista, modalità) + una card per ogni difficoltà.
## Scorrimento con dito/mouse (con inerzia) e rotella; tocco = seleziona; tocco sulla
## difficoltà già selezionata = `item_activated` (avvia la partita).
class_name SongListView
extends Control

signal item_selected(info: BeatmapInfo)
signal item_activated(info: BeatmapInfo)

const HEADER_H := 62.0
const DIFF_H := 54.0
const ROW_GAP := 6.0
const GROUP_GAP := 14.0
const DIFF_INDENT := 22.0
const DRAG_THRESHOLD := 10.0

## Rate attuale: NPS e durata mostrati già scalati (NPS × rate, durata ÷ rate).
var rate: float = 1.0

var _groups: Array[Dictionary] = []
## Ogni riga: { "kind": 0 intestazione | 1 difficoltà, "g": indice gruppo, "info": BeatmapInfo|null, "y": float, "h": float }
var _rows: Array[Dictionary] = []
## Righe di sole difficoltà, nell'ordine di visualizzazione (per frecce su/giù).
var _diff_rows: Array[int] = []
var _content_h: float = 0.0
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
var _sb_header: StyleBoxFlat
var _sb_diff: StyleBoxFlat
var _sb_selected: StyleBoxFlat


func _ready() -> void:
	clip_contents = true
	focus_mode = Control.FOCUS_ALL
	mouse_filter = Control.MOUSE_FILTER_STOP
	_font = UiTheme.default_font()
	_mono = UiTheme.mono_font()
	_sb_header = UiTheme.box(Palette.SURFACE_CARD, Palette.BORDER, 1, Palette.CORNER_RADIUS)
	_sb_diff = UiTheme.box(Palette.SURFACE_CARD.lerp(Palette.BG_CANVAS, 0.35), Palette.BORDER, 1, 10)
	_sb_selected = UiTheme.box(Palette.SURFACE_ELEVATED, Palette.ACCENT_MANIA, 2, 10)
	resized.connect(func() -> void:
		_clamp_scroll()
		queue_redraw())


## Nuovi gruppi (da SongListLogic.build). La selezione resta se la mappa è ancora presente.
func set_groups(groups: Array[Dictionary]) -> void:
	_groups = groups
	_rows.clear()
	_diff_rows.clear()
	var y: float = 0.0
	for gi in groups.size():
		_rows.append({"kind": 0, "g": gi, "info": null, "y": y, "h": HEADER_H})
		y += HEADER_H + ROW_GAP
		for info in (groups[gi]["infos"] as Array[BeatmapInfo]):
			_diff_rows.append(_rows.size())
			_rows.append({"kind": 1, "g": gi, "info": info, "y": y, "h": DIFF_H})
			y += DIFF_H + ROW_GAP
		y += GROUP_GAP
	_content_h = y
	_clamp_scroll()
	queue_redraw()


func is_empty() -> bool:
	return _diff_rows.is_empty()


func selected_path() -> String:
	return _selected_path


## Tutte le mappe visibili nell'ordine della lista.
func visible_infos() -> Array[BeatmapInfo]:
	var out: Array[BeatmapInfo] = []
	for ri in _diff_rows:
		out.append(_rows[ri]["info"])
	return out


## Seleziona per percorso. `notify` = emetti item_selected. False se la mappa non c'è.
func select_path(path: String, notify: bool = false, scroll_to: bool = true) -> bool:
	for ri in _diff_rows:
		var info: BeatmapInfo = _rows[ri]["info"]
		if info.osu_path == path:
			_selected_path = path
			if scroll_to:
				ensure_visible(ri)
			queue_redraw()
			if notify:
				item_selected.emit(info)
			return true
	return false


## Sposta la selezione di `delta` difficoltà (frecce della tastiera).
func move_selection(delta: int) -> void:
	if _diff_rows.is_empty():
		return
	var cur: int = -1
	for i in _diff_rows.size():
		if (_rows[_diff_rows[i]]["info"] as BeatmapInfo).osu_path == _selected_path:
			cur = i
			break
	var next: int = clampi(cur + delta, 0, _diff_rows.size() - 1) if cur >= 0 else 0
	select_path((_rows[_diff_rows[next]]["info"] as BeatmapInfo).osu_path, true)


## Porta la riga in vista (con un po' di aria sopra: si vede anche l'intestazione del set).
func ensure_visible(row_index: int) -> void:
	var r: Dictionary = _rows[row_index]
	var top: float = float(r["y"]) - HEADER_H - ROW_GAP
	var bottom: float = float(r["y"]) + float(r["h"]) + 8.0
	if top < _scroll:
		_scroll = top
	elif bottom > _scroll + size.y:
		_scroll = bottom - size.y
	_velocity = 0.0
	_clamp_scroll()
	queue_redraw()


func _clamp_scroll() -> void:
	_scroll = clampf(_scroll, 0.0, maxf(0.0, _content_h - size.y))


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
	if _scroll <= 0.0 or _scroll >= _content_h - size.y:
		_velocity = 0.0


func _tap(pos: Vector2) -> void:
	var ri: int = _row_at(pos.y + _scroll)
	if ri < 0:
		return
	var r: Dictionary = _rows[ri]
	var info: BeatmapInfo
	if int(r["kind"]) == 0:
		# Tocco sull'intestazione: prima difficoltà del set.
		var list: Array[BeatmapInfo] = _groups[int(r["g"])]["infos"]
		if list.is_empty():
			return
		info = list[0]
	else:
		info = r["info"]
	if info.osu_path == _selected_path and int(r["kind"]) == 1:
		item_activated.emit(info)
		return
	select_path(info.osu_path, true, false)


## Indice della riga alla coordinata y del contenuto (ricerca binaria), -1 se nello spazio vuoto.
func _row_at(y: float) -> int:
	var lo: int = 0
	var hi: int = _rows.size() - 1
	while lo <= hi:
		var mid: int = (lo + hi) / 2
		var r: Dictionary = _rows[mid]
		if y < float(r["y"]):
			hi = mid - 1
		elif y > float(r["y"]) + float(r["h"]):
			lo = mid + 1
		else:
			return mid
	return -1


func _first_visible_row() -> int:
	var lo: int = 0
	var hi: int = _rows.size() - 1
	var ans: int = _rows.size()
	while lo <= hi:
		var mid: int = (lo + hi) / 2
		if float(_rows[mid]["y"]) + float(_rows[mid]["h"]) >= _scroll:
			ans = mid
			hi = mid - 1
		else:
			lo = mid + 1
	return ans


# ------------------------------------------------------------------ disegno

func _draw() -> void:
	if _rows.is_empty():
		draw_string(_font, Vector2(0, size.y * 0.4), "Nessun brano trovato", HORIZONTAL_ALIGNMENT_CENTER, size.x, 20, Palette.TEXT_MUTED)
		draw_string(_font, Vector2(0, size.y * 0.4 + 30), "Cambia la ricerca o importa un pacchetto .osz", HORIZONTAL_ALIGNMENT_CENTER, size.x, 15, Palette.TEXT_MUTED)
		return
	var w: float = size.x - 10.0  # spazio a destra per l'indicatore di scorrimento
	var i: int = _first_visible_row()
	while i < _rows.size():
		var r: Dictionary = _rows[i]
		var y: float = float(r["y"]) - _scroll
		if y > size.y:
			break
		if int(r["kind"]) == 0:
			_draw_header(Rect2(0, y, w, float(r["h"])), _groups[int(r["g"])])
		else:
			_draw_diff(Rect2(DIFF_INDENT, y, w - DIFF_INDENT, float(r["h"])), r["info"])
		i += 1
	# Indicatore di scorrimento (solo visivo: si scorre trascinando la lista).
	if _content_h > size.y:
		var bar_h: float = maxf(40.0, size.y * size.y / _content_h)
		var bar_y: float = (_scroll / (_content_h - size.y)) * (size.y - bar_h)
		draw_rect(Rect2(size.x - 5, bar_y, 4, bar_h), Color(Palette.TEXT_MUTED, 0.4))


func _draw_header(rect: Rect2, g: Dictionary) -> void:
	draw_style_box(_sb_header, rect)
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
			Palette.ACCENT_MANIA if selected else Palette.TEXT_PRIMARY)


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
