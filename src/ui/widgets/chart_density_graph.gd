## Grafico di densità scorribile del Song Select (docs/SPEC.md, "Chord Density Graph").
## 4K: istogramma impilato (singole, jump, hand, quad) con colori a gradiente dalla palette.
## Tamburo: altezza = NPS, parte blu = cambi colore centro/bordo, fascia dorata = Kiai,
## tacche alla base = rulli e girandole.
## Trascinare il dito/mouse sposta subito la playhead ed emette `scrubbed(time_ms)`; sopra il
## dito compare un tooltip con mm:ss, NPS locale (× rate) e BPM. In modalità pratica il
## trascinamento seleziona invece la sezione A–B (`range_selected`).
## Tutti i tempi sono nella scala della MAPPA; il rate cambia solo i numeri mostrati.
class_name ChartDensityGraph
extends Control

signal scrub_started
signal scrubbed(time_ms: float)
signal scrub_ended(time_ms: float)
signal range_selected(a_ms: float, b_ms: float)

const LABEL_H := 18.0       ## spazio in basso per i tempi di inizio/fine
const MIN_RANGE_MS := 1000.0

var density: ChartDensityData = null
var is_taiko: bool = false
var rate: float = 1.0
var playhead_ms: float = -1.0
## Funzione t_ms -> BPM (dalla mappa caricata); se non valida si usa `fallback_bpm`.
var bpm_at: Callable = Callable()
var fallback_bpm: float = 120.0
## Sezione di pratica (-1 = nessuna).
var loop_a_ms: float = -1.0
var loop_b_ms: float = -1.0
## True = il trascinamento seleziona A–B invece di scorrere.
var range_mode: bool = false

var _dragging: bool = false
var _drag_x: float = 0.0
var _press_x: float = 0.0
var _hover_x: float = -1.0
var expanded := false:
	set(value):
		expanded = value
		queue_redraw()
var _marker := Control.new()
var _elapsed: Label
var _second := -1
var _font: Font
var _mono: Font


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	custom_minimum_size = Vector2(160, 90)
	z_index = 5  # il tooltip esce dal rettangolo verso l'alto: deve stare sopra ai vicini
	_font = UiTheme.default_font()
	_mono = UiTheme.mono_font()
	_marker.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_marker.draw.connect(_draw_marker)
	add_child(_marker)
	_elapsed = Ui.mono("", 17)
	_elapsed.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_elapsed)
	_elapsed.hide()
	mouse_exited.connect(func() -> void:
		_hover_x = -1.0
		queue_redraw())


func set_density(d: ChartDensityData, taiko: bool) -> void:
	_dragging = false
	_hover_x = -1.0
	_second = -1
	density = d
	is_taiko = taiko
	queue_redraw()


func set_playhead(t_ms: float) -> void:
	if not _dragging:
		playhead_ms = t_ms
		_move_marker()


func _move_marker() -> void:
	_marker.visible = density != null and playhead_ms >= 0.0
	_elapsed.visible = expanded and _marker.visible
	if not _marker.visible:
		return
	_marker.position.x = time_to_x(playhead_ms)
	var seconds := floori(DensityGraphMath.real_time(playhead_ms,rate) / 1000.0)
	if _elapsed.visible and _second != seconds:
		_second = seconds
		_elapsed.text = UiFormat.mm_ss(seconds * 1000.0)


func _draw_marker() -> void:
	var r := graph_rect()
	var y := r.position.y
	_marker.draw_line(Vector2(0,y),Vector2(0,r.end.y),Color("090d20cc"),5)
	_marker.draw_line(Vector2(0,y),Vector2(0,r.end.y),Palette.IVORY,2)
	_marker.draw_colored_polygon(PackedVector2Array([Vector2(0,y-6),Vector2(6,y),Vector2(0,y+6),Vector2(-6,y)]),Palette.IVORY)


func set_loop(a_ms: float, b_ms: float) -> void:
	loop_a_ms = a_ms
	loop_b_ms = b_ms
	queue_redraw()


func is_dragging() -> bool:
	return _dragging


## Mostra il tooltip come se il puntatore fosse a `ratio` (0..1) della larghezza.
## Serve alle foto di verifica e ai tutorial.
func show_tooltip_at(ratio: float) -> void:
	_hover_x = clampf(ratio, 0.0, 1.0) * size.x
	queue_redraw()


## Rettangolo dell'istogramma (sotto restano i tempi).
func graph_rect() -> Rect2:
	var top := 8 if expanded else 5
	return Rect2(0, top, size.x, maxf(10.0, size.y - (28 if expanded else LABEL_H) - top))


func start_ms() -> float:
	return float(density.start_ms) if density != null else 0.0


func end_ms() -> float:
	return float(density.end_ms) if density != null else 1.0


func x_to_time(x: float) -> float:
	return DensityGraphMath.x_to_time(x, size.x, start_ms(), end_ms())


func time_to_x(t: float) -> float:
	return DensityGraphMath.time_to_x(t, size.x, start_ms(), end_ms())


# ------------------------------------------------------------------ input

func _gui_input(event: InputEvent) -> void:
	if density == null or density.bucket_count <= 0:
		return
	# Basta il mouse: su telefono il tocco viene emulato come mouse (impostazione predefinita).
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_dragging = true
			_press_x = event.position.x
			_drag_x = event.position.x
			playhead_ms = x_to_time(_drag_x) if not range_mode else playhead_ms
			scrub_started.emit()
			if not range_mode:
				scrubbed.emit(playhead_ms)
		elif _dragging:
			_dragging = false
			_drag_x = clampf(event.position.x, 0.0, size.x)
			if not range_mode:
				playhead_ms = x_to_time(_drag_x)
			_finish_drag()
		accept_event()
		queue_redraw()
	elif event is InputEventMouseMotion:
		_hover_x = event.position.x
		if _dragging:
			_drag_x = clampf(event.position.x, 0.0, size.x)
			if not range_mode:
				playhead_ms = x_to_time(_drag_x)
				scrubbed.emit(playhead_ms)
			accept_event()
		queue_redraw()


func _finish_drag() -> void:
	if range_mode:
		var a: float = x_to_time(minf(_press_x, _drag_x))
		var b: float = x_to_time(maxf(_press_x, _drag_x))
		if b - a >= MIN_RANGE_MS:
			loop_a_ms = a
			loop_b_ms = b
			range_selected.emit(a, b)
			playhead_ms = a
		else:
			# Tocco breve in modalità pratica: sposta solo la playhead.
			playhead_ms = x_to_time(_drag_x)
			scrubbed.emit(playhead_ms)
	scrub_ended.emit(playhead_ms)


# ------------------------------------------------------------------ disegno

func _draw() -> void:
	_move_marker()
	_marker.queue_redraw()
	_elapsed.position = Vector2(0,size.y - 26)
	var r: Rect2 = graph_rect()
	draw_rect(r, Color(Palette.NIGHT, 0.14))
	if density == null or density.bucket_count <= 0 or density.layers.is_empty():
		draw_string(_font, Vector2(12, r.get_center().y + 6), "Nessun dato di densità", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Palette.TEXT_MUTED)
		return
	var n: int = density.bucket_count
	var bw: float = r.size.x / n
	var peak: float = maxf(0.001, density.peak_nps)
	draw_line(Vector2(0,r.end.y), r.end, Palette.MIST, 1.0)

	if is_taiko:
		_draw_taiko(r, n, bw, peak)
	else:
		_draw_mania(r, n, bw, peak)

	_draw_loop(r)
	if expanded:
		draw_string(_mono, Vector2(size.x - 100, size.y - 6), UiFormat.mm_ss(DensityGraphMath.real_time(end_ms(),rate)), HORIZONTAL_ALIGNMENT_RIGHT,100,17,Palette.MOONLIGHT)
	else:
		var y_lab := size.y - 3
		draw_string(_mono, Vector2(2,y_lab),UiFormat.mm_ss(DensityGraphMath.real_time(start_ms(),rate)), HORIZONTAL_ALIGNMENT_LEFT,-1,13,Palette.MIST)
		draw_string(_mono, Vector2(size.x - 80,y_lab),UiFormat.mm_ss(DensityGraphMath.real_time(end_ms(),rate)), HORIZONTAL_ALIGNMENT_RIGHT,78,13,Palette.MIST)
		var info := "picco %s NPS" % UiFormat.decimal(density.peak_nps * rate,1)
		draw_string(_font, Vector2(0,y_lab),info,HORIZONTAL_ALIGNMENT_CENTER,size.x,13,Palette.MIST)

	var tip_x: float = _drag_x if _dragging else _hover_x
	if tip_x >= 0.0:
		_draw_tooltip(clampf(tip_x, 0.0, size.x))


func _draw_mania(r: Rect2, n: int, bw: float, peak: float) -> void:
	for i in n:
		var x: float = r.position.x + i * bw
		var y: float = r.end.y
		var alpha := 0.93
		for k in density.layers.size():
			var v: float = density.layers[k][i]
			if v <= 0.0:
				continue
			var h: float = v / peak * (r.size.y - 4)
			var c: Color = Palette.LAVENDER.lerp(Color("#947de5"), clampf(float(k) / 3.0, 0, 1))
			draw_rect(Rect2(x + 0.5, y - h, maxf(1.0, bw - 1.0), h), Color(c, alpha))
			y -= h


func _draw_taiko(r: Rect2, n: int, bw: float, peak: float) -> void:
	for i in n:
		var x: float = r.position.x + i * bw
		var alpha := 0.93
		if density.kiai.size() > i and density.kiai[i] > 0.0:
			# Kiai: colonna dorata tenue + filo dorato in alto.
			draw_rect(Rect2(x, r.position.y, bw, r.size.y), Color(Palette.ACCENT_GOLD, 0.10))
			draw_rect(Rect2(x, r.position.y, bw, 3), Color(Palette.ACCENT_GOLD, 0.9))
		var total: float = density.layers[0][i]
		if total > 0.0:
			var h: float = total / peak * (r.size.y - 8)
			var changes: float = density.layers[1][i] if density.layers.size() > 1 else 0.0
			var hc: float = h * clampf(changes / total, 0.0, 1.0)
			# In basso la parte dovuta ai cambi centro/bordo (blu), sopra il resto (rosso).
			draw_rect(Rect2(x + 0.5, r.end.y - h, maxf(1.0, bw - 1.0), h - hc), Color(Palette.ACCENT_DON, alpha))
			draw_rect(Rect2(x + 0.5, r.end.y - hc, maxf(1.0, bw - 1.0), hc), Color(Palette.ACCENT_KAT, alpha))
		if density.specials.size() > i and density.specials[i] > 0.0:
			draw_rect(Rect2(x, r.end.y - 4, bw, 4), Palette.ACCENT_GOLD.lerp(Palette.ACCENT_DON, 0.35))


func _draw_loop(r: Rect2) -> void:
	var a: float = loop_a_ms
	var b: float = loop_b_ms
	if _dragging and range_mode:
		a = x_to_time(minf(_press_x, _drag_x))
		b = x_to_time(maxf(_press_x, _drag_x))
	if a < 0.0 or b <= a:
		return
	var xa: float = time_to_x(a)
	var xb: float = time_to_x(b)
	draw_rect(Rect2(xa, r.position.y, xb - xa, r.size.y), Color(Palette.ACCENT_GOLD, 0.14))
	draw_line(Vector2(xa, r.position.y), Vector2(xa, r.end.y), Palette.ACCENT_GOLD, 2.0)
	draw_line(Vector2(xb, r.position.y), Vector2(xb, r.end.y), Palette.ACCENT_GOLD, 2.0)
	draw_string(_font, Vector2(xa + 4, r.position.y + 16), "A", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Palette.ACCENT_GOLD)
	draw_string(_font, Vector2(xb - 14, r.position.y + 16), "B", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Palette.ACCENT_GOLD)


## Tooltip sopra il dito: esce dal rettangolo verso l'alto così il pollice non lo copre.
func _draw_tooltip(x: float) -> void:
	var t: float = x_to_time(x)
	var nps: float = DensityGraphMath.nps_at(density, t, rate, is_taiko)
	var bpm: float = (float(bpm_at.call(t)) if bpm_at.is_valid() else fallback_bpm)
	var text: String = "%s  ·  %s NPS  ·  %d BPM" % [UiFormat.mm_ss(DensityGraphMath.real_time(t, rate)),
			UiFormat.decimal(nps, 1), roundi(bpm * rate)]
	var fs: int = 15
	var tw: float = _mono.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + 24
	var th: float = 32.0
	var bx: float = clampf(x - tw * 0.5, 0.0, maxf(0.0, size.x - tw))
	var box := Rect2(bx, -th - 10, tw, th)
	draw_style_box(UiTheme.box(Palette.SURFACE_ELEVATED, Palette.IVORY, 1, 8), box)
	draw_string(_mono, Vector2(box.position.x + 12, box.position.y + 21), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Palette.TEXT_PRIMARY)
	# Freccina verso il punto toccato.
	draw_colored_polygon(PackedVector2Array([Vector2(x - 6, box.end.y), Vector2(x + 6, box.end.y), Vector2(x, box.end.y + 7)]), Palette.IVORY)
	if not _dragging:
		draw_line(Vector2(x, graph_rect().position.y), Vector2(x, graph_rect().end.y), Color(Palette.TEXT_PRIMARY, 0.35), 1.0)
