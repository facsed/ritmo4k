## Base comune di tutte le schermate dell'interfaccia.
## - applica il tema procedurale alla radice (finché non c'è un tema globale nel project.godot);
## - disegna lo sfondo e crea `safe` (margini della safe area) con dentro `body`;
## - Esc / tasto Indietro: chiama `handle_back()` e, se la schermata non lo gestisce, `Router.back()`;
## - dissolvenza d'entrata di 150 ms;
## - modalità "foto" per la verifica visiva su PC: con `-- --foto=C:/percorso.png` salva uno
##   screenshot dopo qualche frame ed esce. Opzioni: `--size=1600x720`, `--attesa=40` (frame).
## Le sottoclassi implementano `_build()` (costruzione dei figli da codice).
class_name UiScreen
extends Control

var safe: UiSafeArea
## Contenitore principale dentro i margini sicuri.
var body: Control

var _photo_path: String = ""


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	# Prova di un tema da riga di comando: cambia solo la memoria, non il profilo.
	if user_args().has("tema"):
		Settings.hub_theme = str(user_args()["tema"])
	HubTheme.activate(Settings.hub_theme)
	theme = UiTheme.get_theme()
	var bg := ColorRect.new()
	bg.color = Palette.NIGHT
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)
	_add_backdrop()
	safe = UiSafeArea.new()
	add_child(safe)
	body = Ui.vbox()
	safe.add_child(body)
	_build()
	modulate.a = 0.0
	create_tween().tween_property(self, "modulate:a", 1.0, 0.15)
	_setup_photo_mode()


## Da sovrascrivere: costruisce l'interfaccia dentro `body`.
func _build() -> void:
	pass


## Da sovrascrivere per un fondale decorativo (sotto i margini sicuri).
func _add_backdrop() -> void:
	pass


## Da sovrascrivere: true se la schermata ha gestito Indietro (es. ha chiuso un drawer).
func handle_back() -> bool:
	return false


## Esc su PC fa la stessa cosa del tasto Indietro di Android.
func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		if not handle_back():
			Router.back()


## Argomenti utente `--chiave=valore` dopo `--` sulla riga di comando.
static func user_args() -> Dictionary:
	var out: Dictionary = {}
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--"):
			var kv: PackedStringArray = a.substr(2).split("=", true, 1)
			out[kv[0]] = kv[1] if kv.size() > 1 else "1"
	return out


## True se la schermata gira in modalità foto (per preparare dati dimostrativi).
func is_photo_mode() -> bool:
	return _photo_path != "" or user_args().has("foto")


func _setup_photo_mode() -> void:
	var args: Dictionary = user_args()
	if not args.has("foto") or DisplayServer.get_name() == "headless":
		return
	_photo_path = String(args["foto"])
	if args.has("size"):
		var wh: PackedStringArray = String(args["size"]).split("x")
		if wh.size() == 2:
			get_window().size = Vector2i(int(wh[0]), int(wh[1]))
	var frames: int = int(args.get("attesa", "45"))
	_take_photo_later(frames)


func _take_photo_later(frames: int) -> void:
	for i in frames:
		await get_tree().process_frame
	_on_before_photo()
	# Abbastanza frame perché finiscano le animazioni (drawer, dissolvenze: 150 ms).
	# Anche a tempo: a 240 Hz venti frame durano meno dell'animazione.
	await get_tree().create_timer(0.3).timeout
	for i in 20:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var img: Image = get_viewport().get_texture().get_image()
	DirAccess.make_dir_recursive_absolute(_photo_path.get_base_dir())
	var err: int = img.save_png(_photo_path)
	print("[foto] ", _photo_path, " (", img.get_width(), "x", img.get_height(), ") err=", err)
	get_tree().quit()


## Da sovrascrivere: ultimo ritocco prima dello scatto (es. aprire un drawer con `--azione=`).
func _on_before_photo() -> void:
	pass
