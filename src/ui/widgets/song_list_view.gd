## Lista brani "virtualizzata": disegna in `_draw()` solo le righe visibili, quindi resta
## fluida anche con centinaia/migliaia di mappe (niente un nodo per riga).
## v0.7: righe = intestazioni di gruppo (pacchetto o set, CHIUSE di default) + mappe dei gruppi
## aperti, in un array piatto costruito da SongListLogic.flatten. Tocco sull'intestazione =
## apri/chiudi; tocco su una mappa = seleziona; tocco sulla mappa già selezionata =
## `item_activated` (avvia la partita). Scorrimento con dito/mouse (con inerzia) e rotella.
class_name SongListView
extends Control

signal item_selected(info: BeatmapInfo)
signal item_activated(info: BeatmapInfo)

## Altezze minime comode al tocco: intestazione ≥ 56 px, mappa ≥ 48 px.
const HEADER_H := 62.0
const DIFF_H := 54.0
const ROW_GAP := 6.0
const GROUP_GAP := 14.0
const DIFF_INDENT := 22.0
const DRAG_THRESHOLD := 10.0

## Rate attuale: NPS e durata mostrati già scalati (NPS × rate, durata ÷ rate).
var rate: float = 1.0

## Gruppi aperti dall'utente (group_id → true). Vuoto all'inizio: tutto chiuso. Vive quanto la
## schermata (non si salva tra una sessione e l'altra).
var expanded_groups: Dictionary = {}
## Aperture/chiusure fatte durante la ricerca attuale: si buttano quando la ricerca cambia, così
## svuotando la ricerca torna lo stato di `expanded_groups`.
var _search_overrides: Dictionary = {}
var _search_query: String = ""

var _groups: Array[SongGroup] = []
var _rows: Array[SongRow] = []
## Coordinata y (nel contenuto) dell'inizio di ogni riga: serve alla ricerca binaria.
var _tops: PackedFloat32Array = PackedFloat32Array()
## osu_path → indice del gruppo, per trovare (e aprire) il gruppo di una mappa al volo.
var _group_of_path: Dictionary = {}
var _chart_count: int = 0
var _content_h: float = 0.0
var _scroll: float = 0.0
var _velocity: float = 0.0
var _selected_path: String = ""
## Riga con il "focus" della tastiera: può essere un'intestazione (che NON carica nessuna mappa).
## Si ricorda per chiave ("h:" + id gruppo oppure osu_path) perché gli indici cambiano a ogni apertura.
var _focus_key: String = ""
var _focus_row: int = -1

var _pressing: bool = false
var _drag_moved: bool = false
var _press_pos: Vector2 = Vector2.ZERO
var _last_drag_y: float = 0.0
var _last_drag_usec: int = 0

var _font: Font
var _mono: Font
var _sb_header: StyleBoxFlat
var _sb_header_focus: StyleBoxFlat
var _sb_diff: StyleBoxFlat
var _sb_selected: StyleBoxFlat


func _ready() -> void:
	clip_contents = true
	focus_mode = Control.FOCUS_ALL
	mouse_filter = Control.MOUSE_FILTER_STOP
	_font = UiTheme.default_font()
	_mono = UiTheme.mono_font()
	_sb_header = UiTheme.box(Palette.SURFACE_CARD, Palette.BORDER, 1, Palette.CORNER_RADIUS)
	_sb_header_focus = UiTheme.box(Palette.SURFACE_ELEVATED, Palette.ACCENT_MANIA, 2, Palette.CORNER_RADIUS)
	_sb_diff = UiTheme.box(Palette.SURFACE_CARD.lerp(Palette.BG_CANVAS, 0.35), Palette.BORDER, 1, 10)
	_sb_selected = UiTheme.box(Palette.SURFACE_ELEVATED, Palette.ACCENT_MANIA, 2, 10)
	resized.connect(func() -> void:
		_clamp_scroll()
		queue_redraw())


## Nuovi gruppi (da SongListLogic.build_from_search). `query` è il testo della ricerca: se non è
## vuoto i gruppi con risultati si aprono da soli; quando cambia, le scelte fatte durante la
## ricerca precedente si dimenticano. La selezione resta se la mappa è ancora presente.
func set_groups(groups: Array[SongGroup], query: String = "") -> void:
	var q: String = query.strip_edges()
	if q != _search_query:
		_search_overrides.clear()
		_search_query = q
	_groups = groups
	_group_of_path.clear()
	_chart_count = 0
	for gi in groups.size():
		for info in groups[gi].infos:
			_group_of_path[info.osu_path] = gi
			_chart_count += 1
	_rebuild_rows()


## Chiude tutti i gruppi (anche quelli aperti dalla ricerca).
func collapse_all() -> void:
	expanded_groups.clear()
	_search_overrides.clear()
	for g in _groups:
		if _search_active():
			_search_overrides[g.id] = false
	_rebuild_rows()


func is_empty() -> bool:
	return _chart_count == 0


## Numero di mappe nella lista (anche quelle nei gruppi chiusi).
func chart_count() -> int:
	return _chart_count


func selected_path() -> String:
	return _selected_path


## Mappe nelle righe visibili (gruppi aperti), nell'ordine della lista.
func visible_infos() -> Array[BeatmapInfo]:
	var out: Array[BeatmapInfo] = []
	for r in _rows:
		if not r.is_header():
			out.append(r.info)
	return out


## Tutte le mappe della lista, anche nei gruppi chiusi, nell'ordine dei gruppi.
func all_infos() -> Array[BeatmapInfo]:
	var out: Array[BeatmapInfo] = []
	for g in _groups:
		out.append_array(g.infos)
	return out


## Righe attuali (sola lettura: per test e prove).
func rows() -> Array[SongRow]:
	return _rows


func is_group_open(group_id: String) -> bool:
	for r in _rows:
		if r.is_header() and r.group.id == group_id:
			return r.expanded
	return false


## Apre o chiude un gruppo. Le righe sopra l'intestazione non si spostano, quindi
## l'intestazione resta ferma sotto il dito (nessun salto dello scorrimento).
func set_group_open(group_index: int, open: bool) -> void:
	if group_index < 0 or group_index >= _groups.size():
		return
	var g: SongGroup = _groups[group_index]
	if _search_active():
		_search_overrides[g.id] = open
	elif open:
		expanded_groups[g.id] = true
	else:
		expanded_groups.erase(g.id)
	# Chiudendo il gruppo della riga col focus, il focus passa alla sua intestazione.
	if not open and _focus_row >= 0 and _focus_row < _rows.size() and _rows[_focus_row].group_index == group_index:
		_focus_key = "h:" + g.id
	_rebuild_rows()


func toggle_group(group_index: int) -> void:
	set_group_open(group_index, not _is_open_index(group_index))


## Seleziona per percorso, aprendo il suo gruppo se è chiuso. `notify` = emetti item_selected.
## False se la mappa non c'è.
func select_path(path: String, notify: bool = false, scroll_to: bool = true) -> bool:
	if not _group_of_path.has(path):
		return false
	var gi: int = int(_group_of_path[path])
	if not _is_open_index(gi):
		set_group_open(gi, true)
	var ri: int = _row_of_path(path)
	if ri < 0:
		return false
	_selected_path = path
	_focus_key = path
	_focus_row = ri
	if scroll_to:
		ensure_visible(ri)
	queue_redraw()
	if notify:
		item_selected.emit(_rows[ri].info)
	return true


## Frecce su/giù: sposta il focus di `delta` righe visibili, intestazioni comprese.
## Su una mappa la seleziona (anteprima); su un'intestazione si ferma senza caricare nulla.
func move_focus(delta: int) -> void:
	var start: int = _focus_row
	if start < 0 and _selected_path != "":
		start = _row_of_path(_selected_path)
	_focus_to(SongListLogic.step_row(_rows, start, delta))


## Compatibilità con la v0.6 (la vecchia API spostava solo tra le mappe).
func move_selection(delta: int) -> void:
	move_focus(delta)


## True se il focus della tastiera è su un'intestazione.
func has_header_focus() -> bool:
	return _focus_row >= 0 and _focus_row < _rows.size() and _rows[_focus_row].is_header()


## Freccia destra: sull'intestazione apre il gruppo e passa alla sua prima mappa.
## False se non c'era niente da fare (focus su una mappa).
func focus_right() -> bool:
	if not has_header_focus():
		return false
	var gi: int = _rows[_focus_row].group_index
	if not _is_open_index(gi):
		set_group_open(gi, true)
	var first: int = _focus_row + 1
	if first < _rows.size() and not _rows[first].is_header():
		_focus_to(first)
	return true


## Freccia sinistra: chiude il gruppo della riga attuale e porta il focus sull'intestazione.
func focus_left() -> bool:
	var hi: int = SongListLogic.header_index_for(_rows, _focus_row)
	if hi < 0:
		return false
	var gi: int = _rows[hi].group_index
	_focus_key = "h:" + _groups[gi].id
	if _is_open_index(gi):
		set_group_open(gi, false)
	else:
		_rebuild_rows()
	ensure_visible(_focus_row)
	return true


## Invio: su un'intestazione apre il gruppo (come la freccia destra) e restituisce true;
## su una mappa restituisce false e la schermata avvia la partita.
func activate_focused() -> bool:
	return focus_right()


## Porta la riga in vista (con un po' di aria sopra: si vede anche l'intestazione del set).
func ensure_visible(row_index: int) -> void:
	if row_index < 0 or row_index >= _rows.size():
		return
	var y: float = _tops[row_index]
	var top: float = y - (HEADER_H + ROW_GAP if not _rows[row_index].is_header() else 0.0)
	var bottom: float = y + _row_h(row_index) + 8.0
	if top < _scroll:
		_scroll = top
	elif bottom > _scroll + size.y:
		_scroll = bottom - size.y
	_velocity = 0.0
	_clamp_scroll()
	queue_redraw()


func _clamp_scroll() -> void:
	_scroll = clampf(_scroll, 0.0, maxf(0.0, _content_h - size.y))


func _search_active() -> bool:
	return _search_query != ""


func _is_open_index(group_index: int) -> bool:
	if group_index < 0 or group_index >= _groups.size():
		return false
	return SongListLogic.is_group_open(_groups[group_index], group_index, expanded_groups,
			_search_active(), _search_overrides)


func _row_h(i: int) -> float:
	return HEADER_H if _rows[i].is_header() else DIFF_H


func _row_of_path(path: String) -> int:
	for i in _rows.size():
		if not _rows[i].is_header() and _rows[i].info.osu_path == path:
			return i
	return -1


## Ricostruisce le righe dai gruppi e lo stato aperto/chiuso, poi ricalcola le posizioni.
func _rebuild_rows() -> void:
	_rows = SongListLogic.flatten(_groups, expanded_groups, _search_active(), _search_overrides)
	_tops.resize(_rows.size())
	var y: float = 0.0
	for i in _rows.size():
		# Spazio in più solo dopo un gruppo aperto: le intestazioni chiuse restano compatte.
		if i > 0 and _rows[i].is_header() and not _rows[i - 1].is_header():
			y += GROUP_GAP
		_tops[i] = y
		y += _row_h(i) + ROW_GAP
	_content_h = y
	_focus_row = _row_of_key(_focus_key)
	_clamp_scroll()
	queue_redraw()


func _row_key(i: int) -> String:
	return "h:" + _rows[i].group.id if _rows[i].is_header() else _rows[i].info.osu_path


func _row_of_key(key: String) -> int:
	if key == "":
		return -1
	if key.begins_with("h:"):
		for i in _rows.size():
			if _rows[i].is_header() and "h:" + _rows[i].group.id == key:
				return i
		return -1
	return _row_of_path(key)


func _focus_to(ri: int) -> void:
	if ri < 0 or ri >= _rows.size():
		return
	if _rows[ri].is_header():
		_focus_key = _row_key(ri)
		_focus_row = ri
		ensure_visible(ri)
	else:
		select_path(_rows[ri].info.osu_path, true)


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
	var r: SongRow = _rows[ri]
	if r.is_header():
		# Tocco sull'intestazione: apre/chiude il gruppo (senza cambiare la mappa selezionata).
		_focus_key = _row_key(ri)
		toggle_group(r.group_index)
		return
	if r.info.osu_path == _selected_path:
		item_activated.emit(r.info)
		return
	select_path(r.info.osu_path, true, false)


## Indice della riga alla coordinata y del contenuto (ricerca binaria), -1 se nello spazio vuoto.
func _row_at(y: float) -> int:
	var i: int = _last_row_starting_before(y)
	if i < 0 or y > _tops[i] + _row_h(i):
		return -1
	return i


## Ultima riga che inizia prima di `y` (ricerca binaria su _tops), -1 se nessuna.
func _last_row_starting_before(y: float) -> int:
	var lo: int = 0
	var hi: int = _rows.size() - 1
	var ans: int = -1
	while lo <= hi:
		var mid: int = (lo + hi) / 2
		if _tops[mid] <= y:
			ans = mid
			lo = mid + 1
		else:
			hi = mid - 1
	return ans


func _first_visible_row() -> int:
	var i: int = _last_row_starting_before(_scroll)
	if i < 0:
		return 0
	# La riga che inizia prima del bordo superiore è visibile solo se finisce sotto di esso.
	return i if _tops[i] + _row_h(i) >= _scroll else i + 1


# ------------------------------------------------------------------ disegno

func _draw() -> void:
	if _rows.is_empty():
		draw_string(_font, Vector2(0, size.y * 0.4), "Nessun brano trovato", HORIZONTAL_ALIGNMENT_CENTER, size.x, 20, Palette.TEXT_MUTED)
		draw_string(_font, Vector2(0, size.y * 0.4 + 30), "Cambia la ricerca o importa un pacchetto .osz", HORIZONTAL_ALIGNMENT_CENTER, size.x, 15, Palette.TEXT_MUTED)
		return
	var w: float = size.x - 10.0  # spazio a destra per l'indicatore di scorrimento
	var i: int = _first_visible_row()
	while i < _rows.size():
		var r: SongRow = _rows[i]
		var y: float = _tops[i] - _scroll
		if y > size.y:
			break
		if r.is_header():
			_draw_header(Rect2(0, y, w, HEADER_H), r, i == _focus_row)
		else:
			var indent: float = DIFF_INDENT if r.group.has_header() else 0.0
			_draw_diff(Rect2(indent, y, w - indent, DIFF_H), r, i == _focus_row)
		i += 1
	# Indicatore di scorrimento (solo visivo: si scorre trascinando la lista).
	if _content_h > size.y:
		var bar_h: float = maxf(40.0, size.y * size.y / _content_h)
		var bar_y: float = (_scroll / (_content_h - size.y)) * (size.y - bar_h)
		draw_rect(Rect2(size.x - 5, bar_y, 4, bar_h), Color(Palette.TEXT_MUTED, 0.4))


func _draw_header(rect: Rect2, row: SongRow, focused: bool) -> void:
	var g: SongGroup = row.group
	draw_style_box(_sb_header_focus if focused else _sb_header, rect)
	var first: BeatmapInfo = g.infos[0] if not g.infos.is_empty() else null
	var mode_c: Color = Ui.mode_color(first.mode) if first != null else Palette.ACCENT_MANIA
	draw_rect(Rect2(rect.position.x + 1, rect.position.y + 10, 4, rect.size.y - 20), mode_c)
	# Freccia aperto/chiuso disegnata a mano (nessun glifo del font: è uguale su ogni piattaforma).
	var c: Vector2 = Vector2(rect.position.x + 22, rect.get_center().y)
	var arrow: PackedVector2Array
	if row.expanded:
		arrow = PackedVector2Array([c + Vector2(-6, -3), c + Vector2(6, -3), c + Vector2(0, 4)])
	else:
		arrow = PackedVector2Array([c + Vector2(-3, -6), c + Vector2(4, 0), c + Vector2(-3, 6)])
	draw_colored_polygon(arrow, Palette.TEXT_PRIMARY if focused else Palette.TEXT_MUTED)
	# Badge delle modalità presenti nel gruppo, a destra.
	var modes: Dictionary = {}
	for info in g.infos:
		modes[Ui.mode_name(info.mode, info.key_count)] = Ui.mode_color(info.mode)
	var bx: float = rect.end.x - 12.0
	for name in modes:
		var tw: float = _font.get_string_size(name, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x + 16
		bx -= tw
		var br := Rect2(bx, rect.position.y + 17, tw, 26)
		draw_style_box(UiTheme.box(Color(modes[name], 0.15), modes[name], 1, 8), br)
		draw_string(_font, Vector2(br.position.x + 8, br.position.y + 18), name, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, modes[name])
		bx -= 6.0
	var tx: float = rect.position.x + 36
	var avail: float = bx - tx - 8.0
	draw_string(_font, Vector2(tx, rect.position.y + 27), _fit(g.title, avail, 19, _font), HORIZONTAL_ALIGNMENT_LEFT, -1, 19, Palette.TEXT_PRIMARY)
	draw_string(_font, Vector2(tx, rect.position.y + 50), _fit(header_subtitle(g, rate), avail, 14, _font), HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Palette.TEXT_MUTED)


## Seconda riga dell'intestazione. Pacchetto: "12 mappe · 8,1–19,4 NPS"; set: "Artista · 4 difficoltà".
## NPS già moltiplicati per il rate, come nelle righe delle mappe.
static func header_subtitle(g: SongGroup, r: float = 1.0) -> String:
	var n: int = g.infos.size()
	if g.kind == SongGroup.Kind.PACK:
		var nps: String = UiFormat.decimal(g.min_nps * r, 1)
		if not is_equal_approx(g.min_nps, g.max_nps):
			nps += "–" + UiFormat.decimal(g.max_nps * r, 1)
		return "%d %s  ·  %s NPS" % [n, "mappa" if n == 1 else "mappe", nps]
	var diffs: String = "%d %s" % [n, "difficoltà"]
	return diffs if g.artist == "" else "%s  ·  %s" % [g.artist, diffs]


## Testo principale di una riga mappa: in un set basta la difficoltà, in un pacchetto (o nella
## lista piatta) serve anche il titolo del brano per capire quale canzone è.
static func chart_label(row: SongRow) -> String:
	var version: String = row.info.version if row.info.version != "" else "(senza nome)"
	if row.group != null and row.group.kind == SongGroup.Kind.SET:
		return version
	return "%s  [%s]" % [row.info.display_title(), version]


func _draw_diff(rect: Rect2, row: SongRow, focused: bool) -> void:
	var info: BeatmapInfo = row.info
	var selected: bool = info.osu_path == _selected_path
	draw_style_box(_sb_selected if selected or focused else _sb_diff, rect)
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
	draw_string(_font, Vector2(tx, rect.position.y + 34), _fit(chart_label(row), avail, 17, _font), HORIZONTAL_ALIGNMENT_LEFT, -1, 17,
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
