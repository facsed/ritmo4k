## Finestre di giudizio 4K e Tamburo per OD 0/5/10, con mod e rate.
extends TestCase


func _mania(od: float, mode: PlaySettings.ScoringMode, mods: Array[int] = [], rate: float = 1.0) -> HitWindows:
	var s: PlaySettings = CoreTestHelpers.settings(mode, mods)
	s.custom_rate = rate
	return ManiaHitWindows.make(od, s)


func _taiko(od: float, mods: Array[int] = [], mode: PlaySettings.ScoringMode = PlaySettings.ScoringMode.MODERN) -> HitWindows:
	return TaikoHitWindows.make(od, CoreTestHelpers.settings(mode, mods))


func test_mania_classic_od() -> void:
	var c := PlaySettings.ScoringMode.CLASSIC
	var w: HitWindows = _mania(0, c)
	assert_almost(w.window(Judgement.Type.PERFECT), 16.5)
	assert_almost(w.window(Judgement.Type.GREAT), 64.5)
	assert_almost(w.window(Judgement.Type.GOOD), 97.5)
	assert_almost(w.window(Judgement.Type.OK), 127.5)
	assert_almost(w.window(Judgement.Type.MEH), 151.5)
	assert_almost(w.miss_window(), 188.5)
	w = _mania(5, c)
	assert_almost(w.window(Judgement.Type.PERFECT), 16.5, 0.001, "MAX costante in classico")
	assert_almost(w.window(Judgement.Type.GREAT), 49.5)
	assert_almost(w.miss_window(), 173.5)
	w = _mania(10, c)
	assert_almost(w.window(Judgement.Type.GREAT), 34.5)
	assert_almost(w.window(Judgement.Type.MEH), 121.5)
	assert_almost(w.miss_window(), 158.5)
	assert_almost(w.late_miss_limit(), w.window(Judgement.Type.OK), 0.001, "classico: niente 50 in ritardo")


func test_mania_modern_perfect_window() -> void:
	var m := PlaySettings.ScoringMode.MODERN
	assert_almost(_mania(0, m).window(Judgement.Type.PERFECT), 22.5)
	assert_almost(_mania(5, m).window(Judgement.Type.PERFECT), 19.5)
	assert_almost(_mania(10, m).window(Judgement.Type.PERFECT), 13.5)
	assert_almost(_mania(8, m).window(Judgement.Type.GREAT), 40.5)
	assert_almost(_mania(8, m).late_miss_limit(), _mania(8, m).window(Judgement.Type.MEH))


func test_mania_easy_hard_rate() -> void:
	var c := PlaySettings.ScoringMode.CLASSIC
	assert_almost(_mania(5, c, [ModId.Id.EASY]).window(Judgement.Type.GREAT), 68.5)
	assert_almost(_mania(5, c, [ModId.Id.HARD]).window(Judgement.Type.GREAT), 35.5)
	assert_almost(_mania(5, c, [ModId.Id.HARD]).window(Judgement.Type.PERFECT), 11.5, 0.001, "anche il MAX")
	# VELOCE: le finestre nel tempo della mappa crescono di 1,5 (in tempo reale restano uguali)
	assert_almost(_mania(5, c, [ModId.Id.DOUBLE_TIME]).window(Judgement.Type.GREAT), 73.5)
	assert_almost(_mania(5, c, [], 0.5).window(Judgement.Type.MEH), 68.5)


func test_mania_inclusione() -> void:
	var w: HitWindows = _mania(5, PlaySettings.ScoringMode.CLASSIC)
	assert_eq(w.judge(16.5), Judgement.Type.PERFECT, "<= incluso")
	assert_eq(w.judge(16.6), Judgement.Type.GREAT)
	assert_eq(w.judge(173.5), Judgement.Type.MISS)
	assert_eq(w.judge(174.0), Judgement.Type.NONE)
	assert_eq(w.judge_offset(130.0), Judgement.Type.MISS, "50 in ritardo = MISS in classico")
	assert_eq(w.judge_offset(-130.0), Judgement.Type.MEH, "50 in anticipo esiste")


func test_taiko_od() -> void:
	var w: HitWindows = _taiko(0)
	assert_almost(w.window(Judgement.Type.GREAT), 49.5)
	assert_almost(w.window(Judgement.Type.OK), 119.5)
	assert_almost(w.miss_window(), 134.5)
	w = _taiko(5)
	assert_almost(w.window(Judgement.Type.GREAT), 34.5)
	assert_almost(w.window(Judgement.Type.OK), 79.5)
	assert_almost(w.miss_window(), 94.5)
	w = _taiko(10)
	assert_almost(w.window(Judgement.Type.GREAT), 19.5)
	assert_almost(w.window(Judgement.Type.OK), 49.5)
	assert_almost(w.miss_window(), 69.5)
	assert_almost(_taiko(10, [], PlaySettings.ScoringMode.CLASSIC).miss_window(), 70.5, 0.001, "MISS classico con <=")


func test_taiko_inclusione_stretta() -> void:
	var w: HitWindows = _taiko(5)
	assert_eq(w.judge(34.0), Judgement.Type.GREAT)
	assert_eq(w.judge(35.0), Judgement.Type.OK, "35 ms non è OTTIMO con OD 5 (<)")


func test_taiko_mods() -> void:
	assert_almost(_taiko(8, [ModId.Id.EASY]).window(Judgement.Type.GREAT), 37.5, 0.001, "FACILE: OD × 0,5")
	assert_almost(_taiko(8, [ModId.Id.HARD]).window(Judgement.Type.GREAT), 19.5, 0.001, "DURO: OD × 1,4 max 10")
	assert_almost(_taiko(5, [ModId.Id.HARD]).window(Judgement.Type.GREAT), 28.5)
	# il rate non tocca le finestre nel tempo della mappa (in tempo reale ×2/3 con VELOCE)
	assert_almost(_taiko(5, [ModId.Id.DOUBLE_TIME]).window(Judgement.Type.GREAT), 34.5)


func test_difficulty_range() -> void:
	assert_almost(HitWindows.difficulty_range(0, 3, 5, 7.5), 3.0)
	assert_almost(HitWindows.difficulty_range(5, 3, 5, 7.5), 5.0)
	assert_almost(HitWindows.difficulty_range(10, 3, 5, 7.5), 7.5)
	assert_almost(HitWindows.difficulty_range(7, 3, 5, 7.5), 6.0)
