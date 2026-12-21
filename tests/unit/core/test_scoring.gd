## Punteggio, accuracy e salute sulle mappe di riferimento e con eventi sintetici.
extends TestCase

const MODERN := PlaySettings.ScoringMode.MODERN
const CLASSIC := PlaySettings.ScoringMode.CLASSIC


func _ref(i: int) -> BeatmapData:
	var b: BeatmapData = OsuParser.parse_file(CoreTestHelpers.REFERENCE_MAPS[i])
	assert_not_null(b, CoreTestHelpers.REFERENCE_MAPS[i])
	return b


func test_perfetto_un_milione_tutte_le_mappe() -> void:
	for i in CoreTestHelpers.REFERENCE_MAPS.size():
		var b: BeatmapData = _ref(i)
		for mode in [MODERN, CLASSIC]:
			var p := CoreTestHelpers.autoplay(b, CoreTestHelpers.settings(mode))
			var label: String = "%s %s" % [CoreTestHelpers.REFERENCE_MAPS[i].get_file(), "CLASSIC" if mode == CLASSIC else "MODERN"]
			assert_almost(p.score.accuracy(), 1.0, 0.000001, "accuracy " + label)
			assert_eq(p.score.judged_count(), p.ruleset.judgeable_count(), "tutti giudicati " + label)
			if b.mode == BeatmapData.Mode.MANIA:
				assert_eq(p.score.score, 1000000, "punteggio " + label)
				assert_eq(p.score.max_combo, p.ruleset.judgeable_count(), "combo piena " + label)
				assert_eq(p.score.grade(), "SS", label)
			else:
				# Tamburo: in MODERN 1.000.000 più il bonus (note grandi, tick, girandole);
				# in CLASSIC (ScoreV1) il totale dipende dalla mappa: tutto OTTIMO
				assert_eq(p.score.count(Judgement.Type.GREAT), p.ruleset.judgeable_count(), label)
				if mode == MODERN:
					assert_eq(p.score.score - p.score.bonus_score, 1000000, "punteggio senza bonus " + label)
					assert_true(p.score.bonus_score > 0, "bonus presente " + label)
				else:
					assert_true(p.score.score > 0)
			assert_true(p.health.passed(), "passata " + label)


func test_nessun_input_tutti_miss_e_zero() -> void:
	for i in CoreTestHelpers.REFERENCE_MAPS.size():
		var b: BeatmapData = _ref(i)
		for mode in [MODERN, CLASSIC]:
			var s: PlaySettings = CoreTestHelpers.settings(mode, [ModId.Id.NO_FAIL])
			var p := CoreTestHelpers.start(b, s)
			p.ruleset.update(b.last_object_end_ms() + 5000.0)
			assert_eq(p.score.count(Judgement.Type.MISS), p.ruleset.judgeable_count(), CoreTestHelpers.REFERENCE_MAPS[i])
			assert_eq(p.score.score, 0)
			assert_almost(p.score.accuracy(), 0.0)
			assert_eq(p.score.max_combo, 0)
			assert_true(p.ruleset.is_finished())


func test_mezza_partita_sotto_il_milione() -> void:
	var b: BeatmapData = _ref(0)
	var p := CoreTestHelpers.start(b, CoreTestHelpers.settings(MODERN))
	var frames: Array = p.ruleset.autoplay_frames()
	CoreTestHelpers.run_frames(p, frames.slice(0, frames.size() / 2))
	assert_true(p.score.score > 0 and p.score.score < 1000000)
	assert_true(p.score.accuracy() < 1.0)


func test_v1_mania_bonus() -> void:
	# una sola nota GREAT in classico: (300 + bonus) / 320 del massimo
	var b: BeatmapData = _ref(0)
	var sp: ScoreProcessor = ScoreProcessor.create(b, CoreTestHelpers.settings(CLASSIC), 1)
	sp.apply(HitEvent.make(0, Judgement.Type.GREAT, 30.0, 1000.0, 0))
	assert_true(sp.score > 900000 and sp.score < 1000000, "300 vale meno di MAX: %d" % sp.score)
	assert_almost(sp.accuracy(), 300.0 / 300.0, 0.001, "accuracy classica: 300 = MAX")


func test_moltiplicatori_mod() -> void:
	var b: BeatmapData = _ref(0)
	var p := CoreTestHelpers.autoplay(b, CoreTestHelpers.settings(CLASSIC, [ModId.Id.EASY]))
	assert_eq(p.score.score, 500000, "FACILE dimezza")
	p = CoreTestHelpers.autoplay(b, CoreTestHelpers.settings(MODERN, [ModId.Id.NO_FAIL]))
	assert_eq(p.score.score, 1000000, "IMMORTALE non dimezza nel 4K moderno")
	var s: PlaySettings = CoreTestHelpers.settings(MODERN, [ModId.Id.HIDDEN, ModId.Id.DOUBLE_TIME])
	assert_almost(ModSystem.score_multiplier(BeatmapData.Mode.TAIKO, s), 1.06 * 1.12)
	assert_almost(ModSystem.score_multiplier(BeatmapData.Mode.MANIA, s), 1.0)
	s = CoreTestHelpers.settings(MODERN, [ModId.Id.HALF_TIME])
	assert_almost(ModSystem.score_multiplier(BeatmapData.Mode.TAIKO, s), 0.3)
	assert_almost(ModSystem.score_multiplier(BeatmapData.Mode.MANIA, s), 0.5)


func test_combo_lazer() -> void:
	assert_almost(ScoreProcessor.lazer_combo_factor(1), 0.5, 0.001, "minimo 0,5")
	assert_almost(ScoreProcessor.lazer_combo_factor(400), log(400.0) / log(4.0), 0.001)
	assert_almost(ScoreProcessor.lazer_combo_factor(5000), log(400.0) / log(4.0), 0.001, "tetto a 400")


# ------------------------------------------------------------------ salute

func _health(b: BeatmapData, mode: PlaySettings.ScoringMode = MODERN, mods: Array[int] = []) -> HealthProcessor:
	return HealthProcessor.create(b, CoreTestHelpers.settings(mode, mods), b.hit_objects.size())


func test_salute_4k_valori() -> void:
	var b: BeatmapData = _ref(0)
	b.hp_drain = 5.0
	var h: HealthProcessor = _health(b)
	var note: int = 0
	assert_almost(h.health_delta(HitEvent.make(note, Judgement.Type.MISS, NAN, 0)), -0.045)
	assert_almost(h.health_delta(HitEvent.make(note, Judgement.Type.MEH, 0, 0)), -0.0096)
	assert_almost(h.health_delta(HitEvent.make(note, Judgement.Type.OK, 0, 0)), 0.0)
	assert_almost(h.health_delta(HitEvent.make(note, Judgement.Type.PERFECT, 0, 0)), 0.003 * h.hp_multiplier_normal, 0.000001)
	assert_almost(h.health_delta(HitEvent.make(note, Judgement.Type.GREAT, 0, 0)), 0.0025 * h.hp_multiplier_normal, 0.000001)
	assert_true(h.hp_multiplier_normal >= 1.0)
	assert_almost(h.hp, 1.0)


func test_salute_4k_ln_moderna_mezzo_miss() -> void:
	var b: BeatmapData = _ref(1)
	var ln: int = -1
	for o in b.hit_objects:
		if o.kind == HitObjectData.Kind.HOLD:
			ln = o.index
			break
	assert_true(ln >= 0)
	var miss: float = -(b.hp_drain + 1.0) * 0.0075
	assert_almost(_health(b, MODERN).health_delta(HitEvent.make(ln, Judgement.Type.MISS, NAN, 0)), miss / 2.0)
	assert_almost(_health(b, CLASSIC).health_delta(HitEvent.make(ln, Judgement.Type.MISS, NAN, 0)), miss)


func test_salute_4k_fallimento() -> void:
	var b: BeatmapData = _ref(0)
	var h: HealthProcessor = _health(b)
	for i in 200:
		h.apply(HitEvent.make(i, Judgement.Type.MISS, NAN, i))
	assert_true(h.failed)
	assert_false(h.passed())
	var nf: HealthProcessor = _health(b, MODERN, [ModId.Id.NO_FAIL])
	for i in 200:
		nf.apply(HitEvent.make(i, Judgement.Type.MISS, NAN, i))
	assert_false(nf.failed)
	assert_true(nf.passed())


func test_salute_rigenerazione_ln() -> void:
	var b: BeatmapData = _ref(1)
	var h: HealthProcessor = _health(b)
	h.hp = 0.5
	h.update(0.0, 0)
	h.update(1000.0, 2)
	var per_s: float = HealthProcessor.HOLD_REGEN_PER_SECOND * h.hp_multiplier_normal * (0.0055 - b.hp_drain * 0.0005)
	assert_almost(h.hp, 0.5 + per_s * 2.0, 0.000001)


func test_morte_improvvisa_e_perfezione() -> void:
	var b: BeatmapData = _ref(0)
	var sd: HealthProcessor = _health(b, MODERN, [ModId.Id.SUDDEN_DEATH])
	sd.apply(HitEvent.make(0, Judgement.Type.OK, 0, 0))
	assert_false(sd.failed)
	sd.apply(HitEvent.make(1, Judgement.Type.MISS, NAN, 0))
	assert_true(sd.failed)
	var pf: HealthProcessor = _health(b, MODERN, [ModId.Id.PERFECT_ONLY])
	pf.apply(HitEvent.make(0, Judgement.Type.PERFECT, 0, 0))
	assert_false(pf.failed)
	pf.apply(HitEvent.make(1, Judgement.Type.GREAT, 0, 0))
	assert_true(pf.failed, "moderno: solo MAX")
	var pfc: HealthProcessor = _health(b, CLASSIC, [ModId.Id.PERFECT_ONLY])
	pfc.apply(HitEvent.make(1, Judgement.Type.GREAT, 0, 0))
	assert_false(pfc.failed, "classico: 300 ammesso")
	var sdt: HealthProcessor = _health(b, MODERN, [ModId.Id.SUDDEN_DEATH])
	sdt.apply(HitEvent.make(1, Judgement.Type.TICK_MISS, NAN, 0))
	assert_true(sdt.failed, "combo rotta di una nota lunga")


func test_salute_tamburo() -> void:
	var b: BeatmapData = _ref(2)
	var h: HealthProcessor = _health(b)
	assert_almost(h.hp, 0.0, 0.0001, "il Tamburo parte da 0")
	var hits: int = b.count_kind(HitObjectData.Kind.TAIKO_HIT)
	var hit_idx: int = -1
	var swell_idx: int = -1
	var roll_idx: int = -1
	for o in b.hit_objects:
		if o.kind == HitObjectData.Kind.TAIKO_HIT and hit_idx < 0:
			hit_idx = o.index
		elif o.kind == HitObjectData.Kind.SWELL and swell_idx < 0:
			swell_idx = o.index
		elif o.kind == HitObjectData.Kind.DRUMROLL and roll_idx < 0:
			roll_idx = o.index
	var mult: float = 1.0 / (3.0 * hits * HitWindows.difficulty_range(b.hp_drain, 0.5, 0.75, 0.98))
	var miss_mult: float = HitWindows.difficulty_range(b.hp_drain, 0.0018, 0.0075, 0.012)
	assert_almost(h.health_delta(HitEvent.make(hit_idx, Judgement.Type.GREAT, 0, 0)), 3.0 * mult, 0.000001)
	assert_almost(h.health_delta(HitEvent.make(hit_idx, Judgement.Type.OK, 0, 0)), 1.1 * mult, 0.000001)
	assert_almost(h.health_delta(HitEvent.make(hit_idx, Judgement.Type.MISS, NAN, 0)), -miss_mult, 0.000001)
	assert_almost(h.health_delta(HitEvent.make(swell_idx, Judgement.Type.TICK_MISS, NAN, 0, -1, true)), -0.65 * miss_mult, 0.000001)
	assert_almost(h.health_delta(HitEvent.make(roll_idx, Judgement.Type.TICK_HIT, NAN, 0)), 0.0)
	# tutto BUONO: 1,1/(3 × DR(...)) × colpi... con HP 5 vale 1,1/2,25 < 0,5 -> non passa
	for i in hits:
		h.apply(HitEvent.make(hit_idx, Judgement.Type.OK, 0, 0))
	assert_false(h.failed, "nel Tamburo non si fallisce durante la partita")
	assert_eq(h.passed(), h.hp >= 0.5)


## Codex: una mappa Tamburo con soli rulli non deve dare punti senza input
## (senza colpi normali la parte di combo valeva 1,0 per intero).
func test_tamburo_solo_rulli_senza_input_zero_punti() -> void:
	var text: String = "osu file format v14\n\n[General]\nMode: 1\n\n[Difficulty]\nHPDrainRate:5\nCircleSize:5\nOverallDifficulty:5\nSliderMultiplier:1.4\nSliderTickRate:1\n\n[TimingPoints]\n0,500,4,1,0,100,1,0\n\n[HitObjects]\n256,192,1000,2,0,L|456:192,1,140\n"
	var b: BeatmapData = OsuParser.parse_text(text)
	assert_not_null(b, OsuParser.last_error)
	for mode in [MODERN, CLASSIC]:
		var p := CoreTestHelpers.start(b, CoreTestHelpers.settings(mode, [ModId.Id.NO_FAIL]))
		p.ruleset.update(5000.0)
		assert_eq(p.score.score, 0, "nessun input, modalità %d" % mode)
		assert_eq(p.score.max_combo, 0)
		# Un tick colpito dà solo il suo bonus.
		var q := CoreTestHelpers.start(b, CoreTestHelpers.settings(mode, [ModId.Id.NO_FAIL]))
		q.ruleset.update(1000.0)
		q.ruleset.press(TaikoRuleset.Lane.DON_LEFT, 1000.0)
		q.ruleset.update(5000.0)
		assert_true(q.score.score > 0 and q.score.score < 10000, "solo il bonus del tick: %d" % q.score.score)


## Un update con un tempo precedente (input acquisito prima dell'ultimo frame) non deve
## riportare indietro l'orologio della salute: lo stesso tratto verrebbe contato due volte.
func test_salute_tempo_precedente_non_conta_due_volte() -> void:
	var b: BeatmapData = _ref(1)
	var h: HealthProcessor = _health(b)
	h.hp = 0.5
	h.update(0.0, 0)
	h.update(1000.0, 1)
	h.update(900.0, 1)
	h.update(1000.0, 1)
	var per_s: float = HealthProcessor.HOLD_REGEN_PER_SECOND * h.hp_multiplier_normal * (0.0055 - b.hp_drain * 0.0005)
	assert_almost(h.hp, 0.5 + per_s, 0.000001)
