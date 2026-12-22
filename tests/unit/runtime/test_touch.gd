## Test della geometria touch (TouchLayout) e della mappa dito -> corsia (FingerLaneTracker).
extends TestCase

const SCHERMO := Rect2(0, 0, 1280, 720)


# ------------------------------------------------------------------ zone 4K

const UGUALI: Array[float] = [0.25, 0.5, 0.75]


func test_quattro_zone_coprono_lo_schermo() -> void:
	var z: Array[Rect2] = TouchLayout.mania_zones(SCHERMO, UGUALI)
	assert_eq(z.size(), 4)
	for i in 4:
		assert_almost(z[i].size.x, 320.0, 0.01, "un quarto dello schermo")
		assert_almost(z[i].size.y, 720.0, 0.01, "tutta l'altezza")
	assert_almost(z[0].position.x, 0.0, 0.01)
	assert_almost(z[3].end.x, 1280.0, 0.01)


func test_nessun_punto_perso() -> void:
	var z: Array[Rect2] = TouchLayout.mania_zones(SCHERMO, [0.21, 0.487, 0.733] as Array[float])
	var previous: int = 0
	for x in range(0, 1281):
		var lane: int = TouchLayout.mania_lane_at(z, Vector2(x, 0 if x % 2 == 0 else 720))
		assert_true(lane == previous or lane == previous + 1, "zone in ordine e senza fessure a x=%d" % x)
		previous = lane
	assert_eq(previous, 3, "anche il bordo destro è dell'ultima zona")
	for i in 3:
		assert_eq(TouchLayout.mania_lane_at(z, Vector2(z[i].end.x, 300)), i + 1, "il confine è della zona a destra")


func test_parte_alta_libera() -> void:
	var z: Array[Rect2] = TouchLayout.mania_zones(SCHERMO, UGUALI, 0.25)
	assert_almost(z[1].position.y, 180.0, 0.01)
	assert_eq(TouchLayout.mania_lane_at(z, Vector2(400, 179)), -1, "sopra la linea")
	assert_eq(TouchLayout.mania_lane_at(z, Vector2(400, 181)), 1)


func test_confini_sempre_validi() -> void:
	for raw: Array in [[0.9, 0.1, 0.5], [0.0, 0.0, 0.0], [1.0, 1.0, 1.0], [NAN, INF, 0.8], []]:
		var splits: Array[float] = []
		splits.assign(raw)
		for r in TouchLayout.mania_zones(SCHERMO, splits):
			assert_true(r.size.x >= TouchLayout.MIN_ZONE * 1280.0 - 0.01, "zona troppo stretta con %s" % [raw])


func test_spostamento_dei_confini() -> void:
	var libero: Array[float] = TouchLayout.move_split(UGUALI, 0, 0.9, false)
	assert_almost(libero[0], 0.4, 0.0001, "si ferma prima del vicino")
	assert_almost(libero[1], 0.5, 0.0001, "il vicino non si muove")
	var specchio: Array[float] = TouchLayout.move_split(UGUALI, 2, 0.7, true)
	assert_almost(specchio[0], 0.3, 0.0001)
	assert_almost(specchio[2], 0.7, 0.0001)
	var storto: Array[float] = TouchLayout.mirror_splits([0.2, 0.6, 0.9] as Array[float])
	assert_almost(storto[0], 0.15, 0.0001, "media delle zone esterne")
	assert_almost(storto[1], 0.5, 0.0001)


func test_area_sicura_in_viewport() -> void:
	# finestra 640×360 a (100, 50); viewport logico 1280×720 (scala 2); area sicura dello schermo
	# che taglia 20 px a sinistra della finestra
	var r: Rect2 = TouchLayout.safe_rect_in_viewport(Vector2(1280, 720), Rect2i(120, 0, 2000, 2000),
			Vector2i(100, 50), Vector2i(640, 360))
	assert_almost(r.position.x, 40.0, 0.01)
	assert_almost(r.end.x, 1280.0, 0.01)
	assert_almost(r.position.y, 0.0, 0.01)
	var finto: Rect2 = TouchLayout.safe_rect_in_viewport(Vector2(1280, 720), Rect2i(), Vector2i.ZERO, Vector2i.ZERO, Vector4(40, 0, 40, 24))
	assert_eq(finto, Rect2(40, 0, 1200, 696), "notch simulato")


# ------------------------------------------------------------------ dito -> corsia

func test_accordo_a_quattro_dita() -> void:
	var t := FingerLaneTracker.new(4)
	var ev: Array[Vector2i] = []
	for f in 4:
		ev.append_array(t.touch_down(f, f))
	assert_eq(ev.size(), 4, "nessun tocco perso")
	for l in 4:
		assert_true(t.is_lane_down(l))


func test_rilascio_legato_allo_stesso_dito() -> void:
	var t := FingerLaneTracker.new(4)
	assert_eq(t.touch_down(7, 2), [Vector2i(2, 1)] as Array[Vector2i])
	# il dito scivola fuori dalle zone: la corsia resta premuta (nota lunga salva)
	assert_eq(t.touch_move(7, -1).size(), 0)
	assert_true(t.is_lane_down(2))
	assert_eq(t.touch_up(7), [Vector2i(2, 0)] as Array[Vector2i], "rilascio sulla corsia del dito")


func test_due_dita_stessa_colonna_4k() -> void:
	var t := FingerLaneTracker.new(4)
	t.touch_down(1, 0)
	assert_eq(t.touch_down(2, 0).size(), 0, "il secondo dito non ripreme")
	assert_eq(t.touch_up(1).size(), 0, "la colonna resta premuta dal secondo dito")
	assert_eq(t.touch_up(2), [Vector2i(0, 0)] as Array[Vector2i])


func test_scivolamento_tra_colonne_4k() -> void:
	var t := FingerLaneTracker.new(4)
	t.touch_down(3, 1)
	assert_eq(t.touch_move(3, 2), [Vector2i(1, 0), Vector2i(2, 1)] as Array[Vector2i])
	assert_eq(t.finger_lane(3), 2)


func test_tastiera_ignora_ripetizioni_e_rilascio_perso() -> void:
	var t := FingerLaneTracker.new(4)
	assert_eq(t.key_down(0).size(), 1)
	assert_eq(t.key_down(0).size(), 0, "ripetizione ignorata")
	assert_eq(t.key_up(0).size(), 1)
	t.touch_down(5, 1)
	var ev: Array[Vector2i] = t.touch_down(5, 3)  # rilascio del dito 5 perso dal sistema
	assert_eq(ev, [Vector2i(1, 0), Vector2i(3, 1)] as Array[Vector2i])


func test_release_all() -> void:
	var t := FingerLaneTracker.new(4)
	t.touch_down(0, 0)
	t.key_down(3)
	assert_eq(t.release_all(), [Vector2i(0, 0), Vector2i(3, 0)] as Array[Vector2i])
	assert_false(t.is_lane_down(0))
