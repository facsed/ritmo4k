## Contatore delle prestazioni sopra ogni schermata, menu e partita. Lo crea e lo aggiorna Router.
##
## "fps": una riga con FPS, tempo medio e 99° percentile dei frame, frequenza dello schermo.
## "full" mostra anche, aggiornati 4 volte al secondo:
## - draw call, primitive e oggetti disegnati nell'ultimo frame (RenderingServer.get_rendering_info
##   per tutto il renderer, più i contatori "canvas" del viewport principale se il renderer li fornisce);
## - memoria video usata (totale e texture);
## - durata del frame (intervallo fra due _process): media e 99° percentile sugli ultimi 300 frame,
##   più il fotogramma peggiore di ogni secondo secondo Godot (comprende l'attesa dello schermo);
## - tempo di disegno: preparazione sulla CPU e lavoro della scheda grafica (finestra e SubViewport
##   in uso). Dice quale dei due tiene bassi gli FPS. Si misura solo in questa modalità;
## - scatti: quanti fotogrammi recenti superano una volta e mezza il periodo dello schermo e dove è
##   andato il tempo del peggiore (logica degli script, disegno con l'attesa dello schermo, resto).
## Si sceglie in Impostazioni → Gioco → Grafica (Settings.perf_overlay). L'argomento "--perf" (dopo
## "--" sulla riga di comando) forza "full"; "--perf-log" stampa anche un riepilogo sulla console
## ogni 2 secondi, per misurare senza guardare lo schermo.
##
## Niente allocazioni per frame: il buffer dei tempi è circolare e preallocato; il testo (che
## crea stringhe) si ricompone solo 4 volte al secondo.
class_name PerfOverlay
extends CanvasLayer

## Numero della build, uguale a version/code in export_presets.cfg: Android mostra solo «0.9.0».
const BUILD := 12
const OFF := "off"
const FPS := "fps"
const FULL := "full"
const WINDOW := 300
const REFRESH_USEC := 250000
const LOG_USEC := 2000000


## Buffer circolare dei tempi di frame (ms) con media e percentile. Logica pura, testabile.
class FrameRing extends RefCounted:
	var values := PackedFloat32Array()
	var count: int = 0
	var _next: int = 0
	var _scratch := PackedFloat32Array()

	func _init(capacity: int = WINDOW) -> void:
		values.resize(capacity)
		_scratch.resize(capacity)

	func push(ms: float) -> void:
		values[_next] = ms
		_next = (_next + 1) % values.size()
		count = mini(count + 1, values.size())

	func clear() -> void:
		count = 0
		_next = 0

	func mean() -> float:
		if count == 0:
			return 0.0
		var s: float = 0.0
		for i in count:
			s += values[i]
		return s / count

	func max_value() -> float:
		var m: float = 0.0
		for i in count:
			m = maxf(m, values[i])
		return m

	## Percentile p (0..1) col metodo "nearest rank". Copia nel buffer di lavoro preallocato e
	## ordina sul posto: nessuna allocazione (il buffer ha già la capacità giusta).
	func percentile(p: float) -> float:
		if count == 0:
			return 0.0
		if _scratch.size() != count:
			_scratch.resize(count)  # solo finché il buffer non è pieno
		for i in count:
			_scratch[i] = values[i]
		_scratch.sort()
		var rank: int = clampi(int(ceil(p * count)) - 1, 0, count - 1)
		return _scratch[rank]


var frames := FrameRing.new()
var cpu := FrameRing.new()
## Ultimi contatori letti (per i test e per il log).
var draw_calls: int = 0
var primitives: int = 0
var objects: int = 0
var canvas_draw_calls: int = 0
var canvas_items: int = 0
var video_mem_mb: float = 0.0
var texture_mem_mb: float = 0.0
## Massimo delle draw call nella finestra corrente del log (per riportare i picchi).
var peak_draw_calls: int = 0
var log_to_console: bool = false
var mode: String = FULL
var draw_cpu := FrameRing.new()
var gpu := FrameRing.new()
## Parte di gpu spesa nei SubViewport (tavola della home).
var gpu_sub := FrameRing.new()
var _measured: Array[RID] = []
## Nodi dei viewport misurati: al cambio di schermata il RID non esiste più prima del nuovo elenco.
var _measured_nodes := PackedInt64Array()
## Le tre parti di ogni fotogramma, nella stessa posizione del buffer frames.
var logic := FrameRing.new()
var drawing := FrameRing.new()
var _logic_ms: float = 0.0
var _drawing_ms: float = 0.0
var _mark_usec: int = 0
## Processore usato davvero durante la logica: se è molto meno della durata, il thread era fermo ad
## aspettare. Solo Android (altrove -1).
var logic_cpu := FrameRing.new()
var _logic_cpu_ms: float = -1.0
var _cpu_mark: float = -1.0

## Riepilogo dell'ultima partita intera: gli ultimi 300 fotogrammi non bastano a trovare un blocco solo.
var _play_id: int = 0
var _play_began: int = 0
var _play_frames: int = 0
var _play_slow: int = 0
var _delays := VisibleDelays.new()
var _play_worst: float = 0.0
var _play_worst_text: String = ""
var _period_ms: float = 1000.0 / 60.0

var _label: Label
var _panel: PanelContainer
var _last_usec: int = 0
var _refresh_at: int = 0
var _log_at: int = 0


static func requested_mode(setting: String, user_args: PackedStringArray) -> String:
	if "--perf" in user_args or "--perf-log" in user_args:
		return FULL
	return setting if setting in [FPS, FULL] else OFF


func set_mode(value: String) -> void:
	mode = value
	_refresh_at = 0  # si aggiorna al prossimo frame
	_measure_viewports()


func _exit_tree() -> void:
	mode = OFF
	_measure_viewports()


## La misura ha un costo: si accende solo per i viewport presenti quando si mostrano i dettagli.
func _measure_viewports() -> void:
	var found: Array[RID] = []
	var nodes := PackedInt64Array()
	if mode == FULL and is_inside_tree():
		found.append(get_viewport().get_viewport_rid())
		nodes.append(get_viewport().get_instance_id())
		var scene: Node = get_tree().current_scene
		if scene != null:
			for v: Node in scene.find_children("*", "SubViewport", true, false):
				found.append((v as SubViewport).get_viewport_rid())
				nodes.append(v.get_instance_id())
	for rid: RID in found:
		if rid not in _measured:
			RenderingServer.viewport_set_measure_render_time(rid, true)
	if mode != FULL and get_viewport() != null:
		RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), false)
	_measured = found
	_measured_nodes = nodes


func _read_draw_times() -> void:
	var work: float = 0.0
	var sub: float = 0.0
	var setup: float = RenderingServer.get_frame_setup_time_cpu()
	for i in _measured.size():
		if not is_instance_id_valid(_measured_nodes[i]):
			continue
		var rid: RID = _measured[i]
		var one: float = RenderingServer.viewport_get_measured_render_time_gpu(rid)
		work += one
		sub += one if i > 0 else 0.0
		setup += RenderingServer.viewport_get_measured_render_time_cpu(rid)
	gpu.push(work)
	gpu_sub.push(sub)
	draw_cpu.push(setup)


func _ready() -> void:
	layer = 120
	process_mode = Node.PROCESS_MODE_ALWAYS  # misura anche con la partita in pausa
	_panel = PanelContainer.new()
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0, 0, 0, 0.6)
	box.set_corner_radius_all(6)
	box.content_margin_left = 8
	box.content_margin_right = 8
	box.content_margin_top = 3
	box.content_margin_bottom = 3
	_panel.add_theme_stylebox_override("panel", box)
	add_child(_panel)
	_label = Label.new()
	_label.add_theme_color_override("font_color", Color(0.85, 1.0, 0.85))
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.add_child(_label)
	_last_usec = Time.get_ticks_usec()
	_refresh_at = _last_usec + REFRESH_USEC
	_log_at = _last_usec + LOG_USEC
	get_tree().process_frame.connect(_on_frame_started)
	RenderingServer.frame_pre_draw.connect(_on_draw_started)
	RenderingServer.frame_post_draw.connect(_on_draw_finished)


## Emesso prima di ogni _process: qui finisce il fotogramma precedente e ne comincia uno nuovo.
func _on_frame_started() -> void:
	var now: int = Time.get_ticks_usec()
	frames.push((now - _last_usec) / 1000.0)
	logic.push(_logic_ms)
	drawing.push(_drawing_ms)
	logic_cpu.push(_logic_cpu_ms)
	_track_play((now - _last_usec) / 1000.0, now)
	_last_usec = now
	_mark_usec = now
	_logic_ms = 0.0
	_drawing_ms = 0.0
	_cpu_mark = GameThread.cpu_ms() if mode == FULL else -1.0


func _on_draw_started() -> void:
	var now: int = Time.get_ticks_usec()
	_logic_ms = (now - _mark_usec) / 1000.0
	_logic_cpu_ms = GameThread.cpu_ms() - _cpu_mark if _cpu_mark >= 0.0 else -1.0
	_mark_usec = now


func _on_draw_finished() -> void:
	_drawing_ms = (Time.get_ticks_usec() - _mark_usec) / 1000.0


## Aggiorna il riepilogo della partita. Il primo secondo, di caricamento, non conta.
func _track_play(ms: float, now: int) -> void:
	if SlowLog.play_id != _play_id:
		_play_id = SlowLog.play_id
		_play_began = now
		_play_frames = 0
		_play_slow = 0
		_play_worst = 0.0
		_delays.reset()
	if not SlowLog.playing or now - _play_began < 1_000_000:
		_delays.pause()
		return
	_delays.push(now, _period_ms * 1000.0)
	_play_frames += 1
	if ms > _period_ms * 1.5:
		_play_slow += 1
	if ms > _play_worst:
		_play_worst = ms
		var cpu_part: String = " (CPU %.1f)" % _logic_cpu_ms if _logic_cpu_ms >= 0.0 else ""
		_play_worst_text = "%.1f ms al secondo %d = logica %.1f%s + disegno %.1f + altro %.1f" % [ms,
				roundi((now - _play_began) / 1.0e6), _logic_ms, cpu_part, _drawing_ms, maxf(0.0, ms - _logic_ms - _drawing_ms)]


func play_text() -> String:
	if _play_frames == 0:
		return ""
	return "Partita: ritardi visibili %d (stima) · avvii irregolari %d su %d\npeggiore %s" % [_delays.count, _play_slow, _play_frames, _play_worst_text]


## Posizione del fotogramma più lento fra quelli misurati (-1 se non ce ne sono).
static func worst_index(ring: FrameRing) -> int:
	var best: int = -1
	for i in ring.count:
		if best < 0 or ring.values[i] > ring.values[best]:
			best = i
	return best


static func slow_count(ring: FrameRing, period_ms: float) -> int:
	var n: int = 0
	for i in ring.count:
		if ring.values[i] > period_ms * 1.5:
			n += 1
	return n


func stutter_text() -> String:
	var i: int = worst_index(frames)
	if i < 0:
		return "Scatti: —"
	var hz: float = DisplayServer.screen_get_refresh_rate()
	var period: float = 1000.0 / hz if is_finite(hz) and hz > 1.0 else 1000.0 / 60.0
	_period_ms = period
	var rest: float = maxf(0.0, frames.values[i] - logic.values[i] - drawing.values[i])
	var cpu_part: String = " (CPU %.1f)" % logic_cpu.values[i] if logic_cpu.count > i and logic_cpu.values[i] >= 0.0 else ""
	return "Scatti %d su %d · peggiore %.1f ms\n= logica %.1f%s + disegno %.1f + altro %.1f" % [
			slow_count(frames, period), frames.count, frames.values[i], logic.values[i], cpu_part, drawing.values[i], rest]


func _process(_delta: float) -> void:
	var now: int = Time.get_ticks_usec()
	cpu.push(float(Performance.get_monitor(Performance.TIME_PROCESS)) * 1000.0)
	draw_calls = RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
	if mode == FULL:
		_read_draw_times()
	peak_draw_calls = maxi(peak_draw_calls, draw_calls)
	if now >= _refresh_at:
		if mode == FULL:
			_read_counters()
		_refresh_at = now + REFRESH_USEC
		_measure_viewports()
		_label.text = summary_text() if mode == FULL else fps_text()
		_place()
	if log_to_console and now >= _log_at:
		_log_at = now + LOG_USEC
		print("[perf] ", _scene_name(), " ", summary_text().replace("\n", " | "), " | picco dc ", peak_draw_calls)
		peak_draw_calls = 0


## Nei menu in alto al centro, dove le schermate lasciano spazio fra titolo e comandi. In partita
## in basso a sinistra: non copre salute, punteggio e pulsante di pausa. Sempre fuori dalla tacca.
func _place() -> void:
	var view: Vector2 = get_viewport().get_visible_rect().size
	# In verticale la partita tiene 1280 px logici sul lato corto: senza scala il testo sarebbe minuscolo.
	_label.add_theme_font_size_override("font_size", roundi(16.0 * maxf(1.0, minf(view.x, view.y) / 720.0)))
	_panel.reset_size()
	var insets: Vector4 = UiSafeArea.safe_insets(view)
	if _scene_name() == "gameplay_screen":
		_panel.position = Vector2(insets.x + 8.0, view.y - insets.w - 8.0 - _panel.size.y)
	else:
		_panel.position = Vector2((view.x - _panel.size.x) * 0.5, insets.y)


func _scene_name() -> String:
	var scene: Node = get_tree().current_scene
	return scene.scene_file_path.get_file().get_basename() if scene != null else ""


func _read_counters() -> void:
	draw_calls = RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
	primitives = RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
	objects = RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME)
	video_mem_mb = RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED) / 1048576.0
	texture_mem_mb = RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED) / 1048576.0
	# Contatori del solo 2D del viewport principale (se il renderer li fornisce).
	var vp: RID = get_viewport().get_viewport_rid()
	canvas_draw_calls = RenderingServer.viewport_get_render_info(vp, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_CANVAS,
			RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME)
	canvas_items = RenderingServer.viewport_get_render_info(vp, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_CANVAS,
			RenderingServer.VIEWPORT_RENDER_INFO_OBJECTS_IN_FRAME)


func fps_text() -> String:
	var ms: float = frames.mean()
	var hz: float = DisplayServer.screen_get_refresh_rate()
	return "b%d · %d FPS · %s ms · p99 %s ms%s" % [BUILD, roundi(1000.0 / maxf(0.001, ms)), UiFormat.decimal(ms, 1),
			UiFormat.decimal(frames.percentile(0.99), 1), " · %d Hz" % roundi(hz) if is_finite(hz) and hz > 0.0 else ""]


## Testo completo (crea stringhe: chiamarla di rado).
func summary_text() -> String:
	return fps_text() + "\ndraw call %d (2D %d)  primitive %d\noggetti %d (2D %d)\nVRAM %.1f MB (texture %.1f MB)\nPicco di ogni secondo: %.1f ms (max %.1f)\nDisegno: CPU %.2f ms, GPU %.2f ms (p99 %.2f, fondale %.2f)" % [
		draw_calls, canvas_draw_calls, primitives, objects, canvas_items, video_mem_mb, texture_mem_mb,
		cpu.mean(), cpu.max_value(), draw_cpu.mean(), gpu.mean(), gpu.percentile(0.99), gpu_sub.mean()] + "\n" + stutter_text() + _extra_text()


func _extra_text() -> String:
	var out: String = ""
	for line: String in [play_text(), SlowLog.text()]:
		if line != "":
			out += "\n" + line
	return out
