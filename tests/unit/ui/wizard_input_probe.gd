## Prova d'input VERO sul wizard dell'offset, con gli autoload attivi (la lancia test_wizard_input.gd
## in un processo Godot separato: il runner dei test unitari non ha autoload né frame).
##   godot --headless --path . res://tests/unit/ui/wizard_input_probe.tscn
## Gli eventi passano da Input.parse_input_event, come quelli del sistema operativo: il mouse fa da
## dito (mouse_as_touch su PC), quindi è proprio il caso del bug «si apre ma non si preme nulla».
## Stampa una riga "PROBLEMA ..." per ogni difetto e "PROVA WIZARD: n problemi"; esce con 0 se n = 0.
extends Node

var _problems: int = 0
var _presses: int = 0
var _router_taps: int = 0


func _ready() -> void:
	# Headless: la finestra radice è 64×64. La portiamo alla base del progetto.
	get_window().size = Vector2i(1280, 720)
	for mode in [BeatmapData.Mode.MANIA, BeatmapData.Mode.TAIKO]:
		await _run(mode)
	await _practice_panel()
	await _skip_button_blocks()
	await _music_service()
	await _player_card()
	for line in (load("res://tests/unit/ui/router_cases.gd").new() as TestCase).run_all():
		if not line.begins_with("OK|"):
			_fail("router: " + line.substr(5))
	print("PROVA WIZARD: %d problemi" % _problems)
	get_tree().quit(0 if _problems == 0 else 1)


func _fail(msg: String) -> void:
	_problems += 1
	print("PROBLEMA ", msg)


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _run(mode: int) -> void:
	var name: String = "Tamburo" if mode == BeatmapData.Mode.TAIKO else "4K"
	var w: CalibrationWizard = (load("res://src/ui/screens/calibration_wizard.tscn") as PackedScene).instantiate()
	add_child(w)
	await _frames(4)
	w._router.lane_pressed.connect(func(_l: int, _t: float) -> void: _router_taps += 1)
	if mode == BeatmapData.Mode.TAIKO:
		w._change_mode(mode)
		await _frames(3)

	# --- fase 0: il pulsante principale ha il focus della tastiera
	var focus: Control = get_viewport().gui_get_focus_owner()
	if focus == null or not (focus is Button) or not (focus as Button).text.begins_with("Inizia"):
		_fail("%s fase 0: focus su %s invece che su «Inizia»" % [name, focus])

	# --- fase 0: ogni profilo si seleziona con un clic (mouse = dito su PC)
	var chips: Array[Button] = _profile_chips(w)
	if chips.size() != OffsetConfig.PROFILE_IDS.size():
		_fail("%s fase 0: %d pulsanti profilo" % [name, chips.size()])
	for i in chips.size():
		var b: Button = chips[i]
		if not await _click_counts(b):
			_fail("%s fase 0: il clic su «%s» non arriva al pulsante" % [name, b.text])
		elif w._flow.profile != OffsetConfig.PROFILE_IDS[i]:
			_fail("%s fase 0: dopo il clic su «%s» il profilo è %s" % [name, b.text, w._flow.profile])
	# un tocco vero (ScreenTouch) su un profilo non diventa un colpo e non va perso
	var taps_before: int = _lane_presses(w)
	await _touch(chips[0].get_global_rect().get_center(), 3)
	if _lane_presses(w) != taps_before:
		_fail("%s fase 0: un tocco sul pannello è diventato un colpo" % name)

	# --- «Esci» chiede conferma; «Continua» la chiude
	var esci: Button = _find_button(w._panel_buttons, "Esci")
	if esci == null or not await _click_counts(esci):
		_fail("%s fase 0: «Esci» non risponde" % name)
	elif not w._confirm.visible:
		_fail("%s fase 0: «Esci» non apre la conferma" % name)
	else:
		w._confirm.dismiss()
		await _frames(2)

	# --- «Inizia» porta all'introduzione della fase 1
	var inizia: Button = _find_button(w._panel_buttons, "Inizia")
	if inizia == null or not await _click_counts(inizia):
		_fail("%s fase 0: «Inizia» non risponde" % name)
	await _frames(3)
	if not w._listen_intro:
		_fail("%s: dopo «Inizia» non si è nella fase 1" % name)
	focus = get_viewport().gui_get_focus_owner()
	if focus == null or not (focus as Button).text.begins_with("Avvia"):
		_fail("%s fase 1: focus su %s invece che su «Avvia l'ascolto»" % [name, focus])

	# --- fase 1 in corso: Invio sul pulsante col focus avvia l'ascolto, poi i tocchi contano
	await _key(KEY_ENTER)
	await _frames(3)
	if w._flow.step != CalibrationFlow.Step.LISTEN:
		_fail("%s: Invio non avvia l'ascolto" % name)
	# Senza audio vero (headless) l'orologio può arrivare in fondo all'ascolto: lo fermiamo, i colpi
	# li conta il segnale del router.
	w._running = false
	var before: int = _lane_presses(w)
	await _click(_play_point(w))
	if _lane_presses(w) != before + 1:
		_fail("%s fase 1: il clic sulla zona di gioco non è un colpo (%d → %d)" % [name, before, _lane_presses(w)])
	before = _lane_presses(w)
	await _touch(_play_point(w), 5)
	if _lane_presses(w) != before + 1:
		_fail("%s fase 1: il tocco sulla zona di gioco non è un colpo" % name)
	# un tocco su «Annulla» annulla (il pulsante lo riceve) e non è un colpo
	var annulla: Button = _find_button(w._mini_row, "Annulla")
	before = _lane_presses(w)
	if annulla == null:
		_fail("%s fase 1: manca «Annulla»" % name)
	else:
		await _touch(annulla.get_global_rect().get_center(), 4)
		await _frames(2)
		if _lane_presses(w) != before:
			_fail("%s fase 1: il tocco su «Annulla» è diventato un colpo" % name)
		if not w._listen_intro:
			_fail("%s fase 1: il tocco su «Annulla» non è arrivato al pulsante" % name)
		if w._router.enabled:
			_fail("%s: router acceso con il pannello grande" % name)
	w._release_audio()
	w.queue_free()
	await _frames(2)


## v0.6 (piano 3.5): un tocco sul pulsante "Salta" non è mai un colpo sulle colonne.
func _skip_button_blocks() -> void:
	var clock := SongClock.new()
	add_child(clock)
	var router := TouchInputRouter.new()
	add_child(router)
	router.setup(clock, BeatmapData.Mode.MANIA, 4)
	var b := SkipButton.new()
	add_child(b)
	router.register_blocked_control(b)
	b.size = SkipButton.SKIP_BUTTON_MIN_SIZE
	b.position = Vector2(1280, 720) - b.size - Vector2(20, 20)
	b.visible = true
	await _frames(2)
	var t := InputEventScreenTouch.new()
	t.index = 3
	t.pressed = true
	t.position = b.get_global_rect().get_center()
	if router.handle_event(t):
		_fail("Salta: il tocco sul pulsante è diventato un colpo")
	b.visible = false
	t.index = 4
	if not router.handle_event(t):
		_fail("Salta: con il pulsante nascosto il tocco non arriva al gioco")
	for n: Node in [b, router, clock]:
		n.queue_free()
	await _frames(2)


## Pannello pratica (v0.4): nella fascia destra del budget spaziale (x >= larghezza − 160), dentro
## l'area sicura anche con un notch a destra, bersagli >= 72 px, linguetta che blocca solo sé stessa.
func _practice_panel() -> void:
	var saved: bool = Settings.practice_panel_collapsed
	for vs: Vector2 in [Vector2(960, 720), Vector2(1280, 720), Vector2(1680, 720)]:
		for notch in [0.0, 80.0]:
			var safe := Rect2(0, 0, vs.x - notch, vs.y)
			var p := PracticePanel.new()
			add_child(p)
			await _frames(2)
			p.set_info(1000.0, 5000.0, 1.0)
			p.place(safe, 140.0, safe.end.y - 12.0)
			await _frames(2)
			var label: String = "pratica %dx%d notch %d" % [vs.x, vs.y, notch]
			var r: Rect2 = p.get_global_rect()
			if r.position.x < vs.x - 160.0 - notch or r.end.x > safe.end.x + 0.5 or r.position.y < 140.0 or r.end.y > safe.end.y:
				_fail("%s: pannello %s fuori dalla fascia destra o dall'area sicura" % [label, r])
			for b in p.buttons():
				if b.is_visible_in_tree() and (b.size.x < PracticePanel.TARGET or b.size.y < PracticePanel.TARGET):
					_fail("%s: bersaglio «%s» di %s" % [label, b.text, b.size])
			if absf(r.get_center().y - (140.0 + safe.end.y - 12.0) * 0.5) > 1.0:
				_fail("%s: non centrato in altezza" % label)
			p.set_collapsed(true, false)
			p.place(safe, 140.0, safe.end.y - 12.0)
			await _frames(1)
			if p.size.x > PracticePanel.TARGET + 10.0 or p.get_global_rect().end.x > safe.end.x + 0.5:
				_fail("%s: linguetta larga %.0f" % [label, p.size.x])
			p.queue_free()
	if PracticePanel.initial_collapsed(Vector2(960, 720), false) != true or PracticePanel.initial_collapsed(Vector2(1280, 720), false) != false:
		_fail("pratica: stato iniziale ridotto sbagliato per l'aspect")
	Settings.practice_panel_collapsed = saved


## MusicService (istanza nuova, non l'autoload), v0.7 a intenti: silenzio in partita, ripresa
## dal punto giusto, pausa dell'utente, app in background, musica nei menu disattivata,
## passaggio al Song Select e canzone appena giocata nei Risultati.
func _music_service() -> void:
	var saved_menus: bool = Settings.music_in_menus
	Settings.music_in_menus = true
	var ms: Node = load("res://src/runtime/music_service.gd").new()
	add_child(ms)
	var info := BeatmapInfo.new()
	info.osu_path = "res://prova.osu"
	info.audio_path = "res://prova.ogg"
	ms.set("current", info)
	(ms.get("load_state") as MusicLoadState).playing_path = info.audio_path
	ms.set("intent", MusicIntent.hub())
	ms.call("_start_on_new_deck", _silence(20.0), 5.0, 0.2)
	_settle(ms)
	if not ms.is_playing():
		_fail("musica: non parte nell'hub")
	ms.apply_intent(MusicIntent.silent(&"gameplay"))
	_settle(ms)
	if ms.is_playing():
		_fail("musica: suona durante la partita")
	var paused_at: float = ms.get_playback_time_ms()
	ms.apply_intent(MusicIntent.hub())
	_settle(ms)
	if not ms.is_playing():
		_fail("musica: non riprende tornando all'hub")
	elif absf(ms.get_playback_time_ms() - paused_at) > 1000.0:
		_fail("musica: riprende da %.0f ms invece che da %.0f" % [ms.get_playback_time_ms(), paused_at])
	ms.toggle_pause()
	ms.apply_intent(MusicIntent.silent(&"calibrazione"))
	ms.apply_intent(MusicIntent.hub())
	_settle(ms)
	if ms.is_playing():
		_fail("musica: riparte da sola dopo una pausa dell'utente")
	ms.toggle_pause()
	_settle(ms)
	ms.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	_settle(ms)
	if ms.is_playing():
		_fail("musica: suona con l'app in background")
	ms.notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	_settle(ms)
	if not ms.is_playing():
		_fail("musica: non riprende al ritorno dell'app")
	if ms.take_over("res://altra.ogg") >= 0.0:
		_fail("musica: take_over di un'altra canzone dà una posizione")
	_settle(ms)
	if ms.is_playing():
		_fail("musica: il servizio suona sopra l'anteprima del Song Select")
	ms.apply_intent(MusicIntent.hub())
	_settle(ms)
	if ms.take_over("res://prova.ogg") < 0.0:
		_fail("musica: take_over della stessa canzone non dà la posizione")
	# Regressione v0.6: dopo la partita i Risultati devono chiedere la mappa GIOCATA, non il
	# brano dell'hub rimasto sul deck.
	var played := BeatmapInfo.new()
	played.osu_path = "res://giocata.osu"
	played.audio_path = "res://giocata.ogg"
	ms.record_started_chart(played)
	ms.apply_intent(MusicIntent.silent(&"gameplay"))
	ms.apply_intent(MusicIntent.results())
	if ms.get("current") != played or (ms.get("load_state") as MusicLoadState).requested_path != played.audio_path:
		_fail("musica: i Risultati non chiedono la canzone appena giocata")
	for i in 20:
		ms.call("_process", 0.05)
		if not ms.has_pending_load():
			break
	Settings.music_in_menus = false
	ms.call("_on_setting_changed", "music_in_menus")
	_settle(ms)
	if ms.is_playing():
		_fail("musica: suona con «musica nei menu» spenta")
	Settings.music_in_menus = saved_menus
	ms.queue_free()
	await _frames(1)


## Fa avanzare dissolvenze e ritardi della musica senza aspettare il tempo vero.
func _settle(ms: Node) -> void:
	for i in 6:
		ms.call("_process", 0.2)


func _silence(sec: float) -> AudioStreamWAV:
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = 22050
	var data := PackedByteArray()
	data.resize(int(sec * 22050) * 2)
	w.data = data
	return w


## Card del player nell'hub: i pulsanti agiscono solo sull'audio, il resto apre il Song Select.
func _player_card() -> void:
	var info := BeatmapInfo.new()
	info.osu_path = "res://prova.osu"
	info.title = "Brano di prova"
	var card := MusicPlayerCard.new()
	card.size = Vector2(560, MusicPlayerCard.HEIGHT)
	card.position = Vector2(40, 40)
	add_child(card)
	await _frames(2)
	MusicService.metadata_changed.emit(info)
	await _frames(2)
	var opened: Array[String] = []
	card.open_requested.connect(func(p: String) -> void: opened.append(p))
	var was_paused: bool = MusicService.user_paused
	await _click(card.get("_play").get_global_rect().get_center())
	if opened.size() > 0:
		_fail("player: Play/Pausa apre il Song Select")
	if MusicService.user_paused == was_paused:
		_fail("player: Play/Pausa non cambia la riproduzione")
	await _click(card.get("_title").get_global_rect().get_center())
	if opened.size() != 1 or opened[0] != info.osu_path:
		_fail("player: il tocco sul titolo non apre il Song Select su quella mappa (%s)" % [opened])
	MusicService.user_paused = was_paused
	MusicService.metadata_changed.emit(MusicService.current)
	card.queue_free()
	await _frames(1)


# ------------------------------------------------------------------ eventi

## Punto della finestra corrispondente a un punto del canvas (stretch del progetto compreso).
func _to_window(canvas_pos: Vector2) -> Vector2:
	return get_viewport().get_final_transform() * canvas_pos


func _click(canvas_pos: Vector2) -> void:
	var p: Vector2 = _to_window(canvas_pos)
	var mm := InputEventMouseMotion.new()
	mm.position = p
	mm.global_position = p
	Input.parse_input_event(mm)
	for pressed in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
		e.pressed = pressed
		e.position = p
		e.global_position = p
		Input.parse_input_event(e)
		await get_tree().process_frame


func _touch(canvas_pos: Vector2, index: int) -> void:
	for pressed in [true, false]:
		var t := InputEventScreenTouch.new()
		t.index = index
		t.pressed = pressed
		t.position = _to_window(canvas_pos)
		Input.parse_input_event(t)
		await get_tree().process_frame


func _key(code: Key) -> void:
	for pressed in [true, false]:
		var k := InputEventKey.new()
		k.keycode = code
		k.physical_keycode = code
		k.pressed = pressed
		Input.parse_input_event(k)
		await get_tree().process_frame


## true se il clic al centro del pulsante emette `pressed`.
func _click_counts(b: Button) -> bool:
	await get_tree().process_frame
	_presses = 0
	var cb := func() -> void: _presses += 1
	b.pressed.connect(cb)
	await _click(b.get_global_transform_with_canvas() * (b.size * 0.5))
	if is_instance_valid(b) and b.pressed.is_connected(cb):
		b.pressed.disconnect(cb)
	return _presses > 0


# ------------------------------------------------------------------ ricerca nel wizard

func _profile_chips(w: CalibrationWizard) -> Array[Button]:
	var out: Array[Button] = []
	for c in w._panel_col.get_children():
		if c is HFlowContainer:
			for b in c.get_children():
				out.append(b as Button)
	return out


func _find_button(root: Node, prefix: String) -> Button:
	for c in root.get_children():
		if c is Button and (c as Button).text.begins_with(prefix):
			return c
	return null


## Colpi emessi dal router (contati dal segnale, in qualsiasi fase).
func _lane_presses(_w: CalibrationWizard) -> int:
	return _router_taps


## Un punto della zona di gioco (una corsia lo riconosce) lontano da pannelli e titolo.
func _play_point(w: CalibrationWizard) -> Vector2:
	var vs: Vector2 = get_viewport().get_visible_rect().size
	for y in range(int(vs.y) - 30, 0, -40):
		for x in range(20, int(vs.x), 40):
			var p := Vector2(x, y)
			var lane: int = TouchLayout.taiko_lane_at(w._router.taiko_zones(), p) if w._taiko != null \
					else TouchLayout.mania_lane_at(w._router.mania_zones(), p)
			if lane < 0:
				continue
			var free: bool = true
			for c: Control in [w._mini, w._top, w._panel, w._hint]:
				if c.is_visible_in_tree() and c.get_global_rect().grow(8.0).has_point(p):
					free = false
			if free:
				return p
	return vs * 0.5
