## Test della geometria touch (TouchLayout) e della mappa dito -> corsia (FingerLaneTracker).
extends TestCase

const SCHERMO := Rect2(0, 0, 1280, 720)


# ------------------------------------------------------------------ zone 4K

func test_mania_landscape_centrato() -> void:
	var z: Array[Rect2] = TouchLayout.mania_zones(SCHERMO, "landscape", 1.0, 1.0, 0.0, 0.0)
	assert_eq(z.size(), 4)
	var w: float = 720.0 * TouchLayout.MANIA_LANDSCAPE_COLUMN
	assert_almost(z[0].size.x, w, 0.01, "larghezza colonna")
	assert_almost(z[0].position.x, 640.0 - 2.0 * w, 0.01, "stage centrato")
	assert_almost(z[3].end.x, 640.0 + 2.0 * w, 0.01)
	assert_almost(z[0].position.y, 0.0, 0.01, "hitbox 100%: tutta l'altezza")
	assert_almost(z[0].end.y, 720.0, 0.01)


func test_mania_hitbox_estesa_dal_basso() -> void:
	var z: Array[Rect2] = TouchLayout.mania_zones(SCHERMO, "landscape", 0.8, 1.0, 0.1, 0.0)
	# corsia: da 0 a 720 − 72 = 648; hitbox 80% → parte da 648 − 518,4 = 129,6
	assert_almost(z[1].position.y, 129.6, 0.01)
	assert_almost(z[1].end.y, 720.0, 0.01, "anche il margine inferiore conta")


func test_mania_portrait_tutta_larghezza() -> void:
	var verticale := Rect2(0, 0, 720, 1280)
	var z: Array[Rect2] = TouchLayout.mania_zones(verticale, "portrait", 0.8, 1.0, 0.0, 0.0)
	assert_almost(z[0].position.x, 0.0, 0.01)
	assert_almost(z[3].end.x, 720.0, 0.01)
	assert_almost(z[2].size.x, 180.0, 0.01)


func test_mania_larghezza_e_spostamento_restano_nell_area_sicura() -> void:
	var z: Array[Rect2] = TouchLayout.mania_zones(SCHERMO, "landscape", 1.0, 5.0, 0.0, 0.5)
	assert_almost(z[3].end.x, 1280.0, 0.01, "spostato tutto a destra ma dentro lo schermo")
	assert_almost(z[0].size.x, 320.0, 0.01, "colonne limitate a 1/4 della larghezza")
	var sicura := Rect2(60, 0, 1160, 690)
	var z2: Array[Rect2] = TouchLayout.mania_zones(sicura, "landscape", 1.0, 1.0, 0.0, -0.5)
	assert_almost(z2[0].position.x, 60.0, 0.01, "non entra nel notch a sinistra")
	assert_almost(z2[0].end.y, 690.0, 0.01, "non entra nella barra dei gesti")


func test_mania_lane_at() -> void:
	var z: Array[Rect2] = TouchLayout.mania_zones(SCHERMO, "landscape", 0.5, 1.0, 0.0, 0.0)
	assert_eq(TouchLayout.mania_lane_at(z, z[2].get_center()), 2)
	assert_eq(TouchLayout.mania_lane_at(z, Vector2(z[2].get_center().x, 100)), -1, "sopra la hitbox")
	assert_eq(TouchLayout.mania_lane_at(z, Vector2(5, 700)), -1, "fuori dallo stage")


# ------------------------------------------------------------------ zone Tamburo

func test_taiko_preset_a_fasce() -> void:
	var attese: Dictionary = {"KDDK": [0, 1, 2, 3], "DDKK": [1, 2, 0, 3], "KKDD": [0, 3, 1, 2]}
	for preset in attese:
		var z: Array[Dictionary] = TouchLayout.taiko_zones(SCHERMO, preset, 0.5, 0.35, 0.7, false)
		assert_eq(z.size(), 4, preset)
		for i in 4:
			assert_eq(int(z[i]["lane"]), int(attese[preset][i]), "%s fascia %d" % [preset, i])
		var r: Rect2 = z[0]["rect"]
		assert_almost(r.position.y, 360.0, 0.01, "metà inferiore")
		assert_almost(r.size.x, 320.0, 0.01)
	var k: Array[Dictionary] = TouchLayout.taiko_zones(SCHERMO, "KDDK", 0.5, 0.35, 0.7, false)
	assert_eq(TouchLayout.taiko_lane_at(k, Vector2(100, 600)), 0, "bordo sx")
	assert_eq(TouchLayout.taiko_lane_at(k, Vector2(500, 600)), 1, "centro sx")
	assert_eq(TouchLayout.taiko_lane_at(k, Vector2(1200, 600)), 3, "bordo dx")
	assert_eq(TouchLayout.taiko_lane_at(k, Vector2(500, 100)), -1, "metà alta: niente")


func test_taiko_tamburo_tattile() -> void:
	var z: Array[Dictionary] = TouchLayout.taiko_zones(SCHERMO, "DRUM", 0.5, 0.35, 0.7, false)
	var g: Dictionary = TouchLayout.drum_geometry(SCHERMO, 0.5, 0.35, 0.7)
	var c: Vector2 = g["center"]
	var r_in: float = g["inner"]
	var r_out: float = g["outer"]
	assert_eq(TouchLayout.taiko_lane_at(z, c + Vector2(-10, -r_in * 0.5)), 1, "interno sx = centro sx")
	assert_eq(TouchLayout.taiko_lane_at(z, c + Vector2(10, -r_in * 0.5)), 2, "interno dx = centro dx")
	var corona: float = (r_in + r_out) * 0.5
	assert_eq(TouchLayout.taiko_lane_at(z, c + Vector2(-corona, 0).rotated(0.3)), 0, "corona sx = bordo sx")
	assert_eq(TouchLayout.taiko_lane_at(z, c + Vector2(0, -corona).rotated(0.2)), 3, "corona dx = bordo dx")
	assert_eq(TouchLayout.taiko_lane_at(z, Vector2(30, 30)), -1, "fuori dal tamburo: niente")
	var tutto: Array[Dictionary] = TouchLayout.taiko_zones(SCHERMO, "DRUM", 0.5, 0.35, 0.7, true)
	assert_eq(TouchLayout.taiko_lane_at(tutto, Vector2(30, 30)), 0, "schermo esterno = bordo (sx)")
	assert_eq(TouchLayout.taiko_lane_at(tutto, Vector2(1250, 30)), 3, "schermo esterno = bordo (dx)")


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
	var t := FingerLaneTracker.new(4, true, true)
	var ev: Array[Vector2i] = []
	for f in 4:
		ev.append_array(t.touch_down(f, f))
	assert_eq(ev.size(), 4, "nessun tocco perso")
	for l in 4:
		assert_true(t.is_lane_down(l))


func test_rilascio_legato_allo_stesso_dito() -> void:
	var t := FingerLaneTracker.new(4, true, true)
	assert_eq(t.touch_down(7, 2), [Vector2i(2, 1)] as Array[Vector2i])
	# il dito scivola fuori dalle zone: la corsia resta premuta (nota lunga salva)
	assert_eq(t.touch_move(7, -1).size(), 0)
	assert_true(t.is_lane_down(2))
	assert_eq(t.touch_up(7), [Vector2i(2, 0)] as Array[Vector2i], "rilascio sulla corsia del dito")


func test_due_dita_stessa_colonna_4k() -> void:
	var t := FingerLaneTracker.new(4, true, true)
	t.touch_down(1, 0)
	assert_eq(t.touch_down(2, 0).size(), 0, "il secondo dito non ripreme")
	assert_eq(t.touch_up(1).size(), 0, "la colonna resta premuta dal secondo dito")
	assert_eq(t.touch_up(2), [Vector2i(0, 0)] as Array[Vector2i])


func test_tamburo_ogni_tocco_e_un_colpo() -> void:
	var t := FingerLaneTracker.new(4, false, false)
	assert_eq(t.touch_down(1, 1).size(), 1)
	assert_eq(t.touch_down(2, 1), [Vector2i(1, 1)] as Array[Vector2i], "secondo dito sulla stessa fascia = nuovo colpo")
	assert_eq(t.touch_move(2, 3).size(), 0, "niente scivolamento nel Tamburo")


func test_scivolamento_tra_colonne_4k() -> void:
	var t := FingerLaneTracker.new(4, true, true)
	t.touch_down(3, 1)
	assert_eq(t.touch_move(3, 2), [Vector2i(1, 0), Vector2i(2, 1)] as Array[Vector2i])
	assert_eq(t.finger_lane(3), 2)


func test_tastiera_ignora_ripetizioni_e_rilascio_perso() -> void:
	var t := FingerLaneTracker.new(4, true, true)
	assert_eq(t.key_down(0).size(), 1)
	assert_eq(t.key_down(0).size(), 0, "ripetizione ignorata")
	assert_eq(t.key_up(0).size(), 1)
	t.touch_down(5, 1)
	var ev: Array[Vector2i] = t.touch_down(5, 3)  # rilascio del dito 5 perso dal sistema
	assert_eq(ev, [Vector2i(1, 0), Vector2i(3, 1)] as Array[Vector2i])


func test_release_all() -> void:
	var t := FingerLaneTracker.new(4, true, true)
	t.touch_down(0, 0)
	t.key_down(3)
	assert_eq(t.release_all(), [Vector2i(0, 0), Vector2i(3, 0)] as Array[Vector2i])
	assert_false(t.is_lane_down(0))
