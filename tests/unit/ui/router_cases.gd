## TouchInputRouter v0.4: quali eventi prende (e quindi toglie alla GUI) e quali lascia passare.
## Regressione del wizard: il rilascio di un clic partito su un pulsante non è un evento di gioco.
## Non si chiama test_*.gd: il router usa Settings (autoload), che il runner dei test unitari non ha.
## Lo esegue wizard_input_probe.gd (processo Godot con autoload), lanciato da test_wizard_input.gd.
extends TestCase


func _router() -> TouchInputRouter:
	var r := TouchInputRouter.new()
	r.mouse_as_touch = true
	return r


func _mouse(pressed: bool, p: Vector2) -> InputEventMouseButton:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = pressed
	e.position = p
	return e


func _touch(index: int, pressed: bool, p: Vector2, device: int = 0) -> InputEventScreenTouch:
	var t := InputEventScreenTouch.new()
	t.index = index
	t.pressed = pressed
	t.position = p
	t.device = device
	return t


func test_rilascio_di_un_clic_su_un_pulsante_non_e_di_gioco() -> void:
	var r := _router()
	r.blocked_rects = [Rect2(0, 0, 100, 100)]
	assert_false(r.handle_event(_mouse(true, Vector2(50, 50))), "pressione sul pulsante: alla GUI")
	assert_false(r.handle_event(_mouse(false, Vector2(50, 50))), "e anche il rilascio (era il bug)")
	r.free()


func test_clic_di_gioco_preso_intero() -> void:
	var r := _router()
	assert_true(r.handle_event(_mouse(true, Vector2(500, 500))))
	assert_true(r.handle_event(_mouse(false, Vector2(500, 500))))
	assert_false(r.handle_event(_mouse(false, Vector2(500, 500))), "un secondo rilascio non è di nessun colpo")
	r.free()


func test_dita_partite_sui_pannelli_restano_ai_pannelli() -> void:
	var r := _router()
	r.blocked_rects = [Rect2(0, 0, 100, 100)]
	assert_false(r.handle_event(_touch(2, true, Vector2(10, 10))))
	var drag := InputEventScreenDrag.new()
	drag.index = 2
	drag.position = Vector2(500, 500)
	assert_false(r.handle_event(drag), "trascinamento di un dito non di gioco")
	assert_false(r.handle_event(_touch(2, false, Vector2(500, 500))))
	assert_true(r.handle_event(_touch(3, true, Vector2(500, 500))))
	assert_true(r.handle_event(_touch(3, false, Vector2(500, 500))))
	r.free()


func test_tocco_emulato_dal_mouse_non_conta_due_volte() -> void:
	var r := _router()
	assert_false(r.handle_event(_touch(0, true, Vector2(500, 500), InputEvent.DEVICE_ID_EMULATION)))
	var m := _mouse(true, Vector2(500, 500))
	m.device = InputEvent.DEVICE_ID_EMULATION
	assert_false(r.handle_event(m), "clic emulato da un touchscreen vero: arriva già come tocco")
	r.free()


func test_spento_lascia_tutto_alla_gui() -> void:
	var r := _router()
	var released: Array[int] = []
	r.lane_released.connect(func(l: int, _t: float) -> void: released.append(l))
	r.set_enabled(false)
	assert_false(r.enabled)
	assert_false(r.handle_event(_mouse(true, Vector2(500, 500))))
	r.enabled = true  # la proprietà passa da set_enabled
	assert_true(r.enabled)
	assert_true(r.handle_event(_touch(1, true, Vector2(500, 500))))
	r.set_enabled(false)
	assert_false(r.handle_event(_touch(1, false, Vector2(500, 500))), "spento: niente rilasci dopo")
	r.free()


## Android: dopo mezzo secondo a dito fermo arriva una seconda pressione (long_press).
func test_dito_fermo_non_spezza_la_nota_lunga() -> void:
	var r := _router()
	r._mania_zones = TouchInputRouter.compute_mania_zones(Vector2(1000, 1000))
	var log: Array[String] = []
	r.lane_pressed.connect(func(_l: int, _t: float) -> void: log.append("giù"))
	r.lane_released.connect(func(_l: int, _t: float) -> void: log.append("su"))
	r.handle_event(_touch(0, true, Vector2(500, 900)))
	var held := _touch(0, true, Vector2(500, 900))
	held.long_press = true
	assert_true(r.handle_event(held), "è ancora il dito di gioco")
	assert_eq(log, ["giù"] as Array[String], "nessun rilascio e nessun colpo in più")
	r.handle_event(_touch(0, false, Vector2(500, 900)))
	assert_eq(log, ["giù", "su"] as Array[String], "un solo rilascio, alla fine")
	r.free()


## Il colpo vale all'istante del tocco e non a quello in cui Godot lo consegna.
func test_tocco_datato_all_istante_vero() -> void:
	var r := _router()
	r._mania_zones = TouchInputRouter.compute_mania_zones(Vector2(1000, 1000))
	var c := SongClock.new()
	c._running = true
	c._smoother.unfreeze(Time.get_ticks_usec())
	r._clock = c
	var times: Array[float] = []
	r.lane_pressed.connect(func(_l: int, t: float) -> void: times.append(t))
	r._times.record(0, true, Time.get_ticks_usec() - 30_000)
	var e := _touch(0, true, Vector2(500, 900))
	r._input(e)
	r.handle_event(e)
	assert_almost(c.time_ms() - times[0], 30.0, 3.0, "30 ms prima della consegna")
	c.free()
	r.free()
