## Sonda della home dal vivo: rotazione, cambio di tema, nome lunghissimo e titolo lunghissimo.
## Fuori dalla suite: avviare home_probe.tscn; stampa il numero di errori.
extends Node

var errors: int = 0


func check(ok: bool, what: String) -> void:
	if not ok:
		errors += 1
		print("ERRORE ", what)


func _ready() -> void:
	await get_tree().process_frame
	var saved_name: String = Game.guest.nickname
	var saved_active: bool = Game.guest.active
	Settings.hub_theme = HubTheme.AMETISTA
	Game.guest.nickname = "WWWWWWWWWWWWWWWWWWWWWWWW"
	Game.guest.active = true
	var vp := SubViewport.new()
	vp.size = Vector2i(1280, 720)
	add_child(vp)
	var hub: MainHub = (load("res://src/ui/screens/main_hub.tscn") as PackedScene).instantiate() as MainHub
	vp.add_child(hub)
	for i in 6:
		await get_tree().process_frame
	var card: MusicPlayerCard = hub._player_card
	card._title.text = "Un titolo lunghissimo che non finisce mai, con versione estesa e sottotitolo (Extended Mix)"
	card._time.text = "1:23:45 / 1:59:59"
	card.set_process(false)  # la musica in corso riscriverebbe il testo di prova
	var first: Array[Rect2] = []
	# Avanti e indietro tra i formati: al ritorno ogni comando deve stare dov'era.
	for size: Vector2i in [Vector2i(1280, 720), Vector2i(1280, 2844), Vector2i(1600, 720), Vector2i(1280, 1422), Vector2i(1280, 960), Vector2i(1280, 720)]:
		vp.size = size
		for i in 4:
			await get_tree().process_frame
		var screen := Rect2(Vector2.ZERO, size).grow(0.5)
		var now: Array[Rect2] = []
		for item: Control in [hub._title, hub._play, hub._import, hub._skin, hub._library_label, hub._theme_pill, hub._access, hub._settings, card, card._track, card._time, card._mode, card._next]:
			var r: Rect2 = item.get_global_rect()
			now.append(r)
			if not item.is_visible_in_tree():
				continue
			check(screen.encloses(r), "%s: %s fuori %s" % [size, item, r])
		for item: Control in [card._track, card._time, card._mode, card._next, card._title]:
			check(not item.is_visible_in_tree() or card.get_global_rect().grow(0.5).encloses(item.get_global_rect()), "%s: %s esce dal lettore" % [size, item])
		check(not card._time.is_visible_in_tree() or not card._track.get_global_rect().intersects(card._time.get_global_rect()), "%s: tempo sulla traccia" % size)
		check(not hub._access.get_global_rect().intersects(hub._settings.get_global_rect()), "accesso sulle impostazioni")
		if first.is_empty():
			first = now
		elif size == Vector2i(1280, 720):
			for i in now.size():
				check(now[i].is_equal_approx(first[i]), "al ritorno la voce %d è cambiata: %s → %s" % [i, first[i], now[i]])
	# La scelta sulle animazioni deve finire nel file delle impostazioni, non solo in memoria.
	hub._on_theme_menu(MainHub.MOTION_ITEM)
	var saved := ConfigFile.new()
	saved.load(Settings.PATH)
	check(saved.get_value("settings", "hub_motion", true) == false, "animazioni spente non salvate")
	check(not hub._sky.stars.is_processing(), "particelle ancora in moto")
	check(not hub.is_processing() and not hub._sky.is_processing(), "home ancora in moto")
	check(float(hub._sky._scene.get_shader_parameter("motion")) == 0.0, "tavola ancora in moto")
	for entry in hub._movers:
		check((entry[0] as Control).offset_transform_position == Vector2.ZERO and (entry[0] as Control).modulate.a == 1.0, "comando fuori posto da fermo: %s" % entry[0])
	hub._on_theme_menu(MainHub.MOTION_ITEM)
	check(hub._sky.stars.is_processing(), "particelle ferme")
	var place: Rect2 = hub._play.get_global_rect()
	hub._sky.beat = 1.0
	hub._sky.look = Vector2.ONE
	hub._process(0.016)
	check(hub._play.get_global_rect().is_equal_approx(place), "il movimento sposta l'area di tocco")
	# Volume: un passo vale 1 %, da 0 a 100.
	var volume := UiLabeledSlider.new("Volume", 0.0, 1.0, 0.01, 0.0, SettingsScreen._fmt_percent)
	add_child(volume)
	for i in 100:
		check(volume.value_label.text == "%d%%" % i, "passo %d: %s" % [i, volume.value_label.text])
		volume._plus.pressed.emit()
	check(volume.value_label.text == "100%" and volume._plus.disabled, "fine corsa del volume")
	volume.queue_free()
	# Cambio di tema dal menu, più volte e in fretta.
	for i in 7:
		hub._on_theme_menu(i % 2 ^ 1)
		await get_tree().process_frame
	check(Settings.hub_theme == HubTheme.CREMISI, "tema scelto: " + Settings.hub_theme)
	check(hub._theme_pill.text.contains("CREMISI"), "etichetta del tema")
	# Tavola a livelli: shader giusto, livelli caricati, gli occhi si chiudono e si riaprono.
	var sky: HubBackdrop = hub._sky
	check(sky._scene.shader == HubBackdrop.LAYERED, "shader della tavola a livelli")
	for key: String in HubBackdrop.LAYERS:
		check(sky._scene.get_shader_parameter(key) is Texture2D, "livello non caricato: " + key)
	sky._blink_at = sky.clock - HubBackdrop.BLINK_SEC * 0.4
	check(is_equal_approx(sky._blink(), 1.0), "occhi non chiusi a metà battito")
	sky._blink_at = sky.clock - HubBackdrop.BLINK_SEC * 1.01
	check(sky._blink() == 0.0 and sky._blink_at > sky.clock, "occhi non riaperti")
	check(card._theme.id == HubTheme.CREMISI, "tinte del lettore")
	await get_tree().create_timer(0.6).timeout
	check(is_equal_approx(hub._sky.modulate.a, 1.0), "dissolvenza rimasta a metà: %.2f" % hub._sky.modulate.a)
	hub._open_profile()
	vp.size = Vector2i(1280, 2844)
	await get_tree().create_timer(0.4).timeout
	var sheet: Rect2 = hub._profile._panel.get_global_rect()
	check(absf(sheet.end.x - 1280.0) < 1.0 and sheet.position.x >= -0.5, "pannello aperto dopo la rotazione: %s" % sheet)
	Settings.set_value("hub_theme", HubTheme.AMETISTA)
	Game.guest.nickname = saved_name
	Game.guest.active = saved_active
	print("home_probe: errori ", errors)
	get_tree().quit(mini(errors, 1))
