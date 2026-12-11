## Router dell'input di gioco: multitouch raw (InputEventScreenTouch/Drag) + tastiera (+ mouse
## come dito per provare i layout touch su PC). Mappa dito -> corsia con FingerLaneTracker e
## prende il tempo della canzone dal SongClock NEL MOMENTO in cui arriva l'evento (in _input,
## prima del disegno del frame). Niente Button: i Button perdono i tocchi negli accordi.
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
## false = input ignorato (pausa, autoplay).
var enabled: bool = true
## Rettangoli (coordinate del viewport) in cui i tocchi NON sono di gioco (pulsante pausa, pannelli).
var blocked_rects: Array[Rect2] = []

var _clock: SongClock
var _is_taiko: bool = false
var _tracker := FingerLaneTracker.new()
var _mania_zones: Array[Rect2] = []
var _taiko_zones: Array[Dictionary] = []
var _key_lanes: Dictionary = {}   # keycode -> corsia
var _mouse_down: bool = false
var _input_mode := ImmediateInputMode.new()  # Input.use_accumulated_input = false finché siamo nell'albero


## Prepara il router: clock per i timestamp, modalità (BeatmapData.Mode) e tasti da Settings.
func setup(clock: SongClock, mode: int, lanes: int = 4) -> void:
	_clock = clock
	_is_taiko = mode == BeatmapData.Mode.TAIKO
	# 4K: corsia premuta finché un dito la tiene, si può scivolare tra le colonne.
	# Tamburo: ogni tocco è un colpo, niente scivolamento.
	_tracker = FingerLaneTracker.new(lanes, not _is_taiko, not _is_taiko)
	_key_lanes.clear()
	var keys: PackedStringArray = Settings.keys_taiko if _is_taiko else Settings.keys_mania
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


func _exit_tree() -> void:
	_input_mode.release()


func _ready() -> void:
	get_viewport().size_changed.connect(refresh_layout)
	refresh_layout()


## Ricalcola le zone (all'avvio, quando cambia la dimensione o l'orientamento).
func refresh_layout() -> void:
	if not is_inside_tree():
		return
	var vs: Vector2 = get_viewport().get_visible_rect().size
	_mania_zones = compute_mania_zones(vs)
	_taiko_zones = compute_taiko_zones(vs)


func mania_zones() -> Array[Rect2]:
	return _mania_zones


func taiko_zones() -> Array[Dictionary]:
	return _taiko_zones


func is_lane_down(lane: int) -> bool:
	return _tracker.is_lane_down(lane)


## Alza tutte le corsie (pausa, perdita del focus) emettendo i rilasci.
func release_all() -> void:
	_emit(_tracker.release_all(), _now())
	_mouse_down = false


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		release_all()


func _input(event: InputEvent) -> void:
	if handle_event(event):
		get_viewport().set_input_as_handled()


## Logica dell'input separata da _input (si può chiamare con eventi costruiti a mano).
## Restituisce true se l'evento era di gioco.
func handle_event(event: InputEvent) -> bool:
	if not enabled:
		return false
	if event is InputEventScreenTouch:
		var t := event as InputEventScreenTouch
		if t.pressed:
			if _is_blocked(t.position):
				return false
			_emit(_tracker.touch_down(t.index, _lane_at(t.position)), _now())
		else:
			_emit(_tracker.touch_up(t.index), _now())
		return true
	if event is InputEventScreenDrag:
		var d := event as InputEventScreenDrag
		_emit(_tracker.touch_move(d.index, _lane_at(d.position)), _now())
		return true
	if event is InputEventKey:
		var k := event as InputEventKey
		if k.echo:
			return false
		var lane: int = int(_key_lanes.get(int(k.keycode), _key_lanes.get(int(k.physical_keycode), -1)))
		if lane < 0:
			return false
		_emit(_tracker.key_down(lane) if k.pressed else _tracker.key_up(lane), _now())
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
		else:
			_mouse_down = false
			_emit(_tracker.touch_up(MOUSE_FINGER), _now())
		return true
	if mouse_as_touch and _mouse_down and event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		_emit(_tracker.touch_move(MOUSE_FINGER, _lane_at(mm.position)), _now())
		return true
	return false


func _lane_at(p: Vector2) -> int:
	if _is_taiko:
		return TouchLayout.taiko_lane_at(_taiko_zones, p)
	return TouchLayout.mania_lane_at(_mania_zones, p)


func _is_blocked(p: Vector2) -> bool:
	for r in blocked_rects:
		if r.has_point(p):
			return true
	return false


func _now() -> float:
	return _clock.time_ms() if _clock != null else 0.0


func _emit(events: Array[Vector2i], t: float) -> void:
	for e in events:
		if e.y == 1:
			lane_pressed.emit(e.x, t)
		else:
			lane_released.emit(e.x, t)


# ------------------------------------------------------------------ zone (API congelata)

## Zone di tocco 4K (Rect2 in coordinate del viewport), una per colonna, secondo le
## impostazioni (layout, hitbox, larghezza colonne, margine, spostamento) e l'area sicura.
## Usata anche dall'editor del layout touch nelle Impostazioni (Agent C) per l'anteprima.
static func compute_mania_zones(viewport_size: Vector2) -> Array[Rect2]:
	return TouchLayout.mania_zones(viewport_safe_rect(viewport_size), Settings.mania_layout,
			Settings.mania_hitbox_height, Settings.mania_column_width, Settings.mania_bottom_margin,
			Settings.mania_stage_offset_x)


## Zone del Tamburo. Ogni voce: { "lane": TaikoRuleset.Lane, "rect": Rect2 } per i layout a fasce,
## oppure { "lane", "center": Vector2, "inner": float, "outer": float, "side": -1|1 } per "DRUM"
## (inner..outer = distanze dal centro che appartengono alla voce).
static func compute_taiko_zones(viewport_size: Vector2) -> Array[Dictionary]:
	return TouchLayout.taiko_zones(viewport_safe_rect(viewport_size), Settings.taiko_layout,
			Settings.taiko_zone_height, Settings.taiko_drum_inner_radius, Settings.taiko_drum_outer_radius,
			Settings.taiko_rim_whole_screen)


## Area sicura (DisplayServer.get_display_safe_area()) convertita in coordinate del viewport.
## Su PC in finestra l'area sicura dello schermo non riguarda la finestra: si usa tutto il
## viewport (meno debug_insets, per simulare un notch).
static func viewport_safe_rect(viewport_size: Vector2) -> Rect2:
	if OS.has_feature("mobile") and DisplayServer.get_name() != "headless":
		return TouchLayout.safe_rect_in_viewport(viewport_size, DisplayServer.get_display_safe_area(),
				DisplayServer.window_get_position(), DisplayServer.window_get_size(), debug_insets)
	return TouchLayout.safe_rect_in_viewport(viewport_size, Rect2i(), Vector2i.ZERO, Vector2i.ZERO, debug_insets)
