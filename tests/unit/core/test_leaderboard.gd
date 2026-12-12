## Classifica in partita (src/core/leaderboard): timeline dai replay, fallback, ordinamento,
## finestra delle righe, filtri per mod e velocità, nessuna allocazione negli aggiornamenti.
extends TestCase


func _entry(score: int, ts: int = 0, timeline: ScoreTimeline = null) -> LeaderboardEntry:
	var e := LeaderboardEntry.new()
	e.score = score
	e.accuracy = 0.95
	e.timestamp = ts
	e.timeline = timeline
	return e


func _result(score: int, mods: Array[int] = [], rate: float = 1.0, ts: int = 1) -> PlayResult:
	var r := PlayResult.new()
	r.score = score
	r.mods = mods
	r.rate = rate
	r.timestamp = ts
	r.accuracy = 0.9
	return r


func _rivals(scores: Array) -> Array[LeaderboardEntry]:
	var out: Array[LeaderboardEntry] = []
	for i in scores.size():
		out.append(_entry(int(scores[i]), i + 1))
	return out


# ------------------------------------------------------------------ timeline

func test_timeline_da_replay_sintetico() -> void:
	var b: BeatmapData = CoreTestHelpers.load_map(CoreTestHelpers.REFERENCE_MAPS[0])
	var s: PlaySettings = CoreTestHelpers.settings()
	var play: CoreTestHelpers.Play = CoreTestHelpers.autoplay(b, s)
	var final_score: int = play.score.score
	var shuffled: Array[HitEvent] = play.events.duplicate()
	shuffled.reverse()  # l'ordine del file non conta: si ordina per tempo
	var tl: ScoreTimeline = ScoreTimeline.from_events(shuffled, b, s, play.ruleset.judgeable_count(), final_score)
	assert_eq(tl.size(), play.events.size())
	var first: float = float(b.first_object_time_ms())
	var last: float = float(b.last_object_end_ms())
	assert_eq(tl.score_at(first - 100.0), 0, "prima della prima nota")
	assert_almost(tl.accuracy_at(first - 100.0), 1.0)
	var mid: int = tl.score_at((first + last) * 0.5)
	assert_true(mid > 0 and mid < final_score, "a metà brano: %d su %d" % [mid, final_score])
	assert_eq(tl.score_at(last + 5000.0), final_score, "in fondo: il punteggio salvato")
	# salto indietro (pratica / seek): il cursore riparte
	assert_eq(tl.score_at(first - 100.0), 0, "dopo un salto all'indietro")
	assert_eq(tl.score_at((first + last) * 0.5), mid)


func test_timeline_scalata_sul_punteggio_salvato() -> void:
	var b: BeatmapData = CoreTestHelpers.load_map(CoreTestHelpers.REFERENCE_MAPS[0])
	var s: PlaySettings = CoreTestHelpers.settings()
	var play: CoreTestHelpers.Play = CoreTestHelpers.autoplay(b, s)
	var tl: ScoreTimeline = ScoreTimeline.from_events(play.events, b, s, play.ruleset.judgeable_count(), 500000)
	assert_eq(tl.scores[tl.size() - 1], 500000)


func test_fallback_proporzionale_senza_replay() -> void:
	var e := _entry(800000)
	assert_eq(e.score_at(12345.0, 0.0), 0)
	assert_eq(e.score_at(12345.0, 0.5), 400000)
	assert_eq(e.score_at(12345.0, 1.7), 800000, "oltre la fine resta il finale")
	assert_almost(e.accuracy_at(0.0), 0.95)


# ------------------------------------------------------------------ stato e righe

func test_zero_uno_tre_record() -> void:
	for n in [0, 1, 3]:
		var st := LiveLeaderboardState.new()
		var scores: Array = []
		for i in n:
			scores.append(900000 - i * 1000)
		st.setup(_rivals(scores), _entry(0), "final")
		st.update(0.0, 0.0, 0, 1.0)
		assert_eq(st.visible_count, n + 1, "%d record: righe" % n)
		assert_eq(st.player_rank, n + 1, "%d record: in fondo all'inizio" % n)


func test_parita_resta_davanti_il_record() -> void:
	var st := LiveLeaderboardState.new()
	st.setup(_rivals([500000]), _entry(0), "final")
	st.update(0.0, 1.0, 500000, 1.0)
	assert_eq(st.player_rank, 2, "a pari punteggio il record resta davanti")
	st.update(0.0, 1.0, 500001, 1.0)
	assert_eq(st.player_rank, 1)
	assert_eq(st.gained, 1, "sorpasso registrato")


func test_quindici_record_finestra_e_sorpasso_da_12_a_1() -> void:
	var scores: Array = []
	for i in 15:
		scores.append(1000000 - i * 10000)  # 1.000.000, 990.000, ..., 860.000
	var st := LiveLeaderboardState.new()
	st.setup(_rivals(scores), _entry(0), "final")
	st.update(0.0, 0.5, 895000, 0.9)  # tra il 11° (900.000) e il 12° (890.000)
	assert_eq(st.player_rank, 12)
	assert_eq(st.visible_count, LiveLeaderboardState.VISIBLE_RIVALS + 1)
	assert_eq(st.visible[0], 0, "il #1 sempre in testa")
	var has_player: bool = false
	for k in st.visible_count:
		if st.visible[k] == st.player_index():
			has_player = true
			assert_eq(st.rank_of(st.visible[k - 1]), 11, "subito sopra: chi va superato")
			assert_eq(st.rank_of(st.visible[k + 1]), 13, "e uno sotto")
	assert_true(has_player, "la riga del giocatore c'è")
	st.update(0.0, 1.0, 2000000, 1.0)
	assert_eq(st.player_rank, 1)
	assert_eq(st.gained, 11)
	assert_eq(st.visible[0], st.player_index())
	assert_eq(st.visible_count, 6)


func test_live_al_tempo_t_dalle_timeline() -> void:
	# rivale: 100 punti a 1 s, 300 a 2 s, 600 a 3 s
	var tl := ScoreTimeline.from_samples(PackedInt32Array([1000, 2000, 3000]),
			PackedInt32Array([100, 300, 600]), PackedInt32Array([10000, 9900, 9800]))
	var st := LiveLeaderboardState.new()
	st.setup([_entry(600, 1, tl)] as Array[LeaderboardEntry], _entry(0), "live")
	st.update(1500.0, 0.25, 200, 1.0)
	assert_eq(st.current_scores[0], 100)
	assert_eq(st.player_rank, 1, "a 1,5 s 200 > 100")
	st.update(2500.0, 0.5, 250, 1.0)
	assert_eq(st.player_rank, 2, "a 2,5 s 250 < 300")
	assert_almost(st.current_acc[0], 0.99, 0.0001)


func test_filtro_stesse_mod_e_velocita() -> void:
	var results: Array[PlayResult] = [
		_result(900000, [], 1.0), _result(950000, [ModId.Id.DOUBLE_TIME], 1.5),
		_result(800000, [], 1.2), _result(700000, [ModId.Id.AUTOPLAY], 1.0)]
	var p := LocalLeaderboardProvider.new(results)
	var all: Array[LeaderboardEntry] = p.fetch_entries("x", {"scope": "all", "with_timelines": false})
	assert_eq(all.size(), 4)
	assert_eq(all[0].score, 950000, "ordinati per punteggio")
	var same: Array[LeaderboardEntry] = p.fetch_entries("x", {"scope": "same", "mods": [], "rate": 1.0, "with_timelines": false})
	assert_eq(same.size(), 2, "stesse mod e velocità (l'automatico non conta)")
	var dt: Array[LeaderboardEntry] = p.fetch_entries("x", {"scope": "same", "mods": [ModId.Id.DOUBLE_TIME], "rate": 1.5})
	assert_eq(dt.size(), 1)
	assert_eq(dt[0].badge_text({ModId.Id.DOUBLE_TIME: "VE"}), "VE 1,50×")


func test_provider_usa_i_replay_e_il_fallback() -> void:
	var b: BeatmapData = CoreTestHelpers.load_map(CoreTestHelpers.REFERENCE_MAPS[0])
	var s: PlaySettings = CoreTestHelpers.settings()
	var play: CoreTestHelpers.Play = CoreTestHelpers.autoplay(b, s)
	var with_replay := _result(play.score.score)
	with_replay.set_meta("score_id", "a")
	var without := _result(100)
	without.set_meta("score_id", "b")
	var loader := func(r: PlayResult) -> Array[HitEvent]:
		return play.events if String(r.get_meta("score_id")) == "a" else ([] as Array[HitEvent])
	var p := LocalLeaderboardProvider.new([with_replay, without] as Array[PlayResult], loader, b, play.ruleset.judgeable_count())
	var e: Array[LeaderboardEntry] = p.fetch_entries("x", {})
	assert_true(e[0].has_timeline(), "replay letto")
	assert_false(e[1].has_timeline(), "replay mancante: fallback")


func test_aggiornamenti_senza_allocazioni_e_veloci() -> void:
	var rivals: Array[LeaderboardEntry] = []
	for i in 10:
		var n: int = 400
		var times := PackedInt32Array()
		var sc := PackedInt32Array()
		var acc := PackedInt32Array()
		for k in n:
			times.append(k * 250)
			sc.append(k * (1000 + i * 37))
			acc.append(9900)
		rivals.append(_entry(sc[n - 1], i, ScoreTimeline.from_samples(times, sc, acc)))
	var st := LiveLeaderboardState.new()
	st.setup(rivals, _entry(0), "live")
	st.update(0.0, 0.0, 0, 1.0)
	var objects_before: int = int(Performance.get_monitor(Performance.OBJECT_COUNT))
	var t0: int = Time.get_ticks_usec()
	for k in 2000:
		st.update(k * 50.0, k / 2000.0, k * 1100, 0.98)
	var per_tick_ms: float = (Time.get_ticks_usec() - t0) / 2000.0 / 1000.0
	assert_eq(int(Performance.get_monitor(Performance.OBJECT_COUNT)), objects_before, "nessun oggetto creato")
	assert_true(per_tick_ms < 0.1, "%.4f ms per aggiornamento" % per_tick_ms)
