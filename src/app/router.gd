## Navigazione tra le schermate (autoload "Router"). Proprietario: Orchestrator.
## I percorsi delle scene sono CONGELATI: ogni agente crea la propria scena a quel percorso.
extends Node

const HUB := "res://src/ui/screens/main_hub.tscn"                 ## Agent C
const SONG_SELECT := "res://src/ui/screens/song_select.tscn"      ## Agent C
const GAMEPLAY := "res://src/gameplay/gameplay_screen.tscn"       ## Agent B
const RESULTS := "res://src/ui/screens/results_screen.tscn"       ## Agent C
const SETTINGS := "res://src/ui/screens/settings_screen.tscn"     ## Agent C (skin, touch layout, audio, tasti)
const CALIBRATION := "res://src/ui/screens/calibration_wizard.tscn"  ## Agent C
const IMPORT := "res://src/ui/screens/import_screen.tscn"         ## Agent C

## Pila delle schermate visitate, per il tasto Indietro (Android) / Esc.
var _history: PackedStringArray = []
## Contatore delle prestazioni: uno solo, sopra tutte le schermate. Null se spento.
var _perf: PerfOverlay


func _ready() -> void:
	# Su Android il tasto Indietro arriva come richiesta di chiusura: lo gestiamo noi.
	get_tree().set_auto_accept_quit(false)
	# Opzione distinta e attiva di serie: senza questa riga Godot chiude il gioco a ogni Indietro.
	get_tree().quit_on_go_back = false
	# Tema globale: assegnato alla finestra principale, vale per tutte le schermate
	# (il tema è costruito da codice, quindi non può stare in project.godot come file .tres).
	get_tree().root.theme = UiTheme.get_theme()
	Settings.changed.connect(_on_setting_changed)
	_apply_orientation(false)
	_update_perf()
	add_child(DisplayRate.new())
	add_child(GameThread.new())
	var latency := DeviceLatency.new()
	latency.measured.connect(Settings.adopt_measured_latency)
	add_child(latency)


## F11 vale in ogni schermata. In _input, così l'evento non arriva alla partita né ai pulsanti;
## la riassegnazione dei tasti nelle Impostazioni lo riceve prima di questo autoload.
func _input(event: InputEvent) -> void:
	if OS.has_feature("mobile") or not FullscreenPolicy.is_toggle(event, Settings.keys_mania):
		return
	get_viewport().set_input_as_handled()
	Settings.set_value("fullscreen", not Settings.fullscreen)


## Va a una schermata e svuota la cronologia (es. tornare all'hub senza cicli).
func goto_root(scene_path: String) -> void:
	_history.clear()
	goto(scene_path, false)


func goto(scene_path: String, remember: bool = true) -> void:
	var current: Node = get_tree().current_scene
	if remember and current != null and current.scene_file_path != "":
		_history.append(current.scene_file_path)
	if not ResourceLoader.exists(scene_path):
		push_error("[Router] Scena mancante: " + scene_path)
		return
	# Prima del cambio di scena, così la schermata nuova nasce già con le misure giuste.
	_apply_orientation(scene_path == GAMEPLAY)
	get_tree().change_scene_to_file.call_deferred(scene_path)


func _on_setting_changed(key: String) -> void:
	if key == "menu_orientation":
		_apply_orientation(false)  # si cambia solo dalle Impostazioni, che sono un menu
	elif key == "perf_overlay":
		_update_perf()


func _apply_orientation(in_game: bool) -> void:
	if OS.has_feature("mobile"):
		DisplayServer.screen_set_orientation(OrientationPolicy.target(in_game, Settings.menu_orientation, Settings.mania_layout))


func _update_perf() -> void:
	var mode: String = PerfOverlay.requested_mode(Settings.perf_overlay, OS.get_cmdline_user_args())
	if mode == PerfOverlay.OFF:
		if _perf != null:
			_perf.queue_free()
			_perf = null
		return
	if _perf == null:
		_perf = PerfOverlay.new()
		_perf.log_to_console = "--perf-log" in OS.get_cmdline_user_args()
		add_child(_perf)
	_perf.set_mode(mode)


## Torna alla schermata precedente (o all'hub).
func back() -> void:
	if _history.is_empty():
		goto(HUB, false)
		return
	var prev: String = _history[_history.size() - 1]
	_history.remove_at(_history.size() - 1)
	goto(prev, false)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		var scene: Node = get_tree().current_scene
		# Una schermata può gestire Indietro da sola definendo handle_back() -> bool.
		if scene != null and scene.has_method("handle_back") and scene.call("handle_back"):
			return
		back()
	elif what == NOTIFICATION_WM_CLOSE_REQUEST:
		get_tree().quit()
