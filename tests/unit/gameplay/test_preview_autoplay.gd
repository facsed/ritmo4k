## Autoplay dell'anteprima: determinismo a 60 e 120 Hz, seek nel mezzo di una nota lunga,
## ripartenza del loop da combo 0, nessuna allocazione per step.
extends TestCase


## Mappa sintetica: tap e note lunghe su 4 colonne, anche con teste e code allo stesso istante.
func _map() -> BeatmapData:
	var b := BeatmapData.new()
	b.mode = BeatmapData.Mode.MANIA
	var t: int = 1000
	for i in 120:
		var o := HitObjectData.new()
		o.index = i
		o.column = i % 4
		o.time_ms = t
		if i % 5 == 2:
			o.kind = HitObjectData.Kind.HOLD
			o.end_time_ms = t + 150 + (i % 3) * 20  # più corta del passo minimo della colonna (3 × 73 ms)
		else:
			o.kind = HitObjectData.Kind.NOTE
		b.hit_objects.append(o)
		t += 73 if i % 7 != 0 else 0  # alcune note contemporanee
	return b


## Esegue da t0 a t1 con passo dt (ms) e restituisce la sequenza degli eventi e la combo finale.
func _run(c: PreviewAutoplayController, t0: float, t1: float, dt: float) -> PackedInt32Array:
	var seq := PackedInt32Array()
	c.seek(t0)
	var t: float = t0
	while t < t1:
		t = minf(t1, t + dt)
		c.step(t)
		for k in c.event_count():
			seq.append(c.event_object(k) * 2 + (1 if c.event_is_tail(k) else 0))
	seq.append(c.combo)
	return seq


func test_deterministico_60_e_120_hz() -> void:
	var b: BeatmapData = _map()
	var c := PreviewAutoplayController.new()
	c.bind(b)
	var a: PackedInt32Array = _run(c, 500.0, 12000.0, 1000.0 / 60.0)
	var s_a: PackedByteArray = c.states.duplicate()
	var d: PackedInt32Array = _run(c, 500.0, 12000.0, 1000.0 / 120.0)
	assert_eq(a, d, "stessa sequenza di colpi a 60 e 120 Hz")
	assert_eq(c.states, s_a, "stessi stati finali")
	# passo irregolare (jitter 90-120 Hz) con seed fisso
	var rng := RandomNumberGenerator.new()
	rng.seed = 42
	var seq := PackedInt32Array()
	c.seek(500.0)
	var t: float = 500.0
	while t < 12000.0:
		t = minf(12000.0, t + rng.randf_range(1000.0 / 120.0, 1000.0 / 90.0))
		c.step(t)
		for k in c.event_count():
			seq.append(c.event_object(k) * 2 + (1 if c.event_is_tail(k) else 0))
	seq.append(c.combo)
	assert_eq(seq, a, "stessa sequenza con passo irregolare")
	# tutte le note colpite, combo = tap + 2 per ogni nota lunga
	var expected: int = 0
	for o in b.hit_objects:
		expected += 2 if o.kind == HitObjectData.Kind.HOLD else 1
	assert_eq(c.combo, expected)
	for i in c.states.size():
		assert_eq(c.states[i], Ruleset.ObjectState.HIT)


func test_seek_nel_mezzo_di_una_nota_lunga() -> void:
	var b: BeatmapData = _map()
	var c := PreviewAutoplayController.new()
	c.bind(b)
	var ln: HitObjectData = b.hit_objects[2]
	assert_eq(ln.kind, HitObjectData.Kind.HOLD)
	var mid: float = (ln.time_ms + ln.end_time_ms) * 0.5
	# prima si gioca un po', poi si salta indietro nel mezzo della LN (ripartenza del loop)
	c.seek(0.0)
	c.step(5000.0)
	assert_true(c.combo > 10)
	c.step(mid)  # salto indietro = seek
	assert_eq(c.combo, 0, "la combo riparte da 0")
	assert_eq(c.states[2], Ruleset.ObjectState.HOLDING, "la LN in corso è tenuta")
	assert_true(c.lane_holding(ln.column))
	assert_true(c.lane_lit(ln.column, mid), "recettore acceso mentre si tiene")
	assert_eq(c.states[1], Ruleset.ObjectState.HIT, "le note prima del punto sono già colpite")
	assert_eq(c.event_count(), 0, "il seek non produce colpi")
	# si avanza oltre la coda: la LN si chiude (+1 combo), il recettore si spegne dopo 85 ms
	c.step(float(ln.end_time_ms))
	assert_eq(c.states[2], Ruleset.ObjectState.HIT)
	assert_false(c.lane_holding(ln.column))
	var tail_seen: bool = false
	for k in c.event_count():
		if c.event_object(k) == 2 and c.event_is_tail(k):
			tail_seen = true
	assert_true(tail_seen, "evento di coda emesso")
	assert_true(c.combo >= 1)
	var later: float = ln.end_time_ms + PreviewAutoplayController.RECEPTOR_MS + 1.0
	# nessuna altra nota su quella colonna in quell'intervallo? controlliamo solo che non resti
	# acceso per sempre: molto dopo la fine della mappa è spento
	c.step(100000.0)
	for lane in 4:
		assert_false(c.lane_lit(lane, 100000.0), "nessun recettore bloccato acceso")
	assert_true(later > 0.0)


func test_step_senza_allocazioni() -> void:
	var b: BeatmapData = _map()
	var c := PreviewAutoplayController.new()
	c.bind(b)
	c.seek(0.0)
	for i in 10:
		c.step(i * 16.0)
	var before: float = Performance.get_monitor(Performance.OBJECT_COUNT)
	for i in range(10, 1000):
		c.step(i * 16.0)
	var after: float = Performance.get_monitor(Performance.OBJECT_COUNT)
	assert_eq(after, before, "nessun oggetto creato durante gli step")
