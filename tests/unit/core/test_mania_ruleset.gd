## Regole 4K: note lock, tocchi a vuoto, note lunghe in MODERN e CLASSIC.
## Finestre con OD 5: MAX 16,5 (classico) / 19,5 (moderno); 300 49,5; 200 82,5; 100 112,5; 50 136,5; MISS 173,5.
extends TestCase

const MODERN := PlaySettings.ScoringMode.MODERN
const CLASSIC := PlaySettings.ScoringMode.CLASSIC

## Colonna -> coordinata x nel file (.osu: colonna = floor(x × 4 / 512)).
const X: Array[int] = [64, 192, 320, 448]


## Crea una mappa 4K da righe [tempo, colonna, fine] (fine -1 = nota singola).
func _map(objs: Array) -> BeatmapData:
	var lines: PackedStringArray = []
	for o in objs:
		if o[2] < 0:
			lines.append("%d,192,%d,1,0,0:0:0:0:" % [X[o[1]], o[0]])
		else:
			lines.append("%d,192,%d,128,0,%d:0:0:0:0:" % [X[o[1]], o[0], o[2]])
	var text: String = "osu file format v14\n\n[General]\nMode: 3\n\n[Difficulty]\nHPDrainRate:5\nCircleSize:4\nOverallDifficulty:5\n\n[TimingPoints]\n0,500,4,1,0,100,1,0\n\n[HitObjects]\n" + "\n".join(lines) + "\n"
	var b: BeatmapData = OsuParser.parse_text(text)
	assert_not_null(b, OsuParser.last_error)
	return b


func _start(objs: Array, mode: PlaySettings.ScoringMode) -> CoreTestHelpers.Play:
	return CoreTestHelpers.start(_map(objs), CoreTestHelpers.settings(mode))


## Gli eventi "veri" (senza i TICK_MISS di combo rotta).
func _judgements(p: CoreTestHelpers.Play) -> Array[Judgement.Type]:
	var out: Array[Judgement.Type] = []
	for e in p.events:
		if e.judgement != Judgement.Type.TICK_MISS:
			out.append(e.judgement)
	return out


func _tap(p: CoreTestHelpers.Play, lane: int, t: float) -> void:
	p.ruleset.update(t)
	p.ruleset.press(lane, t)
	p.ruleset.release(lane, t + 1.0)


func test_colpo_preciso_e_ritardi() -> void:
	var p := _start([[1000, 0, -1], [2000, 1, -1], [3000, 2, -1], [4000, 3, -1]], MODERN)
	_tap(p, 0, 1000)
	_tap(p, 1, 2045)   # 300
	_tap(p, 2, 2900)   # 100 in anticipo
	_tap(p, 3, 4120)   # 50 in ritardo (moderno: esiste)
	p.ruleset.update(10000)
	assert_eq(_judgements(p), [Judgement.Type.PERFECT, Judgement.Type.GREAT, Judgement.Type.OK, Judgement.Type.MEH] as Array[Judgement.Type])
	assert_almost(p.events[1].offset_ms, 45.0)


func test_classico_50_in_ritardo_e_miss() -> void:
	var p := _start([[1000, 0, -1]], CLASSIC)
	_tap(p, 0, 1120)
	p.ruleset.update(5000)
	assert_eq(_judgements(p), [Judgement.Type.MISS] as Array[Judgement.Type])


func test_tocco_troppo_presto_ignorato() -> void:
	var p := _start([[1000, 0, -1]], MODERN)
	_tap(p, 0, 800)   # 200 ms prima: fuori dalla finestra MISS
	assert_eq(p.events.size(), 0, "nessun giudizio")
	assert_eq(p.score.combo, 0)
	_tap(p, 0, 1005)
	assert_eq(_judgements(p), [Judgement.Type.PERFECT] as Array[Judgement.Type])


func test_note_lock_colpo_sulla_successiva() -> void:
	# due note vicine nella stessa colonna: dall'inizio della seconda la prima non accetta più input
	var p := _start([[1000, 0, -1], [1100, 0, -1]], MODERN)
	_tap(p, 0, 1100)
	assert_eq(CoreTestHelpers.count(p.events, Judgement.Type.MISS), 1, "la prima va in MISS")
	assert_eq(CoreTestHelpers.count(p.events, Judgement.Type.PERFECT), 1)
	assert_true(p.ruleset.is_finished())


func test_note_lock_colpo_prima_della_successiva() -> void:
	var p := _start([[1000, 0, -1], [1100, 0, -1]], MODERN)
	_tap(p, 0, 1090)   # va ancora alla prima: +90 = 100
	_tap(p, 0, 1110)   # +10 sulla seconda = MAX
	assert_eq(_judgements(p), [Judgement.Type.OK, Judgement.Type.PERFECT] as Array[Judgement.Type])


func test_colonne_indipendenti() -> void:
	var p := _start([[1000, 0, -1], [1000, 3, -1]], MODERN)
	_tap(p, 3, 1000)
	p.ruleset.update(1100)
	assert_eq(p.events.size(), 1, "la colonna 0 non è ancora scaduta")
	p.ruleset.update(1200)
	assert_eq(CoreTestHelpers.count(p.events, Judgement.Type.MISS), 1)


func test_nessun_input_tutti_miss() -> void:
	for mode in [MODERN, CLASSIC]:
		var p := _start([[1000, 0, -1], [1500, 1, 2500], [2000, 2, -1], [3000, 3, 4000]], mode)
		p.ruleset.update(20000)
		var j: Array[Judgement.Type] = _judgements(p)
		assert_eq(j.size(), p.ruleset.judgeable_count())
		for x in j:
			assert_eq(x, Judgement.Type.MISS)
		assert_true(p.ruleset.is_finished())


# ------------------------------------------------------------- note lunghe MODERN

func test_ln_moderna_perfetta() -> void:
	var p := _start([[1000, 0, 2000]], MODERN)
	assert_eq(p.ruleset.judgeable_count(), 2)
	p.ruleset.update(1000)
	p.ruleset.press(0, 1000)
	assert_true((p.ruleset as ManiaRuleset).is_holding(0))
	p.ruleset.update(2000)
	p.ruleset.release(0, 2000)
	assert_eq(_judgements(p), [Judgement.Type.PERFECT, Judgement.Type.PERFECT] as Array[Judgement.Type])
	assert_true(p.events[1].is_tail)


func test_ln_moderna_coda_finestre_x1_5() -> void:
	var p := _start([[1000, 0, 2000]], MODERN)
	p.ruleset.press(0, 1000)
	p.ruleset.release(0, 2070)   # 70 / 1,5 = 46,7 -> 300
	assert_eq(_judgements(p)[1], Judgement.Type.GREAT)


func test_ln_moderna_rilascio_anticipato() -> void:
	var p := _start([[1000, 0, 2000]], MODERN)
	p.ruleset.press(0, 1000)
	p.ruleset.update(1500)
	p.ruleset.release(0, 1500)
	assert_eq(p.events[-1].judgement, Judgement.Type.TICK_MISS, "combo rotta")
	assert_eq(p.score.combo, 0)
	# ripresa e rilascio perfetto: coda al massimo 50
	p.ruleset.press(0, 1700)
	p.ruleset.release(0, 2000)
	assert_eq(_judgements(p), [Judgement.Type.PERFECT, Judgement.Type.MEH] as Array[Judgement.Type])


func test_ln_moderna_rilascio_anticipato_senza_ripresa() -> void:
	var p := _start([[1000, 0, 2000]], MODERN)
	p.ruleset.press(0, 1000)
	p.ruleset.release(0, 1500)
	p.ruleset.update(5000)
	assert_eq(_judgements(p), [Judgement.Type.PERFECT, Judgement.Type.MISS] as Array[Judgement.Type])


func test_ln_moderna_testa_mancata() -> void:
	var p := _start([[1000, 0, 2000]], MODERN)
	p.ruleset.update(1300)
	assert_eq(_judgements(p), [Judgement.Type.MISS] as Array[Judgement.Type])
	p.ruleset.press(0, 1300)
	p.ruleset.release(0, 2000)
	assert_eq(_judgements(p), [Judgement.Type.MISS, Judgement.Type.MEH] as Array[Judgement.Type], "coda al massimo 50")


func test_ln_moderna_tenuta_troppo_a_lungo() -> void:
	var p := _start([[1000, 0, 2000]], MODERN)
	p.ruleset.press(0, 1000)
	p.ruleset.update(2000 + 136.5 * 1.5 + 1.0)
	assert_eq(_judgements(p), [Judgement.Type.PERFECT, Judgement.Type.MISS] as Array[Judgement.Type])
	assert_false((p.ruleset as ManiaRuleset).is_holding(0))


# ------------------------------------------------------------- note lunghe CLASSIC

func test_ln_classica_giudizio_unico() -> void:
	var p := _start([[1000, 0, 2000]], CLASSIC)
	assert_eq(p.ruleset.judgeable_count(), 1)
	p.ruleset.press(0, 1000)
	p.ruleset.release(0, 2000)
	assert_eq(_judgements(p), [Judgement.Type.PERFECT] as Array[Judgement.Type])
	assert_false(p.events[0].is_tail)


func test_ln_classica_somma_errori() -> void:
	# testa +10 (MAX), rilascio +40: H <= 19,8 ma H+T = 50 > 39,6 -> 300
	var p := _start([[1000, 0, 2000]], CLASSIC)
	p.ruleset.press(0, 1010)
	p.ruleset.release(0, 2040)
	assert_eq(_judgements(p), [Judgement.Type.GREAT] as Array[Judgement.Type])
	# testa +60 (200): H > 54,45 -> al massimo 200 anche con rilascio perfetto
	p = _start([[1000, 0, 2000]], CLASSIC)
	p.ruleset.press(0, 1060)
	p.ruleset.release(0, 2000)
	assert_eq(_judgements(p), [Judgement.Type.GOOD] as Array[Judgement.Type])


func test_ln_classica_rilascio_anticipato() -> void:
	var p := _start([[1000, 0, 2000]], CLASSIC)
	p.ruleset.press(0, 1000)
	p.ruleset.release(0, 1500)
	assert_eq(p.events[-1].judgement, Judgement.Type.TICK_MISS)
	p.ruleset.press(0, 1900)
	p.ruleset.release(0, 2000)
	assert_eq(_judgements(p), [Judgement.Type.MEH] as Array[Judgement.Type])


func test_ln_classica_mai_ripresa() -> void:
	var p := _start([[1000, 0, 2000]], CLASSIC)
	p.ruleset.press(0, 1000)
	p.ruleset.release(0, 1500)
	p.ruleset.update(5000)
	assert_eq(_judgements(p), [Judgement.Type.MISS] as Array[Judgement.Type])


func test_ln_classica_rilascio_vicino_alla_fine() -> void:
	# rilascio entro la finestra 50 prima della fine: non è "rottura", vale la somma degli errori
	var p := _start([[1000, 0, 2000]], CLASSIC)
	p.ruleset.press(0, 1000)
	p.ruleset.release(0, 1880)   # T = 120: H+T > 108,9 (300) ma <= 165 -> 200
	assert_eq(_judgements(p), [Judgement.Type.GOOD] as Array[Judgement.Type])


func test_autoplay_tutto_massimo() -> void:
	for mode in [MODERN, CLASSIC]:
		var p := CoreTestHelpers.autoplay(_map([[1000, 0, -1], [1060, 0, -1], [1100, 1, 1900], [2000, 1, -1]]), CoreTestHelpers.settings(mode))
		var j: Array[Judgement.Type] = _judgements(p)
		assert_eq(j.size(), p.ruleset.judgeable_count())
		for x in j:
			assert_eq(x, Judgement.Type.PERFECT)


## Gli input conservano il timestamp originale anche durante uno stallo del rendering.
## Varia solo la cadenza di update(), in millisecondi di mappa.
func _cadence_run(rate: float, hz: int, stall: bool) -> Array:
	var settings := CoreTestHelpers.settings(MODERN)
	settings.custom_rate = rate
	var chart := _map([[1000, 0, -1], [1000, 1, -1], [1500, 2, 2200], [2800, 3, 3800], [4400, 0, -1]])
	var play := CoreTestHelpers.start(chart, settings)
	var inputs := [
		[1000 + 5 * rate, 0, true], [1000 + 5 * rate, 1, true],
		[1100, 0, false], [1100, 1, false],
		[1500 - 10 * rate, 2, true], [2200 + 8 * rate, 2, false],
		[2800, 3, true], [3100, 3, false], [3500, 3, true], [3800, 3, false],
	]
	var index := 0
	var frame := 0
	while true:
		var time_ms := frame * 1000.0 * rate / hz
		frame += 1
		if stall and time_ms >= 2200 - 40 * rate and time_ms < 2200 + 40 * rate:
			continue
		while index < inputs.size() and inputs[index][0] <= time_ms:
			var action: Array = inputs[index]
			if action[2]:
				play.ruleset.press(action[1], action[0])
			else:
				play.ruleset.release(action[1], action[0])
			index += 1
		play.ruleset.update(time_ms)
		if time_ms >= 5200:
			break
	var label := "rate %.2f, %d Hz, stallo %s" % [rate, hz, stall]
	assert_true(play.ruleset.is_finished(), label)
	assert_true(play.score.score > 0 and play.score.max_combo > 0, label)
	var perfect := Judgement.Type.PERFECT
	assert_eq(_judgements(play), [perfect, perfect, perfect, perfect, perfect, Judgement.Type.MEH, Judgement.Type.MISS] as Array[Judgement.Type], label)
	assert_eq(CoreTestHelpers.count(play.events, Judgement.Type.TICK_MISS), 1, label)
	var signature := [play.score.score, play.score.max_combo, play.score.combo]
	for event in play.events:
		signature.append([event.object_index, event.judgement, event.is_tail, event.offset_ms if event.has_offset() else null])
	return signature


func test_giudizi_indipendenti_dalla_cadenza() -> void:
	for rate: float in [0.75, 1.0, 1.5]:
		var reference := _cadence_run(rate, 60, false)
		for hz: int in [30, 60, 90, 120, 144]:
			for stall: bool in [false, true]:
				assert_eq(_cadence_run(rate, hz, stall), reference, "rate %.2f, %d Hz, stallo %s" % [rate, hz, stall])


## Codex: una nota già scaduta all'istante dell'input non deve prendere il colpo destinato alla
## successiva a seconda di quando è girato l'ultimo update. OD 5: limite in ritardo 136,5 ms.
func _late_run(last_update: float) -> Array:
	var p := _start([[1000, 0, -1], [1150, 0, -1]], MODERN)
	p.ruleset.update(last_update)
	p.ruleset.press(0, 1140.0)
	p.ruleset.release(0, 1141.0)
	p.ruleset.update(2000.0)
	return [_judgements(p), p.score.combo, p.score.score]


func test_nota_scaduta_non_ruba_il_colpo_alla_successiva() -> void:
	var expected: Array[Judgement.Type] = [Judgement.Type.MISS, Judgement.Type.PERFECT]
	var early := _late_run(1133.0)
	var late := _late_run(1138.0)
	assert_eq(early[0], expected, "update a 1133 ms")
	assert_eq(late[0], expected, "update a 1138 ms")
	assert_eq(early, late, "stesso esito qualunque sia la cadenza")
