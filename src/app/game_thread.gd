## Fa sapere ad Android che il thread del gioco ha una scadenza a ogni fotogramma. La crea Router.
##
## Il gioco lavora circa un millisecondo a fotogramma e poi aspetta lo schermo: visto da fuori sembra
## fermo. Android allora abbassa la frequenza del processore o fa passare avanti altri thread, e ogni
## tanto lo stesso millisecondo ne dura decine. Due richieste, entrambe facoltative per il telefono:
##  1. priorità da «disegno», quella che il sistema usa per la propria grafica;
##  2. da Android 12, PerformanceHintManager: a ogni fotogramma si dichiara quanto è durato il lavoro
##     rispetto all'obiettivo, e il sistema regola il processore di conseguenza.
## Se una manca o viene rifiutata, il gioco prosegue come prima.
class_name GameThread
extends Node

## Process.THREAD_PRIORITY_URGENT_DISPLAY.
const PRIORITY := -8
## Process.THREAD_PRIORITY_URGENT_AUDIO: la stessa del mixer.
const CLOCK_PRIORITY := -19
## Thread di Swappy che dà il via a ogni fotogramma (Filter0). Lavora microsecondi.
const CLOCK_THREAD := "Filter"
## Quota del fotogramma lasciata alla CPU: il resto serve alla scheda grafica e da margine.
const CPU_SHARE := 1.0 / 3.0
const NSEC := 1.0e9

static var _debug: JavaClass = null

var _session: JavaObject = null
var _start_usec: int = 0
## Processore usato dal thread all'inizio del fotogramma precedente (ms).
var _cpu_before: float = -1.0
var _target_hz: float = 0.0
var _next_check_usec: int = 0


func _ready() -> void:
	if not OS.has_feature("android") or not Engine.has_singleton("AndroidRuntime"):
		return
	process_mode = Node.PROCESS_MODE_ALWAYS
	_debug = JavaClassWrapper.wrap("android.os.Debug")
	var process: JavaClass = JavaClassWrapper.wrap("android.os.Process")
	if process == null:
		return
	process.setThreadPriority(PRIORITY)
	_open_session(int(process.myTid()))


func _open_session(tid: int) -> void:
	var context: JavaObject = Engine.get_singleton("AndroidRuntime").getApplicationContext()
	var manager: JavaObject = context.getSystemService("performance_hint") if context != null else null
	if manager == null or not manager.has_java_method("createHintSession"):
		return
	_target_hz = _screen_hz()
	_session = manager.createHintSession(PackedInt32Array([tid]), target_nsec(_target_hz))
	if _session == null:
		return
	get_tree().process_frame.connect(_on_frame_started)
	RenderingServer.frame_pre_draw.connect(_on_logic_done)


## Tempo di lavoro da dichiarare come obiettivo per uno schermo a hz.
static func target_nsec(hz: float) -> int:
	return int(NSEC / maxf(30.0, hz) * CPU_SHARE)


## Millisecondi di processore usati finora dal thread che chiama; -1 fuori da Android.
static func cpu_ms() -> float:
	return float(int(_debug.threadCpuTimeNanos())) / 1.0e6 if _debug != null else -1.0


static func _screen_hz() -> float:
	var hz: float = DisplayServer.screen_get_refresh_rate()
	return hz if is_finite(hz) and hz > 1.0 else 60.0


func _on_frame_started() -> void:
	_start_usec = Time.get_ticks_usec()
	# Tutto il lavoro del fotogramma appena finito, disegno compreso. La sola logica ne vale meno di
	# metà: dichiarando quella, il gioco risultava in anticipo e Android lo spostava sui core lenti.
	var cpu: float = cpu_ms()
	if _cpu_before >= 0.0 and cpu > _cpu_before:
		_session.reportActualWorkDuration(int((cpu - _cpu_before) * 1.0e6))
	_cpu_before = cpu


func _on_logic_done() -> void:
	if _start_usec <= 0:
		return
	var now: int = Time.get_ticks_usec()
	if now >= _next_check_usec:
		# DisplayRate può alzare la frequenza dopo l'avvio.
		_next_check_usec = now + 5_000_000
		var hz: float = _screen_hz()
		if absf(hz - _target_hz) > 1.0:
			_target_hz = hz
			_session.updateTargetWorkDuration(target_nsec(hz))
	if _cpu_before < 0.0:
		_session.reportActualWorkDuration(maxi(1, (now - _start_usec) * 1000))
	_start_usec = 0


## Alza la priorità del thread che dà il via ai fotogrammi. Swappy lo lega all'ultimo core, dove spesso
## finisce anche il mixer: col correttore del tono restava in coda fino a 13 ms, e il gioco con lui.
## Da chiamare a inizio partita, perché Swappy può ricrearlo. Restituisce quanti thread ha trovato.
static func raise_frame_clock() -> int:
	if not OS.has_feature("android"):
		return 0
	var process: JavaClass = JavaClassWrapper.wrap("android.os.Process")
	var found: int = 0
	for tid: int in threads_named(CLOCK_THREAD):
		process.setThreadPriority(tid, CLOCK_PRIORITY)
		found += 1
	return found


## Thread di questo processo il cui nome comincia con prefix. Solo Android.
static func threads_named(prefix: String) -> PackedInt32Array:
	var out := PackedInt32Array()
	var file: JavaClass = JavaClassWrapper.wrap("java.io.File")
	var files: JavaClass = JavaClassWrapper.wrap("java.nio.file.Files")
	if file == null or files == null:
		return out
	var folder: JavaObject = file.call("File", "/proc/self/task")
	var names: Variant = folder.list() if folder != null else null
	if names == null:
		return out
	for tid: String in names:
		var comm: JavaObject = file.call("File", "/proc/self/task/%s/comm" % tid)
		# Un thread può finire fra l'elenco e la lettura.
		if comm == null or not comm.exists():
			continue
		var bytes: Variant = files.readAllBytes(comm.toPath())
		if bytes is PackedByteArray and (bytes as PackedByteArray).get_string_from_utf8().begins_with(prefix):
			out.append(int(tid))
	return out


func _exit_tree() -> void:
	if _session != null:
		_session.close()
		_session = null
	_debug = null
