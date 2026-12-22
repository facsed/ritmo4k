## Archivio dei punteggi (src/runtime/score_storage.gd): andata e ritorno, migrazione dal vecchio
## scores.json, file rotti. Lavora in una cartella temporanea del sistema, mai in user://.
extends TestCase

var _root: String = ""


func before_each() -> void:
	_root = PerfHelpers.temp_dir("score_storage")


## Risultato finto con eventi "difficili": scarti NaN, code, note grandi, corsia -1.
func _result(path: String, score: int, events: int, ts: int) -> PlayResult:
	var r := PlayResult.new()
	r.osu_path = path
	r.title = "Titolo è unicode ♪"
	r.artist = "Artista"
	r.version = "Difficile"
	r.mode = BeatmapData.Mode.TAIKO if path.ends_with("t.osu") else BeatmapData.Mode.MANIA
	r.mods = [ModId.Id.HIDDEN]
	r.rate = 1.25
	r.scoring_mode = PlaySettings.ScoringMode.CLASSIC
	r.score = score
	r.accuracy = 0.9731
	r.max_combo = 321
	r.max_possible_combo = 400
	r.counts = {int(Judgement.Type.PERFECT): 300, int(Judgement.Type.MISS): 3}
	r.grade = "A"
	r.passed = true
	r.final_hp = 0.66
	r.timestamp = ts
	for i in events:
		var off: float = NAN if i % 7 == 3 else float(i % 41) - 20.5
		var j: Judgement.Type = Judgement.Type.MISS if is_nan(off) else Judgement.Type.GREAT
		var e := HitEvent.make(i, j, off, 1000.0 + i * 37.25, (i % 5) - 1, i % 9 == 0)
		e.is_strong = i % 11 == 0
		r.hit_events.append(e)
	r.compute_offset_stats()
	return r


func _same_events(got: Array[HitEvent], exp: Array[HitEvent], label: String) -> void:
	assert_eq(got.size(), exp.size(), label + ": numero di eventi")
	for i in mini(got.size(), exp.size()):
		var a: HitEvent = got[i]
		var e: HitEvent = exp[i]
		var same_off: bool = (is_nan(a.offset_ms) and is_nan(e.offset_ms)) or absf(a.offset_ms - e.offset_ms) < 0.001
		if a.object_index != e.object_index or a.judgement != e.judgement or not same_off \
				or absf(a.time_ms - e.time_ms) > 0.001 or a.lane != e.lane or a.is_tail != e.is_tail \
				or a.is_strong != e.is_strong:
			_fail("%s: evento %d diverso: %s invece di %s" % [label, i, a, e])
			return


func test_andata_e_ritorno() -> void:
	var s := ScoreStorage.new(_root)
	assert_eq(s.count(), 0)
	assert_eq(s.last_load_status, "empty")
	var a: PlayResult = _result("res://songs/x/a.osu", 500000, 120, 1000)
	var b: PlayResult = _result("res://songs/x/a.osu", 900000, 80, 1001)
	var c: PlayResult = _result("res://songs/y/t.osu", 700000, 50, 1002)
	for r in [a, b, c]:
		var id: String = s.save(r)
		assert_true(id != "", "salvato")
		assert_eq(String(r.get_meta("score_id", "")), id, "id nel meta")
		assert_true(FileAccess.file_exists(s.replay_path(id)), "replay scritto")
		assert_false(FileAccess.file_exists(s.replay_path(id) + ".tmp"), "niente .tmp rimasti")
	assert_false(FileAccess.file_exists(s.index_path() + ".tmp"), "niente .tmp dell'indice")
	assert_eq(s.count(), 3)
	# rileggo da disco con un'istanza nuova
	var s2 := ScoreStorage.new(_root)
	assert_eq(s2.count(), 3)
	assert_eq(s2.last_load_status, "ok")
	var best: Array[PlayResult] = s2.best_scores("res://songs/x/a.osu")
	assert_eq(best.size(), 2)
	assert_eq(best[0].score, 900000, "ordinati dal più alto")
	assert_eq(best[1].score, 500000)
	assert_eq(s2.best_scores("res://songs/x/a.osu", 1).size(), 1, "limite")
	assert_eq(s2.best_scores("non/esiste.osu").size(), 0)
	var top: PlayResult = best[0]
	assert_true(top.hit_events.is_empty(), "l'indice non carica gli eventi")
	assert_eq(top.title, b.title)
	assert_eq(top.mode, b.mode)
	assert_eq(top.mods, b.mods)
	assert_almost(top.rate, 1.25)
	assert_eq(top.scoring_mode, PlaySettings.ScoringMode.CLASSIC)
	assert_almost(top.accuracy, b.accuracy, 0.00001)
	assert_eq(top.count(Judgement.Type.PERFECT), 300)
	assert_eq(top.count(Judgement.Type.MISS), 3)
	assert_eq(top.timestamp, 1001)
	assert_almost(top.unstable_rate, b.unstable_rate, 0.001)
	# eventi su richiesta
	_same_events(s2.events_for(top), b.hit_events, "eventi dal replay")
	_same_events(s2.load_events(String(a.get_meta("score_id"))), a.hit_events, "eventi di a")
	var taiko: Array[PlayResult] = s2.best_scores("res://songs/y/t.osu")
	assert_eq(taiko[0].mode, BeatmapData.Mode.TAIKO)
	# un risultato con gli eventi in memoria li restituisce senza leggere il disco
	assert_eq(s2.events_for(c).size(), 50)


func test_salvataggio_in_background() -> void:
	var s := ScoreStorage.new(_root)
	s.async_writes = true
	var a: PlayResult = _result("res://bg.osu", 10, 300, 1)
	var b: PlayResult = _result("res://bg.osu", 20, 300, 2)
	var id_a: String = s.save(a)
	var id_b: String = s.save(b)  # aspetta da solo la scrittura precedente
	assert_true(id_a != "" and id_b != "")
	assert_eq(s.best_scores("res://bg.osu")[0].score, 20, "la memoria è aggiornata subito")
	_same_events(s.load_events(id_a), a.hit_events, "load_events aspetta la scrittura")
	s.wait_writes()
	assert_eq(ScoreStorage.new(_root).count(), 2, "su disco dopo wait_writes")
	# il PlayResult originale può cambiare dopo save(): il replay ha la copia degli eventi
	b.hit_events.clear()
	assert_eq(s.load_events(id_b).size(), 300)


func test_indice_compatto() -> void:
	var s := ScoreStorage.new(_root)
	s.save(_result("res://a.osu", 1, 1500, 5))
	var lines: PackedStringArray = FileAccess.get_file_as_string(s.index_path()).split("\n", false)
	assert_eq(lines.size(), 2, "intestazione + una riga per partita")
	assert_true(lines[1].length() < 600, "riga leggera (%d byte)" % lines[1].length())
	assert_false("hit_events" in lines[1], "niente eventi nell'indice")


func _write_legacy(results: Array[PlayResult], extra: Array = []) -> String:
	var all: Array = []
	for r in results:
		all.append(r.to_dict())
	all.append_array(extra)
	var text: String = JSON.stringify(all)
	var f := FileAccess.open(_root.path_join("scores.json"), FileAccess.WRITE)
	f.store_string(text)
	f.close()
	return text


func test_migrazione() -> void:
	var a: PlayResult = _result("res://m.osu", 400000, 30, 2000)
	var b: PlayResult = _result("res://m.osu", 800000, 40, 2001)
	var text: String = _write_legacy([a, b], ["non un dizionario", 42])
	var s := ScoreStorage.new(_root)
	assert_true(s.needs_migration())
	assert_eq(s.count(), 2, "due partite valide migrate")
	assert_eq(s.last_load_status, "migrated")
	assert_false(FileAccess.file_exists(_root.path_join("scores.json")), "vecchio file spostato")
	assert_eq(FileAccess.get_file_as_string(_root.path_join("scores.json.bak")), text, "backup identico")
	var best: Array[PlayResult] = s.best_scores("res://m.osu")
	assert_eq(best[0].score, 800000)
	_same_events(s.events_for(best[0]), b.hit_events, "eventi migrati")
	# al riavvio niente doppia migrazione
	var s2 := ScoreStorage.new(_root)
	assert_eq(s2.count(), 2)
	assert_eq(s2.last_load_status, "ok")


func test_migrazione_si_aggiunge_all_indice() -> void:
	var s := ScoreStorage.new(_root)
	s.save(_result("res://n.osu", 100, 5, 10))
	_write_legacy([_result("res://n.osu", 200, 5, 1), _result("res://n.osu", 300, 5, 2)])
	var s2 := ScoreStorage.new(_root)
	assert_eq(s2.count(), 3, "1 già salvata + 2 migrate")
	assert_eq(s2.last_load_status, "migrated")
	# un altro scores.json comparso dopo: backup con nome nuovo, il primo .bak resta
	_write_legacy([_result("res://n.osu", 400, 5, 3)])
	var s3 := ScoreStorage.new(_root)
	assert_eq(s3.count(), 4)
	assert_true(FileAccess.file_exists(_root.path_join("scores.json.bak")))
	var baks: int = 0
	for f in DirAccess.get_files_at(_root):
		if f.ends_with(".bak"):
			baks += 1
	assert_eq(baks, 2, "nessun backup sovrascritto")


func test_vecchio_file_rotto() -> void:
	var f := FileAccess.open(_root.path_join("scores.json"), FileAccess.WRITE)
	f.store_string("[{ non è json")
	f.close()
	var s := ScoreStorage.new(_root)
	assert_eq(s.count(), 0)
	assert_eq(s.last_load_status, "legacy_corrupt")
	assert_true(FileAccess.file_exists(_root.path_join("scores.json.bak")), "conservato, non cancellato")
	assert_true(s.save(_result("res://z.osu", 1, 3, 1)) != "", "si salva comunque")
	assert_eq(ScoreStorage.new(_root).count(), 1)


func test_indice_rotto_ricostruito_dai_replay() -> void:
	var s := ScoreStorage.new(_root)
	var a: PlayResult = _result("res://r.osu", 10, 12, 100)
	s.save(a)
	s.save(_result("res://r.osu", 20, 12, 101))
	# 1) indice illeggibile
	var f := FileAccess.open(s.index_path(), FileAccess.WRITE)
	f.store_string("{{{ spazzatura")
	f.close()
	var s2 := ScoreStorage.new(_root)
	assert_eq(s2.count(), 2, "ricostruito dai replay")
	assert_eq(s2.last_load_status, "rebuilt")
	assert_true(FileAccess.file_exists(s.index_path() + ".corrupt"), "copia dell'indice rotto")
	_same_events(s2.events_for(s2.best_scores("res://r.osu")[1]), a.hit_events, "eventi dopo la ricostruzione")
	# 2) una riga troncata (app chiusa a metà con un vecchio salvataggio non atomico)
	var text: String = FileAccess.get_file_as_string(s.index_path())
	f = FileAccess.open(s.index_path(), FileAccess.WRITE)
	f.store_string(text.substr(0, text.length() - 25))
	f.close()
	assert_eq(ScoreStorage.new(_root).count(), 2, "riga troncata: ricostruito")
	# 3) indice cancellato
	DirAccess.remove_absolute(s.index_path())
	var s4 := ScoreStorage.new(_root)
	assert_eq(s4.count(), 2)
	assert_eq(s4.last_load_status, "rebuilt")


func test_replay_rotto() -> void:
	var s := ScoreStorage.new(_root)
	var id: String = s.save(_result("res://q.osu", 10, 200, 100))
	var good: String = s.save(_result("res://q.osu", 5, 20, 101))
	var path: String = s.replay_path(id)
	# replay troncato
	var bytes: PackedByteArray = FileAccess.get_file_as_bytes(path)
	# Regressione: FileAccess.open_compressed non riconosce da solo un file troncato (metà file
	# restituiva eventi "plausibili" di un altro replay): ora c'è l'MD5 in coda al contenuto.
	var f: FileAccess
	# (gli ultimi 4 byte sono la firma finale del contenitore di Godot: tagliarli non tocca i dati)
	for cut in [bytes.size() - 5, bytes.size() * 3 / 4, bytes.size() / 2, 30, 5]:
		f = FileAccess.open(path, FileAccess.WRITE)
		f.store_buffer(bytes.slice(0, cut))
		f.close()
		assert_eq(s.load_events(id).size(), 0, "replay troncato a %d byte: nessun evento, nessun crash" % cut)
	# un byte cambiato a metà (corruzione silenziosa del disco)
	var flipped: PackedByteArray = bytes.duplicate()
	flipped[flipped.size() / 2] = flipped[flipped.size() / 2] ^ 0x5A
	f = FileAccess.open(path, FileAccess.WRITE)
	f.store_buffer(flipped)
	f.close()
	assert_eq(s.load_events(id).size(), 0, "byte corrotto: replay scartato")
	# replay spazzatura
	f = FileAccess.open(path, FileAccess.WRITE)
	f.store_string("ciao, non sono un replay")
	f.close()
	assert_eq(s.load_events(id).size(), 0)
	assert_eq(s.load_events("non_esiste").size(), 0)
	assert_eq(s.load_events(good).size(), 20, "gli altri replay restano leggibili")
	# la ricostruzione salta il replay rotto
	DirAccess.remove_absolute(s.index_path())
	assert_eq(ScoreStorage.new(_root).count(), 1)


func test_replay_formato() -> void:
	var path: String = _root.path_join("prova.r4k")
	var events: Array[HitEvent] = _result("res://f.osu", 1, 1500, 1).hit_events
	assert_true(ScoreStorage.write_replay(path, {"id": "prova"}, events))
	var data: Dictionary = ScoreStorage.read_replay(path)
	assert_eq(String(data["entry"]["id"]), "prova")
	var back: Array[HitEvent] = []
	back.assign(data["events"])
	_same_events(back, events, "replay")
	var size: int = FileAccess.get_file_as_bytes(path).size()
	print("    [bench] replay di 1500 eventi: %d byte compressi (%.1f byte/evento)" % [size, float(size) / 1500.0])
	assert_true(size < 1500 * 19, "compresso (%d byte)" % size)


func test_guest_clock_history_and_anonymous_rebuild() -> void:
	var profile := GuestProfile.new()
	assert_false(GuestProfile.valid_name("   "))
	assert_false(GuestProfile.valid_name("a\nb"))
	assert_false(profile.set_manual("2026-02-29 12:00", 0))
	assert_true(profile.set_manual("2024-02-29 23:59:59", 100))
	assert_eq(profile.display(101), "2024-03-01 00:00:00")
	profile.active = true
	profile.nickname = "Ada"
	var storage := ScoreStorage.new(_root)
	var r := _result("a.osu", 42, 5, 0)
	profile.stamp(r, 101)
	r.hit_events[3].set_meta("target_ms", 900.0)
	var first := storage.save(r)
	profile.nickname = "Luna"
	var second := _result("a.osu", 42, 7, 0)
	profile.stamp(second, 101)
	assert_true(storage.save(second) != first)
	assert_true(profile.set_manual("2020-01-01 00:00", 102))
	profile.active = false
	var anon := _result("a.osu", 42, 1, 123)
	profile.stamp(anon, 102)
	var id := storage.save(anon)
	var replay := ScoreStorage.read_replay(storage.replay_path(id))
	for key in ["timestamp", "guest_name", "guest_datetime"]:
		assert_false(replay.entry.has(key))
		assert_false(anon.to_dict().has(key))
		assert_false(storage.entries()[2].has(key))
	DirAccess.remove_absolute(storage.index_path())
	var fresh := ScoreStorage.new(_root)
	var scores := fresh.best_scores("a.osu")
	assert_eq(scores.size(), 3)
	assert_eq(scores[0].guest_name, "Ada")
	assert_eq(scores[1].guest_name, "Luna")
	assert_eq(scores[2].guest_name, "")
	assert_eq(fresh.events_for(scores[1]).size(), 7)
	assert_eq(fresh.events_for(scores[0])[3].get_meta("target_ms"), 900.0)
	assert_eq(fresh.count(), 3)


## Codex: un .osu sostituito da una mappa Tamburo allo stesso percorso mostrava i record 4K.
## Con la modalità richiesta restano solo i punteggi di quella modalità.
func test_record_filtrati_per_modalita() -> void:
	var s := ScoreStorage.new(_root)
	var mania: PlayResult = _result("res://songs/z/m.osu", 800000, 10, 2000)
	mania.mode = BeatmapData.Mode.MANIA
	var taiko: PlayResult = _result("res://songs/z/m.osu", 600000, 10, 2001)
	taiko.mode = BeatmapData.Mode.TAIKO
	s.save(mania)
	s.save(taiko)
	assert_eq(s.best_scores("res://songs/z/m.osu").size(), 2, "senza modalità: tutti")
	var only_taiko: Array[PlayResult] = s.best_scores("res://songs/z/m.osu", 10, BeatmapData.Mode.TAIKO)
	assert_eq(only_taiko.size(), 1)
	assert_eq(only_taiko[0].score, 600000)
	assert_eq(s.best_scores("res://songs/z/m.osu", 10, BeatmapData.Mode.MANIA)[0].score, 800000)
