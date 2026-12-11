## Finestre attive dei ruleset: get_visible_range(), first_index_at(), on_seek() con salti
## avanti e indietro ripetuti, is_finished() a contatore.
## Idea dei test di seek: giocare da S dopo on_seek(S) deve dare GLI STESSI giudizi di una partita
## nuova sulla mappa "tagliata" (solo gli oggetti da S in poi), con gli stessi input.
extends TestCase


## Mappa 4K piccola scritta a mano: note a 1000, 1200, 2000, 4000 e una lunga 1100..3000.
func _small_mania() -> BeatmapData:
	var b := BeatmapData.new()
	b.mode = BeatmapData.Mode.MANIA
	b.circle_size = 4.0
	for spec in [[1000, -1, 0], [1100, 3000, 1], [1200, -1, 2], [2000, -1, 3], [4000, -1, 0]]:
		var o := HitObjectData.new()
		o.time_ms = spec[0]
		o.end_time_ms = spec[1]
		o.column = spec[2]
		o.kind = HitObjectData.Kind.HOLD if spec[1] > 0 else HitObjectData.Kind.NOTE
		b.hit_objects.append(o)
	b.sort_and_reindex()
	return b


func test_visible_range_a_mano() -> void:
	var r: Ruleset = Ruleset.create(_small_mania(), PlaySettings.new())
	assert_eq(r.get_visible_range(0.0, 500.0), Vector2i(0, 0), "prima di tutto: vuoto")
	assert_eq(r.get_visible_range(0.0, 1000.0), Vector2i(0, 1), "t_to incluso")
	assert_eq(r.get_visible_range(2500.0, 3500.0), Vector2i(1, 4), "la nota lunga 1100..3000 è ancora visibile")
	assert_eq(r.get_visible_range(3001.0, 3999.0), Vector2i(4, 4), "nel vuoto tra 3000 e 4000")
	assert_eq(r.get_visible_range(5000.0, 6000.0), Vector2i(5, 5), "dopo la fine")
	assert_eq(r.first_index_at(1100.0), 1)
	assert_eq(r.first_index_at(1100.5), 2, "1100,5 arrotonda in su")
	assert_eq(r.first_index_at(99999.0), 5)


## Confronto con la forza bruta: ogni oggetto che interseca [da, a] deve stare nell'intervallo.
func test_visible_range_forza_bruta() -> void:
	var b: BeatmapData = PerfHelpers.dense_mania(800, 15.0, 3)
	var r: Ruleset = Ruleset.create(b, PlaySettings.new())
	var rng := RandomNumberGenerator.new()
	rng.seed = 99
	var last: int = b.last_object_end_ms()
	for k in 300:
		var from: float = rng.randf_range(-500.0, last + 500.0)
		var to: float = from + rng.randf_range(0.0, 3000.0)
		var range_v: Vector2i = r.get_visible_range(from, to)
		assert_true(range_v.x <= range_v.y, "intervallo ordinato")
		for i in b.hit_objects.size():
			var o: HitObjectData = b.hit_objects[i]
			var fine: int = maxi(o.time_ms, o.end_time_ms)
			var visible: bool = o.time_ms <= to and fine >= from
			if visible and (i < range_v.x or i >= range_v.y):
				_fail("oggetto %d (%d..%d) visibile in [%.1f, %.1f] ma fuori da %s" % [i, o.time_ms, fine, from, to, range_v])
				return
			if i >= range_v.y and o.time_ms <= to:
				_fail("oggetto %d dopo l'intervallo ma iniziato entro t_to" % i)
				return


## Mappa con i soli oggetti che iniziano da `from` in poi (come la pratica).
func _slice(b: BeatmapData, from: float) -> BeatmapData:
	var out: BeatmapData = b.duplicate_beatmap()
	var kept: Array[HitObjectData] = []
	for o in out.hit_objects:
		if o.time_ms >= ceili(from):
			kept.append(o)
	out.hit_objects = kept
	out.sort_and_reindex()
	return out


## Gioca i frame (solo quelli da `from` in poi) e restituisce gli eventi emessi in quel tratto.
func _play_from(r: Ruleset, frames: Array, from: float, until: float = INF) -> Array[HitEvent]:
	var out: Array[HitEvent] = []
	var collect := func(e: HitEvent) -> void: out.append(e)
	r.judged.connect(collect)
	for f in frames:
		var t: float = f[0]
		if t < from:
			continue
		if t > until:
			break
		r.update(t)
		if f[2]:
			r.press(f[1], t)
		else:
			r.release(f[1], t)
	if until == INF:
		r.update(r.beatmap.last_object_end_ms() + 5000.0)
	else:
		r.update(until)
	r.judged.disconnect(collect)
	return out


## Stessi giudizi (indice spostato di `shift`, perché nella mappa tagliata gli indici ripartono da 0).
func _same_events(got: Array[HitEvent], expected: Array[HitEvent], shift: int, label: String) -> void:
	assert_eq(got.size(), expected.size(), label + ": numero di eventi")
	for i in mini(got.size(), expected.size()):
		var a: HitEvent = got[i]
		var e: HitEvent = expected[i]
		var same_offset: bool = (is_nan(a.offset_ms) and is_nan(e.offset_ms)) or is_equal_approx(a.offset_ms, e.offset_ms)
		if a.object_index != e.object_index + shift or a.judgement != e.judgement or not same_offset \
				or a.lane != e.lane or a.is_tail != e.is_tail or a.is_strong != e.is_strong \
				or not is_equal_approx(a.time_ms, e.time_ms):
			_fail("%s: evento %d diverso: %s invece di %s (spostamento %d)" % [label, i, a, e, shift])
			return


func _check_seeks(b: BeatmapData, s: PlaySettings, seek_points: Array[float]) -> void:
	var r: Ruleset = Ruleset.create(b, s)
	# Prima un pezzo di partita normale, così on_seek deve davvero "disfare" degli stati.
	var full_frames: Array = r.autoplay_frames()
	_play_from(r, full_frames, -INF, seek_points[0] + 777.0)
	for p in seek_points:
		var sliced: BeatmapData = _slice(b, p)
		var fresh: Ruleset = Ruleset.create(sliced, s)
		var frames: Array = fresh.autoplay_frames()
		var expected: Array[HitEvent] = _play_from(fresh, frames, -INF)
		r.on_seek(p)
		var shift: int = r.first_index_at(p)
		assert_eq(shift, b.hit_objects.size() - sliced.hit_objects.size(), "first_index_at = oggetti saltati")
		assert_false(r.is_finished() and sliced.hit_objects.size() > 0, "dopo il seek resta da giocare")
		for i in shift:
			if r.states[i] != Ruleset.ObjectState.HIT:
				_fail("oggetto saltato %d non in stato HIT" % i)
				break
		var got: Array[HitEvent] = _play_from(r, frames, -INF)
		_same_events(got, expected, shift, "seek a %.0f ms" % p)
		assert_true(r.is_finished(), "finita dopo il seek a %.0f" % p)


func test_seek_mania_avanti_e_indietro() -> void:
	var b: BeatmapData = PerfHelpers.dense_mania(600, 12.0, 5)
	var last: float = float(b.last_object_end_ms())
	var points: Array[float] = [last * 0.5, last * 0.2, last * 0.8, 0.0, last * 0.35 + 0.5, last * 0.35]
	_check_seeks(b, PlaySettings.new(), points)
	_check_seeks(b, CoreTestHelpers.settings(PlaySettings.ScoringMode.CLASSIC), points)


func test_seek_mania_mappe_vere() -> void:
	for path in [CoreTestHelpers.REFERENCE_MAPS[0], CoreTestHelpers.REFERENCE_MAPS[1]]:
		var b: BeatmapData = CoreTestHelpers.load_map(path)
		var last: float = float(b.last_object_end_ms())
		_check_seeks(b, PlaySettings.new(), [last * 0.6, last * 0.1, last * 0.9, last * 0.3])


func test_seek_tamburo_avanti_e_indietro() -> void:
	var b: BeatmapData = PerfHelpers.dense_taiko(900, 10.0, 8)
	var last: float = float(b.last_object_end_ms())
	_check_seeks(b, PlaySettings.new(), [last * 0.5, last * 0.15, last * 0.85, 0.0, last * 0.4])
	var vera: BeatmapData = CoreTestHelpers.load_map(CoreTestHelpers.REFERENCE_MAPS[2])
	var vlast: float = float(vera.last_object_end_ms())
	_check_seeks(vera, PlaySettings.new(), [vlast * 0.5, vlast * 0.2, vlast * 0.7])


func test_seek_oltre_la_fine_e_contatore() -> void:
	for b in [_small_mania(), PerfHelpers.dense_taiko(50)]:
		var r: Ruleset = Ruleset.create(b, PlaySettings.new())
		assert_false(r.is_finished())
		r.on_seek(1e9)
		assert_true(r.is_finished(), "seek dopo la fine: niente da giocare")
		r.on_seek(0.0)
		assert_false(r.is_finished(), "seek all'inizio: tutto da rigiocare")
		for st in r.states:
			if st != Ruleset.ObjectState.PENDING:
				_fail("dopo il seek a 0 tutti gli stati sono PENDING")
				break
		# nessun input: alla fine tutto MISS, contatore completo
		r.update(b.last_object_end_ms() + 5000.0)
		assert_true(r.is_finished(), "tutto giudicato dopo la fine")
