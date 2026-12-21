## Regole Tamburo: colore, centro+bordo, note grandi, rulli, girandole.
## OD 5: OTTIMO < 35 ms, BUONO < 80 ms, MISS < 95 ms.
extends TestCase

const KL := TaikoRuleset.Lane.KAT_LEFT
const DL := TaikoRuleset.Lane.DON_LEFT
const DR := TaikoRuleset.Lane.DON_RIGHT
const KR := TaikoRuleset.Lane.KAT_RIGHT


## Righe [tempo, hitsound] per i colpi, o righe già pronte (String) per rulli e girandole.
func _map(objs: Array) -> BeatmapData:
	var lines: PackedStringArray = []
	for o in objs:
		if o is String:
			lines.append(o)
		else:
			lines.append("256,192,%d,1,%d,0:0:0:0:" % [o[0], o[1]])
	var text: String = "osu file format v14\n\n[General]\nMode: 1\n\n[Difficulty]\nHPDrainRate:5\nCircleSize:5\nOverallDifficulty:5\nSliderMultiplier:1.4\nSliderTickRate:1\n\n[TimingPoints]\n0,500,4,1,0,100,1,0\n\n[HitObjects]\n" + "\n".join(lines) + "\n"
	var b: BeatmapData = OsuParser.parse_text(text)
	assert_not_null(b, OsuParser.last_error)
	return b


func _start(objs: Array) -> CoreTestHelpers.Play:
	return CoreTestHelpers.start(_map(objs), CoreTestHelpers.settings())


func _hit(p: CoreTestHelpers.Play, lane: int, t: float) -> void:
	p.ruleset.update(t)
	p.ruleset.press(lane, t)
	p.ruleset.update(t)


func _of(p: CoreTestHelpers.Play, j: Judgement.Type) -> Array[HitEvent]:
	var out: Array[HitEvent] = []
	for e in p.events:
		if e.judgement == j:
			out.append(e)
	return out


func test_colore_giusto_e_sbagliato() -> void:
	var p := _start([[1000, 0], [2000, 8], [3000, 0]])
	_hit(p, DL, 1000)
	_hit(p, KR, 2030)
	_hit(p, KL, 3000)   # bordo su una nota centro
	p.ruleset.update(9000)
	assert_eq(p.events.size(), 3)
	assert_eq(p.events[0].judgement, Judgement.Type.GREAT)
	assert_eq(p.events[1].judgement, Judgement.Type.GREAT)
	assert_eq(p.events[2].judgement, Judgement.Type.MISS)


func test_finestre_tamburo() -> void:
	var p := _start([[1000, 0], [2000, 0], [3000, 0]])
	_hit(p, DL, 1050)   # BUONO
	_hit(p, DL, 2090)   # oltre la finestra BUONO: MISS
	_hit(p, DL, 2850)   # troppo presto: ignorato
	p.ruleset.update(9000)
	assert_eq(p.events[0].judgement, Judgement.Type.OK)
	assert_eq(p.events[1].judgement, Judgement.Type.MISS)
	assert_eq(p.events[2].judgement, Judgement.Type.MISS, "la terza scade senza colpo")
	assert_eq(p.events.size(), 3)


func test_centro_e_bordo_insieme_miss() -> void:
	var p := _start([[1000, 0], [2000, 0]])
	p.ruleset.press(DL, 1000)
	p.ruleset.press(KL, 1001)
	p.ruleset.update(1001)
	assert_eq(p.events.size(), 1)
	assert_eq(p.events[0].judgement, Judgement.Type.MISS)
	_hit(p, DR, 2000)
	assert_eq(p.events[1].judgement, Judgement.Type.GREAT, "la nota dopo non è toccata")


func test_nota_grande_due_mani() -> void:
	var p := _start([[1000, 4], [2000, 4]])
	p.ruleset.press(DL, 1000)
	p.ruleset.press(DR, 1020)   # seconda mano entro 30 ms
	p.ruleset.update(1020)
	assert_eq(p.events.size(), 1)
	assert_true(p.events[0].is_strong)
	assert_eq(p.events[0].judgement, Judgement.Type.GREAT)
	# seconda mano troppo tardi (oltre 30 ms): giudizio normale, senza bonus
	_hit(p, DL, 2000)
	_hit(p, DR, 2040)
	p.ruleset.update(9000)
	assert_eq(p.events.size(), 2)
	assert_false(p.events[1].is_strong)


func test_nota_grande_stessa_mano_non_conta() -> void:
	var p := _start([[1000, 4]])
	p.ruleset.press(DL, 1000)
	p.ruleset.press(DL, 1010)   # stessa corsia: non è la seconda mano
	p.ruleset.update(1100)
	assert_eq(p.events.size(), 1)
	assert_false(p.events[0].is_strong)


func test_nota_grande_emessa_dopo_finestra() -> void:
	var p := _start([[1000, 4]])
	_hit(p, DL, 1000)
	assert_eq(p.events.size(), 0, "in attesa della seconda mano")
	p.ruleset.update(1031)
	assert_eq(p.events.size(), 1)


func test_rullo_tick() -> void:
	# rullo di 500 ms a 1000: tick ogni 125 ms (1000..1500), finestra ±62,5
	var p := _start(["256,192,1000,2,0,L|456:192,1,140", [2000, 0]])
	assert_eq(p.ruleset.judgeable_count(), 1, "i tick non contano come giudizi")
	_hit(p, DL, 1000)
	_hit(p, DR, 1130)
	_hit(p, DL, 1250)
	# il tick a 1375 viene saltato, quello a 1500 colpito
	_hit(p, DR, 1500)
	p.ruleset.update(1600)
	assert_eq(_of(p, Judgement.Type.TICK_HIT).size(), 4)
	assert_eq(_of(p, Judgement.Type.TICK_MISS).size(), 1)
	assert_eq(p.score.combo, 0, "i tick non danno combo")
	_hit(p, DL, 2000)
	assert_eq(p.events[-1].judgement, Judgement.Type.GREAT)


func test_rullo_qualsiasi_colore() -> void:
	var p := _start(["256,192,1000,2,0,L|456:192,1,140"])
	_hit(p, KL, 1000)
	_hit(p, KR, 1125)
	assert_eq(_of(p, Judgement.Type.TICK_HIT).size(), 2)


func test_girandola_alternata_e_cooldown() -> void:
	# girandola 1000-3000 con OD 5: 2 s × 5 × 1,65 = 16 colpi
	var p := _start(["256,192,1000,12,0,3000,0:0:0:0:"])
	_hit(p, DL, 1100)
	_hit(p, DL, 1150)    # stesso colore: non conta e cooldown fino a 1180
	_hit(p, KL, 1170)    # dentro il cooldown: non conta
	_hit(p, KL, 1200)    # conta
	assert_eq((p.ruleset as TaikoRuleset).swell_progress(0), 2)
	var t: float = 1300.0
	var kat: bool = false
	while (p.ruleset as TaikoRuleset).swell_progress(0) < 16:
		_hit(p, KL if kat else DL, t)
		kat = not kat
		t += 50.0
	var tail: Array[HitEvent] = _of(p, Judgement.Type.TICK_HIT).filter(func(e: HitEvent) -> bool: return e.is_tail)
	assert_eq(tail.size(), 1, "completamento")
	assert_true(p.ruleset.is_finished())


func test_girandola_un_colpo_per_frame() -> void:
	var p := _start(["256,192,1000,12,0,3000,0:0:0:0:"])
	p.ruleset.update(1100)
	p.ruleset.press(DL, 1100)
	p.ruleset.press(KL, 1105)
	p.ruleset.press(DR, 1110)
	p.ruleset.update(1110)
	assert_eq((p.ruleset as TaikoRuleset).swell_progress(0), 1)


func test_girandola_non_completata() -> void:
	var p := _start(["256,192,1000,12,0,3000,0:0:0:0:"])
	_hit(p, DL, 1100)
	p.ruleset.update(3100)
	var miss: Array[HitEvent] = _of(p, Judgement.Type.TICK_MISS)
	assert_eq(miss.size(), 1)
	assert_true(miss[0].is_tail)


func test_nessun_input_tutti_miss() -> void:
	var b: BeatmapData = OsuParser.parse_file(CoreTestHelpers.REFERENCE_MAPS[2])
	var p := CoreTestHelpers.start(b, CoreTestHelpers.settings())
	p.ruleset.update(b.last_object_end_ms() + 5000.0)
	assert_eq(CoreTestHelpers.count(p.events, Judgement.Type.MISS), p.ruleset.judgeable_count())
	assert_eq(CoreTestHelpers.count(p.events, Judgement.Type.TICK_HIT), 0)
	assert_eq(p.score.combo, 0)
	assert_true(p.ruleset.is_finished())


func test_autoplay_tutto_ottimo() -> void:
	var b: BeatmapData = OsuParser.parse_file(CoreTestHelpers.REFERENCE_MAPS[2])
	var p := CoreTestHelpers.autoplay(b, CoreTestHelpers.settings())
	assert_eq(CoreTestHelpers.count(p.events, Judgement.Type.GREAT), p.ruleset.judgeable_count())
	assert_eq(CoreTestHelpers.count(p.events, Judgement.Type.TICK_MISS), 0)
	for e in p.events:
		if e.judgement == Judgement.Type.GREAT and b.hit_objects[e.object_index].is_big:
			assert_true(e.is_strong)


## Codex: un rullo che inizia subito dopo una nota non deve rubarle il colpo in tempo.
## Kat a 1000, rullo da 1050 (tick ogni 125 ms, finestra ±62,5: accetta già da 987,5).
func test_rullo_non_ruba_il_colpo_alla_nota_precedente() -> void:
	var p := _start([[1000, 8], "256,192,1050,2,0,L|456:192,1,140"])
	_hit(p, KL, 1000)
	_hit(p, DL, 1050)
	p.ruleset.update(1700)
	assert_eq(p.events[0].object_index, 0, "il primo colpo va alla kat")
	assert_eq(p.events[0].judgement, Judgement.Type.GREAT)
	assert_true(_of(p, Judgement.Type.TICK_HIT).size() >= 1, "il rullo riceve il colpo successivo")
	assert_eq(_of(p, Judgement.Type.MISS).size(), 0)


## Lo stesso caso con l'automatico: tutte le note OTTIMO.
func test_autoplay_nota_seguita_da_rullo() -> void:
	var p := CoreTestHelpers.autoplay(_map([[1000, 8], "256,192,1050,2,0,L|456:192,1,140"]), CoreTestHelpers.settings())
	assert_eq(CoreTestHelpers.count(p.events, Judgement.Type.GREAT), 1)
	assert_eq(CoreTestHelpers.count(p.events, Judgement.Type.MISS), 0)


## Revisione di Codex: il rullo cede solo a una nota che lo precede e che riceverebbe un
## giudizio vero. Rullo breve da 1000, kat a 1070: il colpo a 980 resta al rullo.
func test_rullo_non_cede_a_una_nota_successiva() -> void:
	var p := _start(["256,192,1000,2,0,L|270:192,1,14", [1070, 8]])
	_hit(p, DL, 980)
	_hit(p, KL, 1070)
	p.ruleset.update(1700)
	assert_eq(_of(p, Judgement.Type.TICK_HIT).size() >= 1, true, "il colpo in anticipo va al rullo")
	assert_eq(_of(p, Judgement.Type.GREAT).size(), 1, "la kat resta colpibile")
	assert_eq(_of(p, Judgement.Type.MISS).size(), 0)
