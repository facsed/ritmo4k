## Benchmark dell'archivio punteggi: 1.000 partite × 1.500 note.
## Obiettivi (docs/RICERCA.md §5): caricamento dell'indice < 30 ms, salvataggio a fine partita < 5 ms.
## Confronto con il vecchio scores.json monolitico (misurato su 100 partite: cresce in modo lineare).
## Le soglie degli assert sono più larghe degli obiettivi (macchine e dischi diversi): i numeri veri
## sono stampati con [bench].
extends TestCase

const PLAYS := 1000
const NOTES := 1500
const LEGACY_PLAYS := 100


func _events(n: int) -> Array[HitEvent]:
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var out: Array[HitEvent] = []
	for i in n:
		var off: float = rng.randfn(4.0, 18.0)
		var j: Judgement.Type = Judgement.Type.PERFECT if absf(off) < 16.5 else Judgement.Type.GREAT
		if i % 97 == 13:
			j = Judgement.Type.MISS
			off = NAN
		out.append(HitEvent.make(i, j, off, 1000.0 + i * 140.0, i % 4))
	return out


func _result(i: int, events: Array[HitEvent]) -> PlayResult:
	var r := PlayResult.new()
	r.osu_path = "res://songs/mappa_%03d/mappa.osu" % (i % 300)
	r.title = "Brano %d" % i
	r.artist = "Artista"
	r.version = "Difficile"
	r.score = 500000 + i * 37
	r.accuracy = 0.95
	r.max_combo = NOTES
	r.max_possible_combo = NOTES
	r.counts = {int(Judgement.Type.PERFECT): 1400, int(Judgement.Type.GREAT): 85, int(Judgement.Type.MISS): 15}
	r.grade = "S"
	r.timestamp = 1700000000 + i
	r.hit_events = events
	r.unstable_rate = 180.0
	r.mean_offset_ms = 4.0
	return r


func test_archivio_1000_partite() -> void:
	var root: String = PerfHelpers.temp_dir("bench_scores")
	var events: Array[HitEvent] = _events(NOTES)
	var s := ScoreStorage.new(root)
	s.ensure_loaded()
	var total: int = 0
	var worst: int = 0
	var last_100: int = 0
	for i in PLAYS:
		var r: PlayResult = _result(i, events)
		var t0: int = Time.get_ticks_usec()
		s.save(r)
		var el: int = Time.get_ticks_usec() - t0
		total += el
		worst = maxi(worst, el)
		if i >= PLAYS - 100:
			last_100 += el
	var avg_ms: float = total / 1000.0 / PLAYS
	var late_ms: float = last_100 / 1000.0 / 100.0
	print("    [bench] salvataggio: medio %.2f ms, ultime 100 (indice pieno) %.2f ms, massimo %.2f ms" % [avg_ms, late_ms, worst / 1000.0])
	var index_kb: float = FileAccess.get_file_as_bytes(s.index_path()).size() / 1024.0
	# avvio a freddo dell'archivio: istanza nuova, lettura dell'indice
	# (5 ripetizioni: altri processi sulla macchina sporcano le misure; riporto minimo e mediana)
	var loads: Array[float] = []
	var cold: ScoreStorage = null
	for k in 5:
		cold = ScoreStorage.new(root)
		var t1: int = Time.get_ticks_usec()
		cold.ensure_loaded()
		loads.append((Time.get_ticks_usec() - t1) / 1000.0)
	loads.sort()
	var load_ms: float = loads[2]
	print("    [bench] caricamento indice: minimo %.2f ms, mediana %.2f ms, massimo %.2f ms" % [loads[0], loads[2], loads[4]])
	assert_eq(cold.count(), PLAYS)
	var t2: int = Time.get_ticks_usec()
	var best: Array[PlayResult] = cold.best_scores("res://songs/mappa_007/mappa.osu", 3)
	var best_ms: float = (Time.get_ticks_usec() - t2) / 1000.0
	var t3: int = Time.get_ticks_usec()
	var ev: Array[HitEvent] = cold.events_for(best[0])
	var events_ms: float = (Time.get_ticks_usec() - t3) / 1000.0
	assert_eq(ev.size(), NOTES)
	var replays_kb: float = 0.0
	for f in DirAccess.get_files_at(cold.replay_dir()):
		replays_kb += FileAccess.get_file_as_bytes(cold.replay_dir().path_join(f)).size() / 1024.0
	print("    [bench] indice %d partite: %.0f KB, caricamento %.2f ms; best_scores %.3f ms; eventi di un replay %.2f ms; replay in totale %.0f KB (%.1f KB l'uno)" % [
		PLAYS, index_kb, load_ms, best_ms, events_ms, replays_kb, replays_kb / PLAYS])
	# Salvataggio come lo fa il gioco (async_writes): tempo sul thread principale e tempo totale.
	cold.async_writes = true
	var main_total: int = 0
	var main_worst: int = 0
	var t4: int = Time.get_ticks_usec()
	for i in 100:
		var r2: PlayResult = _result(PLAYS + i, events)
		var t5: int = Time.get_ticks_usec()
		cold.save(r2)
		var el2: int = Time.get_ticks_usec() - t5
		main_total += el2
		main_worst = maxi(main_worst, el2)
		# il gioco salva una volta a fine partita: aspetto la scrittura, come se passasse del tempo
		cold.wait_writes()
	var wall_ms: float = (Time.get_ticks_usec() - t4) / 1000.0 / 100.0
	var main_ms: float = main_total / 1000.0 / 100.0
	print("    [bench] salvataggio in background (come nel gioco): thread principale medio %.3f ms (massimo %.3f ms), scrittura completa %.2f ms" % [
		main_ms, main_worst / 1000.0, wall_ms])
	assert_eq(ScoreStorage.new(root).count(), PLAYS + 100, "tutto scritto su disco")
	assert_true(load_ms < 90.0, "caricamento indice (obiettivo 30 ms): %.2f ms" % load_ms)
	assert_true(main_ms < 5.0, "salvataggio sul thread principale (obiettivo 5 ms): %.3f ms" % main_ms)
	assert_true(late_ms < 40.0, "salvataggio sincrono completo: %.2f ms" % late_ms)
	PerfHelpers.remove_tree(root)


## Il vecchio metodo (v0.2): un unico scores.json con tutti gli eventi, riletto e riscritto per intero.
func test_vecchio_scores_json_per_confronto() -> void:
	var root: String = PerfHelpers.temp_dir("bench_legacy")
	var events: Array[HitEvent] = _events(NOTES)
	var path: String = root.path_join("scores.json")
	var all: Array = []
	for i in LEGACY_PLAYS:
		all.append(_result(i, events).to_dict())
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(JSON.stringify(all))
	f.close()
	var mb: float = FileAccess.get_file_as_bytes(path).size() / 1048576.0
	# caricamento (come Game.load_scores_raw della v0.2)
	var t0: int = Time.get_ticks_usec()
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	var load_ms: float = (Time.get_ticks_usec() - t0) / 1000.0
	# salvataggio (come Game.save_result della v0.2: rilegge, aggiunge, riscrive)
	var t1: int = Time.get_ticks_usec()
	var again: Array = JSON.parse_string(FileAccess.get_file_as_string(path))
	again.append(_result(LEGACY_PLAYS, events).to_dict())
	f = FileAccess.open(path, FileAccess.WRITE)
	f.store_string(JSON.stringify(again))
	f.close()
	var save_ms: float = (Time.get_ticks_usec() - t1) / 1000.0
	print("    [bench] VECCHIO scores.json con %d partite: %.1f MB, caricamento %.0f ms, salvataggio %.0f ms (cresce con il numero di partite)" % [
		LEGACY_PLAYS, mb, load_ms, save_ms])
	assert_true(parsed is Array)
	# migrazione di questo file nel formato nuovo
	var s := ScoreStorage.new(root)
	var t2: int = Time.get_ticks_usec()
	s.ensure_loaded()
	var mig_ms: float = (Time.get_ticks_usec() - t2) / 1000.0
	assert_eq(s.count(), LEGACY_PLAYS + 1)
	assert_eq(s.last_load_status, "migrated")
	print("    [bench] migrazione di %d partite: %.0f ms (una volta sola, in background all'avvio)" % [LEGACY_PLAYS + 1, mig_ms])
	PerfHelpers.remove_tree(root)
