## Regressione v0.6 (piano 3.5): pulsante "Salta".
extends TestCase


func _notes(times: Array) -> Array[HitObjectData]:
	var out: Array[HitObjectData] = []
	for t in times:
		var o := HitObjectData.new()
		o.time_ms = int(t)
		o.end_time_ms = int(t)
		out.append(o)
	return out


func test_intro_corta_mai_visibile() -> void:
	var s := SkipController.new()
	s.configure(_notes([1500, 2000]), 1.0, 0.0, false)
	for t in [-1500.0, 0.0, 1000.0]:
		assert_false(s.evaluate(t).visible, "prima nota a 1500 ms: mai visibile (t=%d)" % t)


func test_intro_lunga_rate_1_e_15() -> void:
	var s := SkipController.new()
	s.configure(_notes([10000, 10500]), 1.0, 0.0, false)
	var st: SkipController.SkipState = s.evaluate(0.0)
	assert_true(st.visible)
	assert_almost(st.target_ms, 8000.0, 0.01, "target = prima nota − 2000")
	assert_true(s.evaluate(6999.0).visible, "visibile fino a 7000")
	assert_false(s.evaluate(7000.0).visible, "dopo 7000 non conviene più")
	s.configure(_notes([10000, 10500]), 1.5, 0.0, false)
	assert_almost(s.lead_in_ms, 3000.0, 0.01, "a 1,5× 2 s reali = 3000 ms di mappa")
	assert_almost(s.evaluate(0.0).target_ms, 7000.0, 0.01)


func test_approach_lungo_comanda() -> void:
	var s := SkipController.new()
	s.configure(_notes([20000]), 1.0, 4500.0, false)
	assert_almost(s.evaluate(0.0).target_ms, 15500.0, 0.01, "nota già visibile 4,5 s prima")


func test_dopo_un_retry_torna_visibile() -> void:
	# bug noto di un client di riferimento: stato "disabilitato" agganciato dopo il retry
	var s := SkipController.new()
	s.configure(_notes([10000]), 1.0, 0.0, false)
	assert_false(s.evaluate(25000.0).visible)
	var st: SkipController.SkipState = s.evaluate(-1000.0)
	assert_true(st.visible, "dopo il retry il pulsante è di nuovo visibile e attivo")
	assert_almost(st.target_ms, 8000.0, 0.01)


func test_pratica_e_pause_lunghe() -> void:
	var s := SkipController.new()
	s.configure(_notes([10000, 20000]), 1.0, 0.0, true)
	assert_false(s.evaluate(0.0).visible, "pratica A–B: mai visibile")
	var objs: Array[HitObjectData] = _notes([1000, 2000, 12000, 12500])
	s.configure(objs, 1.0, 0.0, false)
	assert_false(s.evaluate(3000.0).visible, "subito dopo la nota: attesa di 1,5 s")
	var st: SkipController.SkipState = s.evaluate(4000.0)
	assert_true(st.visible, "pausa di 10 s tra due note: salto attivo")
	assert_eq(st.kind, SkipController.Kind.BREAK)
	assert_almost(st.target_ms, 10000.0, 0.01)
	assert_true(st.target_ms < float(objs[2].time_ms), "nessuna nota scartata")
	assert_false(s.evaluate(9500.0).visible, "troppo vicino alla nota")
	s.configure(objs, 1.0, 0.0, false, false)
	assert_false(s.evaluate(4000.0).visible, "pause lunghe disattivate")


func test_nota_lunga_copre_la_pausa() -> void:
	var o := HitObjectData.new()
	o.time_ms = 1000
	o.end_time_ms = 11000
	var objs: Array[HitObjectData] = [o]
	objs.append_array(_notes([12000]))
	var s := SkipController.new()
	s.configure(objs, 1.0, 0.0, false)
	assert_false(s.evaluate(5000.0).visible, "durante una nota lunga non si salta")
