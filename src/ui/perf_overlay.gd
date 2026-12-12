## Riquadro delle prestazioni in sovraimpressione (strumento di sviluppo).
##
## Mostra, aggiornati 4 volte al secondo:
## - draw call, primitive e oggetti disegnati nell'ultimo frame (RenderingServer.get_rendering_info
##   per tutto il renderer, più i contatori "canvas" del viewport principale se il renderer li fornisce);
## - memoria video usata (totale e texture);
## - durata del frame (intervallo fra due _process): media e 99° percentile sugli ultimi 300 frame,
##   più il tempo CPU di _process.
## Si attiva con l'argomento "--perf" (dopo "--" sulla riga di comando) o con l'impostazione di
## debug "debug_perf_overlay" (se esiste in Settings). Con "--perf-log" stampa anche un riepilogo
## sulla console ogni 2 secondi: serve per misurare da riga di comando senza guardare lo schermo.
##
## Niente allocazioni per frame: il buffer dei tempi è circolare e preallocato; il testo (che
## crea stringhe) si ricompone solo 4 volte al secondo.
class_name PerfOverlay
extends CanvasLayer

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
var tag: String = ""

var _label: Label
var _panel: ColorRect
var _last_usec: int = 0
var _refresh_at: int = 0
var _log_at: int = 0


## Aggiunge il riquadro a parent se richiesto (argomento --perf o impostazione di debug).
static func attach_if_requested(parent: Node, p_tag: String = "") -> PerfOverlay:
	if not is_requested():
		return null
	var o := PerfOverlay.new()
	o.tag = p_tag
	o.log_to_console = "--perf-log" in OS.get_cmdline_user_args()
	parent.add_child(o)
	return o


static func is_requested() -> bool:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if "--perf" in args or "--perf-log" in args:
		return true
	# L'impostazione appartiene all'Orchestrator: la leggiamo solo se esiste.
	var settings: Node = Engine.get_main_loop().root.get_node_or_null("Settings") if Engine.get_main_loop() is SceneTree else null
	if settings != null:
		var v: Variant = settings.get("debug_perf_overlay")
		return v is bool and v
	return false


func _ready() -> void:
	layer = 120
	_panel = ColorRect.new()
	_panel.color = Color(0, 0, 0, 0.55)
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.position = Vector2(8, 8)
	_panel.size = Vector2(300, 118)
	add_child(_panel)
	_label = Label.new()
	_label.position = Vector2(14, 10)
	_label.add_theme_font_size_override("font_size", 13)
	_label.add_theme_color_override("font_color", Color(0.85, 1.0, 0.85))
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_label)
	_last_usec = Time.get_ticks_usec()
	_refresh_at = _last_usec + REFRESH_USEC
	_log_at = _last_usec + LOG_USEC


func _process(_delta: float) -> void:
	var now: int = Time.get_ticks_usec()
	frames.push((now - _last_usec) / 1000.0)
	_last_usec = now
	cpu.push(float(Performance.get_monitor(Performance.TIME_PROCESS)) * 1000.0)
	_read_counters()
	peak_draw_calls = maxi(peak_draw_calls, draw_calls)
	if now >= _refresh_at:
		_refresh_at = now + REFRESH_USEC
		_label.text = summary_text()
		# in basso a sinistra: non copre salute, punteggio e pulsante di pausa
		var vh: float = get_viewport().get_visible_rect().size.y
		_panel.position = Vector2(8, vh - _panel.size.y - 8.0)
		_label.position = _panel.position + Vector2(6, 2)
	if log_to_console and now >= _log_at:
		_log_at = now + LOG_USEC
		print("[perf] ", tag, " ", summary_text().replace("\n", " | "), " | picco dc ", peak_draw_calls)
		peak_draw_calls = 0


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


## Testo del riquadro (crea stringhe: chiamarla di rado).
func summary_text() -> String:
	var fps: float = 1000.0 / maxf(0.001, frames.mean())
	return "draw call %d (2D %d)  primitive %d\noggetti %d (2D %d)\nVRAM %.1f MB (texture %.1f MB)\nframe %.2f ms medio, p99 %.2f ms (%.0f fps)\nCPU _process %.2f ms medio, p99 %.2f ms" % [
		draw_calls, canvas_draw_calls, primitives, objects, canvas_items, video_mem_mb, texture_mem_mb,
		frames.mean(), frames.percentile(0.99), fps, cpu.mean(), cpu.percentile(0.99)]
