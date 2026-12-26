## Cinque posizioni virtuali, indipendenti dalla dimensione della libreria.
extends Control

signal chosen(index: int)
signal thumbnail_ready
signal opened
signal browsing(slot: int)
const Job := preload("res://src/ui/logic/cover_job.gd")
const CoverPlaceholder := preload("res://src/ui/logic/cover_placeholder.gd")
const Atlas := CoverPlaceholder.ATLAS
## Lato delle miniature per le righe della lista.
const THUMB := 128
## Le copertine del carosello si caricano tutte alla grandezza che hanno al centro: scorrendo non si
## vede mai una versione sgranata. Limiti del lato in pixel.
const SHARP_MIN := 384
const SHARP_MAX := 1024
const SHARP_BYTES := 96 * 1024 * 1024
const SHARP_BYTES_MOBILE := 48 * 1024 * 1024
const BLEND_SEC := 0.22
var _direction := 1
## Copertine nitide, tenute in memoria finché c'è spazio.
var _detail := LruCache.new(64, SHARP_BYTES_MOBILE if OS.has_feature("mobile") else SHARP_BYTES)
var _edge := 0
var _wanted := {}
var _halo := StyleBoxFlat.new()
var _candidate := -1
var _candidate_info: BeatmapInfo
var _selected: BeatmapInfo
var labels: Array[String] = []
var charts: Array[BeatmapInfo] = []
## Slot → difficoltà da mostrare, cioè l'ultima scelta in quel brano. Senza, vale la prima del set.
var resolve: Callable
var artwork := false
var covers: Dictionary = {}
var index := 0
var cursor := 0.0
var _origin := 0.0
var _start := Vector2.ZERO
var _held := false
var _drag := false
var _velocity := 0.0
var _last := 0
var _snap: Tween
## Miniature delle righe. Un valore nullo segna un'immagine mancante o rovinata.
var _cache := LruCache.new(256, 24 * 1024 * 1024)
## Copertina che sta uscendo quando cambia la difficoltà dello stesso brano.
var _leaving: Texture2D
var _blend: float = 1.0
var _blend_tween: Tween
var _queue := preload("res://src/ui/logic/latest_job.gd").new()
var _todo: Array[String] = []
var _rows: Array[String] = []


func begin_rows() -> void:
	_rows.clear()


func thumbnail(info: BeatmapInfo) -> Texture2D:
	var path := _cover_path(info)
	if path == "":
		return null
	if _cache.has(path):
		return _cache.get_value(path) as Texture2D
	if _detail.has(path):
		return _detail.get_value(path) as Texture2D
	if not _rows.has(path):
		_rows.append(path)
		set_process(true)
	return null


func _ready() -> void:
	_halo.draw_center = false
	_halo.shadow_size = 18
	clip_contents = true
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	focus_mode = Control.FOCUS_ALL
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	set_process(false)
	focus_entered.connect(queue_redraw)
	focus_exited.connect(queue_redraw)
	resized.connect(_check_edge)
	get_window().size_changed.connect(_check_edge)


func count() -> int:
	return charts.size() if artwork else labels.size()


func select(i: int, selected: BeatmapInfo = null) -> void:
	if _snap != null:
		_snap.kill()
	_held = false
	var before: BeatmapInfo = _info(index) if artwork and index >= 0 and index < count() and _candidate < 0 else null
	_candidate = -1
	_candidate_info = null
	_selected = selected
	var same_slot: bool = index == i
	index = clampi(i, 0, maxi(0, count() - 1))
	_change_cover(before if same_slot else null)
	cursor = index
	queue_redraw()
	if artwork:
		_plan(index)


func _info(i: int) -> BeatmapInfo:
	if _candidate == i:
		return _candidate_info
	if index == i and _selected != null:
		return _selected
	return resolve.call(i) as BeatmapInfo if resolve.is_valid() else charts[i]


func _cover_path(info: BeatmapInfo) -> String:
	# Nei set in cui ogni difficoltà è un brano a sé, ognuna ha il proprio sfondo: vale quello.
	# La copertina comune serve alle mappe senza immagine o con il file mancante.
	var own: String = info.background_path
	if own != "" and not _is_broken(own):
		return own
	return covers.get(SongListLogic.set_key(info), own)


func _texture_of(path: String) -> Texture2D:
	var tex := _detail.get_value(path) as Texture2D
	return tex if tex != null else _cache.get_value(path) as Texture2D


## Stesso brano, altra difficoltà: la copertina vecchia resta finché la nuova è pronta, poi sfuma.
func _change_cover(before: BeatmapInfo) -> void:
	if _blend_tween != null:
		_blend_tween.kill()
	_blend_tween = null
	_leaving = null
	_blend = 1.0
	if not artwork or before == null or _selected == null or SongListLogic.set_key(before) != SongListLogic.set_key(_selected):
		return
	var path := _cover_path(_selected)
	if path.is_empty() or path == _cover_path(before):
		return
	_leaving = _texture_of(_cover_path(before))
	_blend = 0.0 if _leaving != null else 1.0
	_reveal(path)


func _reveal(path: String) -> void:
	if _leaving == null or _blend_tween != null or _selected == null or _cover_path(_selected) != path:
		return
	if _texture_of(path) == null:
		if _cache.has(path):  # nessuna immagine: niente da sfumare
			_leaving = null
		return
	_blend_tween = create_tween()
	_blend_tween.tween_method(func(v: float) -> void:
		_blend = v
		queue_redraw(), 0.0, 1.0, BLEND_SEC)
	_blend_tween.tween_callback(func() -> void:
		_leaving = null
		_blend_tween = null)


## Pixel veri dello schermo occupati dalla copertina al centro.
func _sharp_edge() -> int:
	var pixels: float = _step() * 1.04 * get_global_transform_with_canvas().get_scale().x * get_viewport().get_final_transform().get_scale().x
	return clampi(ceili(pixels / 64.0) * 64, SHARP_MIN, SHARP_MAX)


## Se il riquadro cresce (finestra ingrandita, telefono ruotato) le copertine vanno rilette.
func _check_edge() -> void:
	if not artwork or not is_inside_tree() or size.x < 2.0 or _sharp_edge() <= _edge:
		return
	_edge = _sharp_edge()
	Job.strip_edge = _edge
	_detail.clear()
	if count() > 0:
		_plan(_candidate if _candidate >= 0 else index)
	queue_redraw()


func _is_broken(path: String) -> bool:
	return _cache.has(path) and _cache.get_value(path) == null


func _plan(center: int) -> void:
	_todo.clear()
	_wanted.clear()
	if _edge == 0:
		_edge = _sharp_edge() if is_inside_tree() else SHARP_MIN
	# Non più di quante ne stiano in memoria, altrimenti si scaccerebbero a vicenda.
	var room: int = maxi(3, floori(_detail.max_bytes / (_edge * _edge * 4.0 * 1.34)) - 1)
	# Prima il centro e i due vicini, poi gli altri nella direzione del gesto.
	for offset in [0, 1, -1, 2, -2, 3, 4, 5, -3, 6, 7, 8, -4, -5]:
		if _wanted.size() >= room:
			break
		var pos := _position(center + int(offset) * _direction)
		if pos < 0:
			continue
		var path := _cover_path(_info(pos))
		if path.is_empty() or _wanted.has(path):
			continue
		_wanted[path] = true
		if _detail.has(path):
			_detail.get_value(path)  # resta fra le più recenti
		elif not _is_broken(path):
			_todo.append(path)
	set_process(_queue.active != null or not _rows.is_empty() or not _todo.is_empty())


func browse(slot: int, info: BeatmapInfo, from_slider: bool) -> void:
	if from_slider:
		if _snap != null:
			_snap.kill()
		_held = false
		cursor = slot
	if slot == _candidate and info == _candidate_info:
		return
	var prev := _candidate if _candidate >= 0 else index
	_direction = 1 if slot > prev else -1
	if not from_slider and count() > 2 and absi(slot - prev) > count() / 2:
		_direction *= -1
	_candidate = slot
	_candidate_info = info
	_plan(slot)
	queue_redraw()


func _process(_delta: float) -> void:
	# Al massimo una copertina per fotogramma: anche la copia verso la scheda grafica ha un costo.
	var job: Job = _queue.poll()
	if job != null:
		_store(job)
	if _queue.active != null:
		return
	if not _todo.is_empty():
		_queue.submit(Job.new(_todo.pop_front(), _edge, true))
	elif not _rows.is_empty():
		_queue.submit(Job.new(_rows.front(), THUMB, true))
	else:
		set_process(false)


func _store(job: Job) -> void:
	var sharp: bool = job.edge > THUMB
	if sharp and job.edge < _edge:
		return  # il riquadro è cresciuto nel frattempo: _check_edge l'ha già rimessa in coda
	_todo.erase(job.path)
	if job.image == null:
		_cache.put(job.path, null)
	else:
		(_detail if sharp else _cache).put(job.path, ImageTexture.create_from_image(job.image), job.image.get_data_size())
	if _rows.has(job.path):
		_rows.erase(job.path)
		thumbnail_ready.emit()
	if job.image == null and artwork and count() > 0:
		_plan(_candidate if _candidate >= 0 else index)  # subentra la copertina del set
	if _selected != null:
		_reveal(_cover_path(_selected))
	queue_redraw()


func _exit_tree() -> void:
	var work := _queue.detach()
	if work != null:
		Library.retire_job(work)


func _position(i: int) -> int:
	if artwork and count() > 2:
		return posmod(i, count())
	return i if i >= 0 and i < count() else -1


func _step() -> float:
	return maxf(1, minf(size.y * 0.96, size.x * 0.52) * 0.94 if artwork else size.x * 0.38)


func _move(value: float) -> void:
	cursor = value
	if artwork:
		var slot := _position(roundi(cursor))
		if slot >= 0 and slot != _candidate:
			browsing.emit(slot)
	queue_redraw()


func _settle(target: int) -> void:
	if count() == 0:
		return
	if _snap != null:
		_snap.kill()
	if not artwork or count() <= 2:
		target = clampi(target, 0, count() - 1)
	_snap = create_tween()
	_snap.tween_method(_move, cursor, float(target), 0.16).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_snap.tween_callback(func() -> void:
		_snap = null
		var i := _position(target)
		if i >= 0:
			select(i)
			chosen.emit(i))


func _gui_input(event: InputEvent) -> void:
	if count() == 0:
		return
	if event is InputEventKey and event.pressed:
		if event.keycode in [KEY_LEFT, KEY_RIGHT]:
			_settle(roundi(cursor) + (1 if event.keycode == KEY_RIGHT else -1))
			accept_event()
		return
	if event is InputEventMouseButton:
		if event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			_settle(roundi(cursor) + (1 if event.button_index == MOUSE_BUTTON_WHEEL_DOWN else -1))
		elif event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				if _snap != null:
					_snap.kill()
				grab_focus()
				_start = event.position
				_origin = cursor
				_held = true
				_drag = false
				_velocity = 0.0
				_last = Time.get_ticks_usec()
			elif _held:
				_held = false
				if _drag:
					var v := _velocity if Time.get_ticks_usec() - _last < 90000 else 0.0
					_settle(roundi(cursor + clampf(v * 0.14, -3, 3)))
				else:
					var dx: float = event.position.x - _center_x()
					if absf(dx) < _step() * (0.50 if artwork else 0.41):
						# Un tap può interrompere lo snap prima del callback chosen.
						var slot := _position(roundi(cursor))
						if slot < 0:
							return
						if slot != index or _candidate >= 0:
							chosen.emit(slot)
							if index != slot:
								return
						if cursor != float(index):
							select(index, _selected)
						opened.emit()
					else:
						_settle(roundi(cursor) + signi(roundi(dx)))
		accept_event()
	elif event is InputEventMouseMotion and _held:
		var dx: float = _start.x - event.position.x
		if not _drag and absf(dx) < 8:
			return
		_drag = true
		var now := Time.get_ticks_usec()
		var value := _origin + dx / _step()
		if not artwork or count() <= 2:
			value = clampf(value, 0, count() - 1)
		_velocity = lerpf(_velocity, (value - cursor) / maxf(0.008, (now - _last) / 1e6), 0.6)
		_last = now
		_move(value)
		accept_event()


func _center_x() -> float:
	var center := size.x * 0.5
	if artwork or labels.is_empty() or cursor >= 2.0:
		return center
	# Il primo pack non ha un vicino a sinistra. Allinea anche il bersaglio del tap.
	var font := get_theme_font("font", "MoonTitle")
	var width := minf(_step() * 0.81, font.get_string_size(labels[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 30).x)
	var first := 26.0 + width * 0.5
	# Non compensare interamente il trascinamento col movimento del centro.
	return lerpf(minf(center, first), center, clampf(cursor * 0.5, 0.0, 1.0))


func _draw() -> void:
	if count() == 0:
		return
	var mid := size * 0.5
	mid.x = _center_x()
	if not artwork:
		draw_line(Vector2(5, 10), Vector2(5, size.y - 10), Color(Palette.MIST, 0.5), 1)
	var step := _step()
	for offset in [-2, 2, -1, 1, 0]:
		var raw := roundi(cursor) + int(offset)
		var i := _position(raw)
		if i < 0:
			continue
		var distance := raw - cursor
		var weight := 1.0 - minf(absf(distance), 1.0)
		var x := mid.x + distance * step
		if artwork:
			var side := step * (0.82 + 0.22 * weight)
			var rect := Rect2(Vector2(x, mid.y) - Vector2.ONE * side * 0.5, Vector2.ONE * side)
			_draw_cover(rect, i, weight)
		else:
			var font := get_theme_font("font", "MoonTitle")
			var fs := roundi(23 + weight * 7)
			var width := step * 0.81
			var color := Palette.MIST.lerp(Palette.LAVENDER, weight)
			draw_string(font, Vector2(x - width * 0.5, mid.y + fs * 0.34), labels[i], HORIZONTAL_ALIGNMENT_CENTER, width, fs, color)
			if weight > 0.1:
				var half := minf(width, font.get_string_size(labels[i], HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x) / 2
				draw_line(Vector2(x-half,size.y-3),Vector2(x+half,size.y-3),Color(color,weight),3)
	for direction in [-1, 1]:
		if _position(roundi(cursor) + int(direction)) < 0:
			continue
		var p := mid + Vector2(direction * (mid.x - 32 if artwork else step * 0.46), 0)
		var arm := float(direction) * (12 if artwork else 7)
		var points := PackedVector2Array([p+Vector2(-arm*0.5,-absf(arm)),p+Vector2(arm*0.5,0),p+Vector2(-arm*0.5,absf(arm))])
		draw_polyline(points, Color(Palette.NIGHT,0.5), 7, true)
		draw_polyline(points, Palette.MOONLIGHT, 4 if artwork else 3, true)
	if has_focus():
		draw_rect(Rect2(Vector2.ONE*2,size-Vector2.ONE*4), Palette.LAVENDER,false,2)


func _draw_cover(rect: Rect2, i: int, weight: float) -> void:
	var info := _info(i)
	var path := _cover_path(info)
	var tex := _texture_of(path)
	var leaving: Texture2D = _leaving if i == index and _candidate < 0 else null
	var light := lerpf(0.73, 1.0, weight)
	if leaving != null:
		_draw_square(leaving, rect, Color(light, light, light))
	if tex == null:
		if leaving != null:
			pass
		elif path.is_empty() or _is_broken(path):
			_draw_placeholder(rect, info, light)
		else:
			draw_rect(rect, Color(Palette.NIGHT, 0.32))
	else:
		_draw_square(tex, rect, Color(light, light, light, _blend if leaving != null else 1.0))
	if weight > 0.1:
		# Alone sfumato attorno alla copertina: un solo stile riusato, niente cornici a gradini.
		_halo.shadow_color = Color(Palette.LAVENDER, weight * 0.22)
		draw_style_box(_halo, rect)
		draw_rect(rect, Color(Palette.IVORY, 0.82 * weight), false, 2)


func _draw_square(tex: Texture2D, rect: Rect2, tone: Color) -> void:
	var side := minf(tex.get_width(), tex.get_height())
	draw_texture_rect_region(tex, rect, Rect2((tex.get_size() - Vector2.ONE * side) / 2, Vector2.ONE * side), tone)


func _draw_placeholder(rect: Rect2, info: BeatmapInfo, light: float) -> void:
	# Stessi valori della partita: vedi CoverPlaceholder.
	draw_texture_rect_region(Atlas, rect, CoverPlaceholder.region(info), CoverPlaceholder.tint(info, light))
