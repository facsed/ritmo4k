## v0.7: OD e HP scelti prima della partita (DifficultyResolver, ModSystem.apply_to_beatmap,
## finestre, vita, tag "OD 8,5" e filtro "stesse mod" della classifica).
extends TestCase


func _map(mode: BeatmapData.Mode, od: float, hp: float = 5.0) -> BeatmapData:
	var b := BeatmapData.new()
	b.mode = mode
	b.circle_size = 4.0
	b.overall_difficulty = od
	b.hp_drain = hp
	return b


func _settings(od_override: float, hp_override: float = -1.0, mods: Array[int] = []) -> PlaySettings:
	var s: PlaySettings = CoreTestHelpers.settings(PlaySettings.ScoringMode.MODERN, mods)
	s.od_override = od_override
	s.hp_override = hp_override
	return s


func test_override_restringe_le_finestre_senza_toccare_la_mappa() -> void:
	var b: BeatmapData = _map(BeatmapData.Mode.MANIA, 5.0)
	var s: PlaySettings = _settings(8.5)
	var played: BeatmapData = ModSystem.apply_to_beatmap(b, s)
	assert_almost(b.overall_difficulty, 5.0, 0.0001, "la mappa della libreria resta intatta")
	assert_almost(played.overall_difficulty, 8.5, 0.0001, "la copia ha l'OD scelto")
	var base: HitWindows = HitWindows.create(b, s)
	var custom: HitWindows = HitWindows.create(played, s)
	assert_almost(base.window(Judgement.Type.GREAT), 49.5)
	assert_almost(custom.window(Judgement.Type.GREAT), 38.5, 0.001, "64 - 3 × 8,5 = 38,5")
	assert_true(custom.window(Judgement.Type.MEH) < base.window(Judgement.Type.MEH))


func test_senza_override_la_copia_ha_i_valori_della_mappa() -> void:
	var b: BeatmapData = _map(BeatmapData.Mode.MANIA, 6.3, 7.1)
	var played: BeatmapData = ModSystem.apply_to_beatmap(b, _settings(-1.0, -1.0))
	assert_almost(played.overall_difficulty, 6.3)
	assert_almost(played.hp_drain, 7.1)
	assert_false(DifficultyResolver.has_overrides(_settings(-1.0, -1.0)))
	assert_true(DifficultyResolver.has_overrides(_settings(-1.0, 3.0)))


func test_override_piu_duro_si_sommano() -> void:
	# L'override sostituisce l'OD BASE: DURO stringe ancora (×5/7) sopra il nuovo valore.
	var b: BeatmapData = _map(BeatmapData.Mode.MANIA, 5.0)
	var s: PlaySettings = _settings(8.5, -1.0, [ModId.Id.HARD])
	var w: HitWindows = HitWindows.create(ModSystem.apply_to_beatmap(b, s), s)
	assert_almost(w.window(Judgement.Type.GREAT), 27.5, 0.001, "floor(38,5 × 5/7) + 0,5")
	# Tamburo: DURO moltiplica l'OD base scelto (6 × 1,4 = 8,4).
	var t: BeatmapData = _map(BeatmapData.Mode.TAIKO, 3.0)
	var ts: PlaySettings = _settings(6.0, -1.0, [ModId.Id.HARD])
	var tw: TaikoHitWindows = HitWindows.create(ModSystem.apply_to_beatmap(t, ts), ts) as TaikoHitWindows
	assert_almost(tw.effective_od, 8.4, 0.0001)


func test_od_4k_fino_a_15_finestre_positive() -> void:
	assert_almost(DifficultyResolver.clamp_od(17.0, BeatmapData.Mode.MANIA), 15.0)
	assert_almost(DifficultyResolver.clamp_od(-2.0, BeatmapData.Mode.MANIA), 0.0)
	for mode in [PlaySettings.ScoringMode.MODERN, PlaySettings.ScoringMode.CLASSIC]:
		for mods: Array[int] in [[] as Array[int], [ModId.Id.HARD] as Array[int]]:
			var s: PlaySettings = CoreTestHelpers.settings(mode, mods)
			s.custom_rate = 2.0 if mods.is_empty() else 0.5
			var w: HitWindows = ManiaHitWindows.make(15.0, s)
			for j in w.order:
				assert_true(w.window(j) > 0.0, "finestra positiva a OD 15")
	# Oltre 10 le finestre continuano a stringersi (il vecchio limite era 10).
	var m := CoreTestHelpers.settings()
	assert_true(ManiaHitWindows.make(12.0, m).window(Judgement.Type.GREAT) < ManiaHitWindows.make(10.0, m).window(Judgement.Type.GREAT))
	assert_almost(ManiaHitWindows.make(15.0, m).window(Judgement.Type.GREAT), 19.5)


func test_od_tamburo_fino_a_10() -> void:
	assert_almost(DifficultyResolver.clamp_od(12.0, BeatmapData.Mode.TAIKO), 10.0)
	assert_almost(DifficultyResolver.od_max(BeatmapData.Mode.TAIKO), 10.0)
	var t: BeatmapData = ModSystem.apply_to_beatmap(_map(BeatmapData.Mode.TAIKO, 4.0), _settings(12.0))
	assert_almost(t.overall_difficulty, 10.0, 0.0001, "override limitato a 10 nel Tamburo")


func test_passi_e_limiti() -> void:
	var M := BeatmapData.Mode.MANIA
	assert_almost(DifficultyResolver.step_od(7.0, 1, false, M), 7.5)
	assert_almost(DifficultyResolver.step_od(7.0, -1, true, M), 6.9)
	assert_almost(DifficultyResolver.step_od(14.8, 1, false, M), 15.0)
	assert_almost(DifficultyResolver.step_hp(0.2, -1, false), 0.0)
	assert_almost(DifficultyResolver.step_hp(9.9, 1, true), 10.0)
	assert_almost(DifficultyResolver.clamp_hp(12.0), 10.0)
	assert_almost(DifficultyResolver.clamp_od(7.04, M), 7.0, 0.0001, "arrotondato a un decimale")


func test_override_hp_cambia_la_vita_ma_non_il_tag() -> void:
	var b: BeatmapData = CoreTestHelpers.load_map(CoreTestHelpers.REFERENCE_MAPS[0])
	b.hp_drain = 5.0
	var s: PlaySettings = _settings(-1.0, 9.0)
	var played: BeatmapData = ModSystem.apply_to_beatmap(b, s)
	assert_almost(b.hp_drain, 5.0, 0.0001, "la mappa resta intatta")
	var normal: HealthProcessor = HealthProcessor.create(b, s, b.hit_objects.size())
	var hard: HealthProcessor = HealthProcessor.create(played, s, played.hit_objects.size())
	var miss := HitEvent.make(0, Judgement.Type.MISS, NAN, 0)
	assert_true(hard.health_delta(miss) < normal.health_delta(miss), "HP 9: un MISS toglie più vita")
	var r := PlayResult.new()
	DifficultyResolver.fill_result(r, b.overall_difficulty, played.overall_difficulty, played.hp_drain)
	assert_almost(r.hp_used, 9.0)
	assert_false(r.od_custom, "l'HP non rende personalizzato l'OD")
	assert_eq(DifficultyResolver.format_od_badge(r.od_used, r.od_custom), "")
	assert_eq(LeaderboardEntry.from_result(r).badge_text({}), "", "nessun tag per l'HP")


func test_tag_od_solo_se_personalizzato() -> void:
	assert_eq(DifficultyResolver.format_od_badge(8.5, true), "OD 8,5")
	assert_eq(DifficultyResolver.format_od_badge(8.5, false), "")
	assert_eq(DifficultyResolver.format_od_badge(-1.0, true), "", "punteggio v0.6")
	assert_eq(DifficultyResolver.format_od_badge(10.0, true), "OD 10,0")
	var r := PlayResult.new()
	DifficultyResolver.fill_result(r, 7.0, 8.5, 6.0)
	assert_true(r.od_custom)
	assert_almost(r.od_used, 8.5)
	DifficultyResolver.fill_result(r, 7.0, 7.0, 6.0)
	assert_false(r.od_custom, "override uguale alla mappa: niente tag")
	assert_false(DifficultyResolver.is_custom(7.25, 7.3), "arrotondamento a un decimale")
	assert_true(DifficultyResolver.is_custom(7.0, 7.1))


func test_badge_dopo_il_rate() -> void:
	var r := PlayResult.new()
	r.mods = [ModId.Id.HARD]
	r.rate = 1.2
	r.od_used = 8.5
	r.od_custom = true
	var e: LeaderboardEntry = LeaderboardEntry.from_result(r)
	assert_eq(e.badge_text({ModId.Id.HARD: "DU"}), "DU 1,20× OD 8,5")
	r.od_custom = false
	assert_eq(LeaderboardEntry.from_result(r).badge_text({ModId.Id.HARD: "DU"}), "DU 1,20×")


func test_filtro_classifica_e_punteggi_v06() -> void:
	var none: Array[int] = []
	# Punteggio v0.6: nel JSON non c'è "od_used".
	var legacy: PlayResult = PlayResult.from_dict({"score": 900000, "mods": [], "rate": 1.0})
	assert_almost(legacy.od_used, -1.0)
	assert_false(legacy.od_custom)
	# All'OD standard della mappa (7,0) il punteggio v0.6 compare...
	assert_true(LeaderboardProvider.matches_scope("same", legacy.mods, legacy.rate, none, 1.0, legacy.od_used, 7.0, 7.0))
	# ...con un OD scelto (9,5) no.
	assert_false(LeaderboardProvider.matches_scope("same", legacy.mods, legacy.rate, none, 1.0, legacy.od_used, 9.5, 7.0))
	# "Tutti" mostra comunque tutto; senza OD nel filtro si comporta come in v0.6.
	assert_true(LeaderboardProvider.matches_scope("all", legacy.mods, legacy.rate, none, 1.0, legacy.od_used, 9.5, 7.0))
	assert_true(LeaderboardProvider.matches_scope("same", legacy.mods, legacy.rate, none, 1.0))
	# Punteggi nuovi: si confronta od_used.
	assert_true(LeaderboardProvider.matches_scope("same", none, 1.0, none, 1.0, 9.5, 9.5, 7.0))
	assert_false(LeaderboardProvider.matches_scope("same", none, 1.0, none, 1.0, 2.0, 9.0, 7.0))
	# Dal provider, con le chiavi "od" e "map_od" del filtro.
	var custom := PlayResult.new()
	custom.score = 950000
	custom.od_used = 9.5
	custom.od_custom = true
	var p := LocalLeaderboardProvider.new([legacy, custom] as Array[PlayResult])
	var std: Array[LeaderboardEntry] = p.fetch_entries("x", {"scope": "same", "od": 7.0, "map_od": 7.0, "with_timelines": false})
	assert_eq(std.size(), 1)
	assert_eq(std[0].score, 900000)
	var hard: Array[LeaderboardEntry] = p.fetch_entries("x", {"scope": "same", "od": 9.5, "map_od": 7.0, "with_timelines": false})
	assert_eq(hard.size(), 1)
	assert_eq(hard[0].badge_text({}), "OD 9,5")
	assert_eq(p.fetch_entries("x", {"scope": "all", "with_timelines": false}).size(), 2)


func test_azzeramento_al_cambio_di_mappa() -> void:
	var o: OdHpOverrides = OdHpOverrides.new()
	o.select("a.osu")
	o.od_override = 8.5
	o.hp_override = 3.0
	o.select("a.osu")
	assert_almost(o.od_override, 8.5, 0.0001, "stessa mappa: valori tenuti")
	o.select("b.osu")
	assert_almost(o.od_override, -1.0, 0.0001, "mappa nuova: si torna ai valori della mappa")
	assert_almost(o.hp_override, -1.0)
	# Ritorno dalla partita: la schermata si ricrea, ma la mappa è la stessa appena giocata.
	var s := _settings(9.0, 2.0)
	var back: OdHpOverrides = OdHpOverrides.new()
	back.restore("b.osu", "b.osu", s)
	assert_almost(back.od_override, 9.0)
	back.restore("c.osu", "b.osu", s)
	assert_almost(back.od_override, -1.0, 0.0001, "altra mappa: niente recupero")
	var out := PlaySettings.new()
	back.select("c.osu")
	back.od_override = 6.0
	back.copy_to(out)
	assert_almost(out.od_override, 6.0)
	assert_almost(out.hp_override, -1.0)
