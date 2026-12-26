## Istante vero dei tocchi su Android.
##
## Godot consegna i tocchi solo all'inizio del frame e senza la loro ora: letti in quel momento
## sembrano tutti in ritardo, ogni volta di una quantità diversa (fino a un frame intero, 33 ms a
## 30 FPS). Android invece conosce l'istante di ogni evento: un OnTouchListener sulla vista del
## gioco lo registra appena arriva e il router lo ritira quando Godot consegna lo stesso tocco.
##
## Il listener gira sul thread dell'interfaccia di Android: tocca solo la lista protetta dal mutex.
## Fuori da Android, o se l'aggancio non riesce, la lista resta vuota e l'età vale 0 (come prima).
class_name TouchTimes
extends RefCounted

## Un tocco più vecchio di così non è quello che Godot sta consegnando ora.
const MAX_AGE_USEC := 200_000
## android.R.id.content: la radice delle viste dell'app.
const CONTENT_ID := 16908290
const MAX_DEPTH := 6

# Valori di android.view.MotionEvent.getActionMasked().
const ACTION_DOWN := 0
const ACTION_UP := 1
const ACTION_POINTER_DOWN := 5
const ACTION_POINTER_UP := 6
## I tasti stanno nella stessa lista delle dita, con un indice che nessun dito può avere.
const KEY_INDEX := 1000

var _lock := Mutex.new()
var _index := PackedInt32Array()
var _down := PackedByteArray()
var _at := PackedInt64Array()

var _view: JavaObject = null
var _listener: JavaObject = null
var _key_listener: JavaObject = null
var _system_clock: JavaClass = null
var _system: JavaClass = null  # solo se l'ora in nanosecondi è disponibile


## Registra un tocco avvenuto all'istante at_usec (scala di Time.get_ticks_usec).
func record(index: int, pressed: bool, at_usec: int) -> void:
	_lock.lock()
	_index.append(index)
	_down.append(1 if pressed else 0)
	_at.append(at_usec)
	_lock.unlock()


## Quanti microsecondi fa è avvenuto il tocco che Godot consegna ora. 0 se non è stato registrato.
func take(index: int, pressed: bool, now_usec: int) -> int:
	_lock.lock()
	var age: int = 0
	var i: int = 0
	while i < _at.size():
		if now_usec - _at[i] > MAX_AGE_USEC:
			_remove(i)
			continue
		if _index[i] == index and (_down[i] == 1) == pressed:
			age = maxi(0, now_usec - _at[i])
			_remove(i)
			break
		i += 1
	_lock.unlock()
	return age


func clear() -> void:
	_lock.lock()
	_index.clear()
	_down.clear()
	_at.clear()
	_lock.unlock()


func _remove(i: int) -> void:
	_index.remove_at(i)
	_down.remove_at(i)
	_at.remove_at(i)


# ------------------------------------------------------------------ aggancio ad Android

## Inizia ad ascoltare. Restituisce false se non siamo su Android o la vista non si trova.
func attach() -> bool:
	clear()
	if _listener != null:
		return true
	if not OS.has_feature("android") or not Engine.has_singleton("AndroidRuntime"):
		return false
	var activity: JavaObject = Engine.get_singleton("AndroidRuntime").getActivity()
	if activity == null:
		return false
	_system_clock = JavaClassWrapper.wrap("android.os.SystemClock")
	# Preparata qui: la prima lettura di una classe Java è lenta e non deve capitare a metà partita.
	var motion: JavaClass = JavaClassWrapper.wrap("android.view.MotionEvent")
	# Da Android 14 l'ora degli eventi c'è anche in nanosecondi; prima solo in ms interi.
	_system = JavaClassWrapper.wrap("java.lang.System") if motion != null and motion.has_java_method("getEventTimeNanos") else null
	_view = game_view(activity)
	if _view == null or _system_clock == null:
		push_warning("Vista del gioco non trovata: i tocchi usano l'ora di consegna.")
		return false
	_listener = JavaClassWrapper.create_sam_callback("android.view.View$OnTouchListener", _on_touch)
	if _listener == null:
		return false
	_view.setOnTouchListener(_listener)
	_key_listener = JavaClassWrapper.create_sam_callback("android.view.View$OnKeyListener", _on_key)
	if _key_listener != null:
		_view.setOnKeyListener(_key_listener)
	return true


func detach() -> void:
	if _view != null and _listener != null:
		_view.setOnTouchListener(null)
	if _view != null and _key_listener != null:
		_view.setOnKeyListener(null)
	_listener = null
	_key_listener = null
	_view = null
	clear()


## La vista su cui Godot disegna e riceve i tocchi.
static func game_view(activity: JavaObject) -> JavaObject:
	return _find_view(activity.findViewById(CONTENT_ID), 0)


static func _find_view(node: JavaObject, depth: int) -> JavaObject:
	if node == null or depth > MAX_DEPTH:
		return null
	if node.get_java_class().get_java_class_name().ends_with("RenderView"):
		return node
	if not node.has_java_method("getChildCount"):
		return null
	for i: int in int(node.getChildCount()):
		var found: JavaObject = _find_view(node.getChildAt(i), depth + 1)
		if found != null:
			return found
	return null


## Chiamato da Android per ogni evento, prima di Godot. Restituisce sempre false: il tocco prosegue.
func _on_touch(_touched: JavaObject, event: JavaObject) -> bool:
	var action: int = event.getActionMasked()
	var pressed: bool = action == ACTION_DOWN or action == ACTION_POINTER_DOWN
	if not pressed and action != ACTION_UP and action != ACTION_POINTER_UP:
		return false
	var age_ms: int = maxi(0, int(_system_clock.uptimeMillis()) - int(event.getEventTime()))
	var age_usec: int = age_ms * 1000
	if _system != null:
		@warning_ignore("integer_division")
		age_usec = refine_age((int(_system.nanoTime()) - int(event.getEventTimeNanos())) / 1000, age_ms)
	record(int(event.getPointerId(event.getActionIndex())), pressed, Time.get_ticks_usec() - age_usec)
	return false


## Come _on_touch, per la tastiera collegata al telefono. Le ripetizioni del tasto tenuto non contano.
func _on_key(_focused: JavaObject, code: int, event: JavaObject) -> bool:
	var key: int = godot_key(code)
	if key == 0 or int(event.getRepeatCount()) > 0:
		return false
	var age_ms: int = maxi(0, int(_system_clock.uptimeMillis()) - int(event.getEventTime()))
	record(KEY_INDEX + key, int(event.getAction()) == ACTION_DOWN, Time.get_ticks_usec() - age_ms * 1000)
	return false


## Tasto fisico di Godot per un codice di Android; 0 = non seguito (il tasto usa l'ora di consegna).
static func godot_key(android_code: int) -> int:
	if android_code >= 29 and android_code <= 54:
		return KEY_A + android_code - 29
	if android_code >= 7 and android_code <= 16:
		return KEY_0 + android_code - 7
	match android_code:
		19: return KEY_UP
		20: return KEY_DOWN
		21: return KEY_LEFT
		22: return KEY_RIGHT
		55: return KEY_COMMA
		56: return KEY_PERIOD
		62: return KEY_SPACE
		74: return KEY_SEMICOLON
		75: return KEY_APOSTROPHE
		76: return KEY_SLASH
	return 0


## Età in microsecondi: quella precisa se concorda con quella in ms (che sbaglia fino a 1 ms per
## lato, più il tempo fra le due letture), altrimenti quella in ms.
static func refine_age(precise_usec: int, age_ms: int) -> int:
	return precise_usec if precise_usec >= 0 and absi(precise_usec - age_ms * 1000) <= 3000 else age_ms * 1000
