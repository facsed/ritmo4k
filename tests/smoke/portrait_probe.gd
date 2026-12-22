## Sonda dei menu in verticale e dei temi: apre ogni schermata dal Router vero con la finestra
## dritta e controlla che niente esca dai lati e che i colori siano quelli del tema.
## Fuori dalla suite (serve una finestra): avviare portrait_probe.tscn; stampa il numero di errori.
extends Node

var errors: int = 0


func check(ok: bool, what: String) -> void:
	if not ok:
		errors += 1
		print("ERRORE ", what)


func _ready() -> void:
	# Il Router cambia la scena corrente: la sonda resta appesa alla radice.
	await get_tree().process_frame
	reparent(get_tree().root)
	get_tree().current_scene = null
	var window: Window = get_window()
	for win: Vector2i in [Vector2i(540, 960), Vector2i(540, 1170), Vector2i(720, 960)]:
		window.size = win
		for theme_id: String in [HubTheme.AMETISTA, HubTheme.CREMISI]:
			Settings.hub_theme = theme_id
			for path: String in [Router.HUB, Router.SONG_SELECT, Router.SETTINGS, Router.IMPORT, Router.CALIBRATION, Router.RESULTS]:
				Router.goto(path)
				await get_tree().create_timer(0.7).timeout
				var screen := get_tree().current_scene as UiScreen
				check(screen != null, "%s non aperta" % path)
				if screen == null:
					continue
				var where: String = "%s %s %s" % [path.get_file(), win, theme_id]
				check(window.content_scale_size.x == screen.portrait_width(), "larghezza logica %s: %s" % [window.content_scale_size, where])
				check(Palette.NIGHT == Color(str(HubTheme.by_id(theme_id).menu["NIGHT"])), "colori: " + where)
				_inside(screen, where)
	window.size = Vector2i(1280, 720)
	await get_tree().create_timer(0.3).timeout
	check(window.content_scale_size == UiScreen.BASE, "orizzontale: base %s" % window.content_scale_size)
	print("portrait_probe: errori ", errors)
	get_tree().quit(mini(errors, 1))


## Pulsanti e campi visibili dentro i lati dello schermo (le righe che scorrono possono uscire in basso).
func _inside(screen: UiScreen, where: String) -> void:
	var wide: float = screen.get_viewport_rect().size.x
	for node in screen.find_children("*", "Control", true, false):
		var item := node as Control
		if not item.is_visible_in_tree() or not (item is BaseButton or item is LineEdit or item is Range or item is OptionButton):
			continue
		var r: Rect2 = item.get_global_rect()
		check(r.position.x >= -0.5 and r.end.x <= wide + 0.5, "%s: %s x %.0f–%.0f su %.0f" % [where, item.name, r.position.x, r.end.x, wide])
