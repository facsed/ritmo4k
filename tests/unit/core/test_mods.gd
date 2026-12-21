## Mod che cambiano la mappa (SPECCHIO, CASO, SENZA LUNGHE, INVERSO) e helper del ModSystem.
extends TestCase


func _mania() -> BeatmapData:
	return OsuParser.parse_file(CoreTestHelpers.REFERENCE_MAPS[1])


func _apply(b: BeatmapData, mods: Array[int], seed_value: int = 0) -> BeatmapData:
	var s: PlaySettings = CoreTestHelpers.settings(PlaySettings.ScoringMode.MODERN, mods)
	s.random_seed = seed_value
	return ModSystem.apply_to_beatmap(b, s)


func test_specchio() -> void:
	var b: BeatmapData = _mania()
	var m: BeatmapData = _apply(b, [ModId.Id.MIRROR])
	assert_eq(m.hit_objects.size(), b.hit_objects.size())
	# l'ordinamento per tempo può scambiare oggetti allo stesso istante: confronto le coppie (tempo, colonna)
	var orig: Dictionary = {}
	for o in b.hit_objects:
		orig["%d:%d" % [o.time_ms, 3 - o.column]] = o.end_time_ms
	for o in m.hit_objects:
		var k: String = "%d:%d" % [o.time_ms, o.column]
		assert_true(orig.has(k), k)
		assert_eq(orig.get(k), o.end_time_ms)
	assert_eq(b.hit_objects[0].column, OsuParser.parse_file(CoreTestHelpers.REFERENCE_MAPS[1]).hit_objects[0].column, "l'originale non cambia")


func test_caso_deterministico() -> void:
	assert_eq(ModSystem.random_permutation(4, 1234), ModSystem.random_permutation(4, 1234))
	var p: Array[int] = ModSystem.random_permutation(4, 1234)
	var sorted: Array[int] = p.duplicate()
	sorted.sort()
	assert_eq(sorted, [0, 1, 2, 3] as Array[int], "è una permutazione")
	var diverse: bool = false
	for seed_value in range(1, 20):
		if ModSystem.random_permutation(4, seed_value) != p:
			diverse = true
	assert_true(diverse, "seed diversi danno permutazioni diverse")
	var b: BeatmapData = _mania()
	var r1: BeatmapData = _apply(b, [ModId.Id.RANDOM], 99)
	var r2: BeatmapData = _apply(b, [ModId.Id.RANDOM], 99)
	for i in r1.hit_objects.size():
		assert_eq(r1.hit_objects[i].column, r2.hit_objects[i].column)


func test_senza_lunghe() -> void:
	var b: BeatmapData = _mania()
	assert_true(b.count_kind(HitObjectData.Kind.HOLD) > 0)
	var h: BeatmapData = _apply(b, [ModId.Id.HOLD_OFF])
	assert_eq(h.count_kind(HitObjectData.Kind.HOLD), 0)
	assert_eq(h.hit_objects.size(), b.hit_objects.size())
	for o in h.hit_objects:
		assert_eq(o.end_time_ms, -1)


func test_inverso() -> void:
	# una colonna con note a 0, 1000, 1100, 1130 ms (BPM 120: beat 500, 1/8 = 62,5)
	var text: String = "osu file format v14\n\n[General]\nMode: 3\n\n[Difficulty]\nCircleSize:4\nOverallDifficulty:5\n\n[TimingPoints]\n0,500,4,1,0,100,1,0\n\n[HitObjects]\n64,192,0,1,0,0:0:0:0:\n64,192,1000,1,0,0:0:0:0:\n64,192,1100,1,0,0:0:0:0:\n64,192,1130,1,0,0:0:0:0:\n448,192,500,128,0,900:0:0:0:0:\n"
	var b: BeatmapData = OsuParser.parse_text(text)
	var inv: BeatmapData = _apply(b, [ModId.Id.INVERT])
	var col0: Array[HitObjectData] = []
	for o in inv.hit_objects:
		if o.column == 0:
			col0.append(o)
	assert_eq(col0.size(), 4)
	# gap 1000: durata = max(500, 1000 - 125) = 875
	assert_eq(col0[0].kind, HitObjectData.Kind.HOLD)
	assert_eq(col0[0].end_time_ms, 875)
	# gap 100: max(50, -25) = 50 < 62,5 -> resta singola
	assert_eq(col0[1].kind, HitObjectData.Kind.NOTE)
	# gap 30: singola; l'ultima nota resta singola
	assert_eq(col0[2].kind, HitObjectData.Kind.NOTE)
	assert_eq(col0[3].kind, HitObjectData.Kind.NOTE)
	# la nota lunga originale (unica nella colonna 3) diventa una nota singola
	for o in inv.hit_objects:
		if o.column == 3:
			assert_eq(o.kind, HitObjectData.Kind.NOTE)
	assert_eq(inv.breaks.size(), 0)


func test_inverso_mappa_giocabile() -> void:
	var b: BeatmapData = _apply(_mania(), [ModId.Id.INVERT])
	var p := CoreTestHelpers.autoplay(b, CoreTestHelpers.settings())
	assert_eq(p.score.score, 1000000)


func test_compatibilita() -> void:
	assert_false(ModSystem.is_compatible([ModId.Id.EASY] as Array[int], ModId.Id.HARD))
	assert_false(ModSystem.is_compatible([ModId.Id.HARD] as Array[int], ModId.Id.EASY))
	assert_false(ModSystem.is_compatible([ModId.Id.MIRROR] as Array[int], ModId.Id.RANDOM))
	assert_false(ModSystem.is_compatible([ModId.Id.HOLD_OFF] as Array[int], ModId.Id.INVERT))
	assert_true(ModSystem.is_compatible([ModId.Id.HIDDEN] as Array[int], ModId.Id.HARD))
	assert_false(ModSystem.is_available(BeatmapData.Mode.TAIKO, ModId.Id.MIRROR))
	assert_true(ModSystem.is_available(BeatmapData.Mode.MANIA, ModId.Id.INVERT))


func test_rate_e_visive() -> void:
	assert_almost(ModSystem.effective_rate(CoreTestHelpers.settings(PlaySettings.ScoringMode.MODERN, [ModId.Id.DOUBLE_TIME])), 1.5)
	assert_almost(ModSystem.effective_rate(CoreTestHelpers.settings(PlaySettings.ScoringMode.MODERN, [ModId.Id.HALF_TIME])), 0.75)
	assert_true(ModSystem.is_visual_only(ModId.Id.CONSTANT_SPEED))
	assert_true(ModSystem.is_visual_only(ModId.Id.HIDDEN))
	assert_false(ModSystem.is_visual_only(ModId.Id.MIRROR))
	# VELOCITÀ COSTANTE non tocca la mappa
	var b: BeatmapData = OsuParser.parse_file(CoreTestHelpers.REFERENCE_MAPS[3])
	var c: BeatmapData = _apply(b, [ModId.Id.CONSTANT_SPEED])
	assert_eq(c.timing_points.size(), b.timing_points.size())
	assert_eq(c.hit_objects.size(), b.hit_objects.size())


func test_comparsa() -> void:
	assert_almost(ModSystem.fade_in_coverage(0), 0.2)
	assert_almost(ModSystem.fade_in_coverage(250), 0.45)
	assert_almost(ModSystem.fade_in_coverage(500), 0.7)
	assert_almost(ModSystem.fade_in_coverage(9999), 0.7)


func test_tamburo_facile_duro_girandole() -> void:
	var b: BeatmapData = OsuParser.parse_file(CoreTestHelpers.REFERENCE_MAPS[2])
	var hr: BeatmapData = _apply(b, [ModId.Id.HARD])
	var ez: BeatmapData = _apply(b, [ModId.Id.EASY])
	for i in b.hit_objects.size():
		if b.hit_objects[i].kind == HitObjectData.Kind.SWELL:
			assert_true(hr.hit_objects[i].required_hits >= b.hit_objects[i].required_hits)
			assert_true(ez.hit_objects[i].required_hits < b.hit_objects[i].required_hits)


## Il moltiplicatore di ogni riga del pannello mod deve coincidere con quello applicato al
## punteggio: in 4K Moderna Immortale non dimezza, in Classica e in Tamburo sì.
func test_moltiplicatore_per_mod_segue_la_modalita_di_punteggio() -> void:
	var modern := PlaySettings.ScoringMode.MODERN
	var classic := PlaySettings.ScoringMode.CLASSIC
	assert_almost(ModSystem.mod_multiplier(BeatmapData.Mode.MANIA, ModId.Id.NO_FAIL, modern), 1.0)
	assert_almost(ModSystem.mod_multiplier(BeatmapData.Mode.MANIA, ModId.Id.NO_FAIL, classic), 0.5)
	assert_almost(ModSystem.mod_multiplier(BeatmapData.Mode.TAIKO, ModId.Id.NO_FAIL, modern), 0.5)
	for mode in [BeatmapData.Mode.MANIA, BeatmapData.Mode.TAIKO]:
		for scoring in [modern, classic]:
			for d in ModSystem.definitions():
				var s := PlaySettings.new()
				s.scoring_mode = scoring
				var only: Array[int] = [int(d["id"])]
				s.mods = only
				assert_almost(ModSystem.mod_multiplier(mode, int(d["id"]), scoring),
						ModSystem.score_multiplier(mode, s), 0.0001, "riga e totale divergono per %s" % d["acronym"])


## Il punteggio MODERNO chiede il moltiplicatore a ogni giudizio: la definizione di una mod
## deve venire da un indice già costruito, senza ricreare l'elenco (niente allocazioni per nota).
func test_definizione_mod_senza_ricostruire_l_elenco() -> void:
	var a: Dictionary = ModSystem.definition(ModId.Id.HIDDEN)
	var b: Dictionary = ModSystem.definition(ModId.Id.HIDDEN)
	assert_true(is_same(a, b), "stessa voce indicizzata")
	assert_eq(String(a.get("acronym", "")), "NA")
	assert_true(ModSystem.definition(9999).is_empty(), "id sconosciuto")
