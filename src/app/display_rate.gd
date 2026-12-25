## Chiede ad Android la frequenza più alta dello schermo (90, 120, 144 Hz). La crea Router.
##
## Da Android 15 i giochi partono a 60 Hz e devono chiedere di più con Surface.setFrameRate();
## Godot 4.8 non lo fa (godot#104179).
##
## Il frame pacing di Godot (Swappy) è spento in project.godot. Leggeva la frequenza solo all'avvio
## e la teneva bloccata; inoltre, se la GPU non ha finito il fotogramma precedente quando tocca al
## successivo, aspetta un ciclo intero dello schermo: con 7 ms di lavoro su 8,3 i fotogrammi uscivano
## irregolari e sotto i 100 FPS. La coda normale del vsync lascia un fotogramma di margine.
## Con risparmio energetico o telefono caldo Android può rifiutare: dopo qualche prova si smette.
class_name DisplayRate
extends Node

const CHECK_SEC := 0.5
const MAX_CHECKS := 10
## Sotto questa differenza due frequenze sono la stessa (119,88 e 120).
const TOLERANCE_HZ := 1.5
## Surface.FRAME_RATE_COMPATIBILITY_DEFAULT: per i giochi, non per i video.
const COMPATIBILITY_DEFAULT := 0

var _timer := Timer.new()
var _checks: int = 0


func _ready() -> void:
	if not OS.has_feature("android") or not Engine.has_singleton("AndroidRuntime"):
		return
	process_mode = Node.PROCESS_MODE_ALWAYS
	_timer.wait_time = CHECK_SEC
	_timer.timeout.connect(_check)
	add_child(_timer)
	_restart()
	get_window().size_changed.connect(_restart)


## Tornando nel gioco o ruotando lo schermo Android può creare una superficie nuova, che ha
## dimenticato la richiesta.
func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_RESUMED:
		_restart()


func _restart() -> void:
	if _timer.is_inside_tree():
		_checks = 0
		_timer.start()


## Frequenza più alta fra i modi con la risoluzione in uso: cambiarla non deve cambiare i pixel.
## Ogni modo è (larghezza, altezza, Hz).
static func best_rate(modes: Array[Vector3], current: Vector3) -> float:
	var best: float = current.z
	for m: Vector3 in modes:
		if is_equal_approx(m.x, current.x) and is_equal_approx(m.y, current.y):
			best = maxf(best, m.z)
	return best


func _check() -> void:
	_checks += 1
	var activity: JavaObject = Engine.get_singleton("AndroidRuntime").getActivity()
	var display: JavaObject = activity.getWindowManager().getDefaultDisplay() if activity != null else null
	if display == null:
		_timer.stop()
		return
	var best: float = _best_of(display)
	# Si chiede almeno una volta anche se è già alta: senza richiesta Android può abbassarla dopo.
	var reached: bool = float(display.getRefreshRate()) >= best - TOLERANCE_HZ
	if not _request(activity, best) or (reached and _checks > 1) or _checks > MAX_CHECKS:
		_timer.stop()


static func _best_of(display: JavaObject) -> float:
	var modes: Array[Vector3] = []
	for m: JavaObject in display.getSupportedModes():
		modes.append(_mode(m))
	return best_rate(modes, _mode(display.getMode()))


static func _mode(m: JavaObject) -> Vector3:
	return Vector3(m.getPhysicalWidth(), m.getPhysicalHeight(), m.getRefreshRate())


## false se il telefono non ha questa funzione (prima di Android 11): lì il limite non esiste.
static func _request(activity: JavaObject, rate: float) -> bool:
	var view: JavaObject = TouchTimes.game_view(activity)
	if view == null:
		return false
	var surface: JavaObject = view.getHolder().getSurface()
	if surface == null or not surface.has_java_method("setFrameRate"):
		return false
	if surface.isValid():
		surface.setFrameRate(rate, COMPATIBILITY_DEFAULT)
	return true
