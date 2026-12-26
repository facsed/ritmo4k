## Router dell'input di gioco: multitouch raw (InputEventScreenTouch/Drag) + tastiera (+ mouse
## come dito per provare i layout touch su PC). Mappa dito -> corsia con FingerLaneTracker e
## prende il tempo della canzone dal SongClock NEL MOMENTO in cui arriva l'evento (in
## _unhandled_input, prima del disegno del frame). Niente Button: i Button perdono i tocchi negli accordi.
## v0.4: riceve solo gli eventi che la GUI non ha preso (pulsanti e pannelli hanno la precedenza),
## si accende con set_enabled() solo quando servono i colpi, e i pannelli si registrano con
## register_blocked_control().
## Interfaccia CONGELATA (segnali e funzioni statiche), proprietario: Agent B.
class_name TouchInputRouter
extends Node

## time_ms = tempo della canzone (dal SongClock) al momento dell'evento.
signal lane_pressed(lane: int, time_ms: float)
signal lane_released(lane: int, time_ms: float)

## Dito usato dal mouse quando mouse_as_touch è attivo (docs/CONTRATTI.md: "mouse come dito 0").
const MOUSE_FINGER := 0

## Simulazione di un'area sicura ridotta su PC (sx, su, dx, giù in px del viewport), per provare
## notch e barre dei gesti. Impostabile da riga di comando nel gameplay (--safe=).
static var debug_insets: Vector4 = Vector4.ZERO

## Debug PC: il tasto sinistro del mouse fa da dito (per provare i layout touch).
var mouse_as_touch: bool = false
## false = input ignorato (pausa, autoplay, fasi del wizard senza tocchi). Equivale a set_enabled().
var enabled: bool:
	get:
		return _enabled
	set(value):
		set_enabled(value)
## Rettangoli (coordinate del viewport) in cui i tocchi NON sono di gioco. Compatibilità v0.3:
## meglio register_blocked_control(), che legge la posizione vera del Control al momento del tocco.
var blocked_rects: Array[Rect2] = []

## Control sopra i quali un tocco non è un colpo (pannelli, pulsanti). Controllati all'arrivo
## dell'evento: niente rettangoli calcolati prima che il layout dei contenitori sia stabile.
var _blocked_controls: Array[Control] = []
## Dita (indice del tocco) che hanno iniziato un colpo: solo i loro rilasci sono "di gioco".
## Il rilascio di un dito partito su un pulsante deve arrivare al pulsante (i Button scattano al rilascio).
var _game_touches: Dictionary = {}
var _enabled: bool = true

var _clock: SongClock
var _tracker := FingerLaneTracker.new()
var _mania_zones: Array[Rect2] = []
var _key_lanes: Dictionary = {}   # keycode -> corsia
var _mouse_down: bool = false
## Ora vera dei tocchi (Android) ed età di quello in consegna.
var _times := TouchTimes.new()
var _touch_age_usec: int = 0
var _key_age_usec: int = 0
var _input_mode := ImmediateInputMode.new()  # Input.use_accumulated_input = false finché siamo nell'albero


## Prepara il router: clock per i timestamp, modalità (BeatmapData.Mode) e tasti da Settings.
func setup(clock: SongClock, lanes: int = 4) -> void:
	_clock = clock
	# 4K: corsia premuta finché un dito la tiene, si può scivolare tra le colonne.
	_tracker = FingerLaneTracker.new(lanes)
	_key_lanes.clear()
	var keys: PackedStringArray = Settings.keys_mania
	for i in mini(keys.size(), lanes):
		var code: Key = OS.find_keycode_from_string(keys[i])
		if code != KEY_NONE:
			_key_lanes[int(code)] = i
	refresh_layout()


## In partita gli eventi d'input devono arrivare uno per uno, subito (non raggruppati a fine frame:
## costerebbe in media mezzo frame di ritardo, 8 ms a 60 Hz). All'uscita si rimette com'era.
## project.godot ha anche input_devices/buffering/agile_event_flushing = true (Android).
func _enter_tree() -> void:
	_input_mode.engage()
	_times.attach()


func _exit_tree() -> void:
	_input_mode.release()
	_times.detach()


func _ready() -> void:
	set_process_unhandled_input(_enabled)
	get_viewport().size_changed.connect(refresh_layout)
	refresh_layout()


## Ricalcola le zone (all'avvio, quando cambia la dimensione o l'orientamento).
func refresh_layout() -> void:
	if not is_inside_tree():
		return
	var vs: Vector2 = get_viewport().get_visible_rect().size
	_mania_zones = compute_mania_zones(vs)


func mania_zones() -> Array[Rect2]:
	return _mania_zones


func is_lane_down(lane: int) -> bool:
	return _tracker.is_lane_down(lane)


## Alza tutte le corsie (pausa, perdita del focus) emettendo i rilasci.
func release_all() -> void:
	_emit(_tracker.release_all(), _now())
	_mouse_down = false
	_game_touches.clear()


## Accende o spegne il router. Spento non riceve più eventi (set_process_unhandled_input) e
## rilascia le corsie tenute, così nessuna nota lunga resta "premuta" in pausa o fuori fase.
func set_enabled(active: bool) -> void:
	if not active and _enabled:
		release_all()
	_enabled = active
	set_process_unhandled_input(active)


## Un Control sopra il quale tocchi e clic non sono colpi (pannello pratica, pulsante pausa...).
## Si controlla al momento dell'evento solo se è visibile: un pannello ridotto o nascosto
## blocca solo quello che si vede.
func register_blocked_control(ctrl: Control) -> void:
	if ctrl != null and not _blocked_controls.has(ctrl):
		_blocked_controls.append(ctrl)


func unregister_blocked_control(ctrl: Control) -> void:
	_blocked_controls.erase(ctrl)


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		release_all()


## Qui si legge soltanto l'ora del tocco. Passano tutti i tocchi, anche quelli destinati ai pulsanti:
## così ognuno ritira la propria e non quella di un altro. Il colpo resta in _unhandled_input.
func _input(event: InputEvent) -> void:
	var t := event as InputEventScreenTouch
	if t != null and t.device != InputEvent.DEVICE_ID_EMULATION and not (t.pressed and t.long_press):
		_touch_age_usec = _times.take(t.index, t.pressed, Time.get_ticks_usec())
	var k := event as InputEventKey
	if k != null and not k.echo:
		_key_age_usec = _times.take(TouchTimes.KEY_INDEX + int(k.physical_keycode), k.pressed, Time.get_ticks_usec())


## Perché _unhandled_input e non _input: in _input il router vedeva gli eventi PRIMA dei pulsanti
## e, con il mouse come dito, ne consumava i rilasci (bug del wizard v0.3). Qui arrivano solo gli
## eventi che nessun Control ha preso: un tocco su un pulsante resta al pulsante. Per questo i
## Control a tutto schermo sopra le zone di gioco (playfield, HUD, sfondi) usano MOUSE_FILTER_IGNORE.
## Nessun ritardo: tutti gli stadi dell'input girano nello stesso frame, prima di _process.
func _unhandled_input(event: InputEvent) -> void:
	if handle_event(event):
		get_viewport().set_input_as_handled()


## Logica dell'input separata da _unhandled_input (si può chiamare con eventi costruiti a mano).
## Restituisce true se l'evento era di gioco.
func handle_event(event: InputEvent) -> bool:
	if not _enabled:
		return false
	if event is InputEventScreenTouch:
		var t := event as InputEventScreenTouch
		var age: int = _touch_age_usec
		_touch_age_usec = 0
		# Tocco "finto" creato dal mouse (emulate_touch_from_mouse): con mouse_as_touch il mouse
		# conta già come dito 0, contarlo due volte farebbe due colpi per clic.
		if mouse_as_touch and t.device == InputEvent.DEVICE_ID_EMULATION:
			return false
		# Dito fermo da mezzo secondo: Godot su Android manda una seconda pressione dello stesso dito.
		# Non è un colpo, e trattarla da pressione spezzerebbe la nota lunga che il dito sta tenendo.
		if t.pressed and t.long_press:
			return _game_touches.has(t.index)
		if t.pressed:
			if _is_blocked(t.position):
				return false
			_game_touches[t.index] = true
			_emit(_tracker.touch_down(t.index, _lane_at(t.position)), _now(age))
			return true
		if not _game_touches.has(t.index):
			return false  # dito partito su un pulsante: il rilascio è suo
		_game_touches.erase(t.index)
		_emit(_tracker.touch_up(t.index), _now(age))
		return true
	if event is InputEventScreenDrag:
		var d := event as InputEventScreenDrag
		if not _game_touches.has(d.index):
			return false
		_emit(_tracker.touch_move(d.index, _lane_at(d.position)), _now())
		return true
	if event is InputEventKey:
		var k := event as InputEventKey
		if k.echo:
			return false
		# Oltre all'ora vera si toglie il ritardo proprio della tastiera (Impostazioni → Offset).
		var key_age: int = _key_age_usec + roundi(Settings.keyboard_delay_ms * 1000.0)
		_key_age_usec = 0
		var lane: int = KeyLaneMap.lane_for(_key_lanes, int(k.keycode), int(k.physical_keycode))
		if lane < 0:
			return false
		_emit(_tracker.key_down(lane) if k.pressed else _tracker.key_up(lane), _now(key_age))
		return true
	if mouse_as_touch and event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		# I clic "emulati" da un touchscreen vero arrivano già come ScreenTouch: li scartiamo.
		if mb.button_index != MOUSE_BUTTON_LEFT or mb.device == InputEvent.DEVICE_ID_EMULATION:
			return false
		if mb.pressed:
			if _is_blocked(mb.position):
				return false
			_mouse_down = true
			_emit(_tracker.touch_down(MOUSE_FINGER, _lane_at(mb.position)), _now())
			return true
		# IL BUG del wizard: qui il rilascio veniva sempre consumato, anche quando la pressione era
		# andata a un pulsante. Ora si prende solo il rilascio di un clic iniziato come colpo.
		if not _mouse_down:
			return false
		_mouse_down = false
		_emit(_tracker.touch_up(MOUSE_FINGER), _now())
		return true
	if mouse_as_touch and _mouse_down and event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		_emit(_tracker.touch_move(MOUSE_FINGER, _lane_at(mm.position)), _now())
		return true
	return false


func _lane_at(p: Vector2) -> int:
	return TouchLayout.mania_lane_at(_mania_zones, p)


## p in coordinate del viewport (quelle degli eventi in _unhandled_input).
func _is_blocked(p: Vector2) -> bool:
	for r in blocked_rects:
		if r.has_point(p):
			return true
	for i in range(_blocked_controls.size() - 1, -1, -1):
		var c: Control = _blocked_controls[i]
		if not is_instance_valid(c):
			_blocked_controls.remove_at(i)  # liberato senza unregister: lo dimentichiamo
			continue
		if c.is_visible_in_tree() and Rect2(Vector2.ZERO, c.size).has_point(c.make_canvas_position_local(p)):
			return true
	return false


## Tempo della canzone all'istante dell'evento, avvenuto age_usec microsecondi fa.
func _now(age_usec: int = 0) -> float:
	return _clock.time_ms_ago(age_usec) if _clock != null else 0.0


func _emit(events: Array[Vector2i], t: float) -> void:
	for e in events:
		if e.y == 1:
			lane_pressed.emit(e.x, t)
		else:
			lane_released.emit(e.x, t)


# ------------------------------------------------------------------ zone (API congelata)

## Zone di tocco 4K (Rect2 in coordinate del viewport): lo schermo intero tagliato in quattro,
## con i confini e l'altezza scelti nelle Impostazioni. Usata anche dall'editor per l'anteprima.
static func compute_mania_zones(viewport_size: Vector2) -> Array[Rect2]:
	return TouchLayout.mania_zones(Rect2(Vector2.ZERO, viewport_size), Settings.touch_splits(),
			Settings.touch_zone_top)


## Area sicura (DisplayServer.get_display_safe_area()) convertita in coordinate del viewport.
## Su PC in finestra l'area sicura dello schermo non riguarda la finestra: si usa tutto il
## viewport (meno debug_insets, per simulare un notch).
static func viewport_safe_rect(viewport_size: Vector2) -> Rect2:
	if OS.has_feature("mobile") and DisplayServer.get_name() != "headless":
		return TouchLayout.safe_rect_in_viewport(viewport_size, DisplayServer.get_display_safe_area(),
				DisplayServer.window_get_position(), DisplayServer.window_get_size(), debug_insets)
	return TouchLayout.safe_rect_in_viewport(viewport_size, Rect2i(), Vector2i.ZERO, Vector2i.ZERO, debug_insets)
