## Chiede ad Android la frequenza più alta dello schermo (90, 120, 144 Hz). La crea Router.
##
## Due blocchi tenevano il gioco a 60 FPS anche con lo schermo a 120 Hz:
##  1. da Android 15 i giochi partono a 60 Hz e devono chiedere di più con Surface.setFrameRate()
##     (Godot 4.8 non lo fa: godot#104179);
##  2. il frame pacing di Godot (Swappy) legge la frequenza solo quando crea la catena delle
##     immagini, cioè all'avvio e quindi a 60, e da lì richiede lui stesso 60 al sistema.
## Perciò si chiede la frequenza, si aspetta che lo schermo cambi e poi si fa ricreare la catena.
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
	_timer.start()


## Tornando nel gioco Android crea una superficie nuova, che ha dimenticato la richiesta.
func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_RESUMED and _timer.is_inside_tree():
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
	if float(display.getRefreshRate()) >= best - TOLERANCE_HZ:
		_timer.stop()
		_rebuild_swapchain()
		return
	if _checks > MAX_CHECKS or not _request(activity, best):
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


## Impostare il vsync, anche uguale a prima, fa ricreare a Godot la catena delle immagini.
static func _rebuild_swapchain() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.window_get_vsync_mode())
