## Coda di sessione. Le schermate leggono solo lo stato sul thread principale.
extends Node

signal changed
signal finished

const MARKER := "user://import-in-progress"
const LIMIT := 200
var busy := false
var stopping := false
var maps := 0
var skins := 0
var errors := 0
var failed := PackedStringArray()
var events := PackedStringArray()
var summary := "In attesa di file"
var detail := ""
var fraction := 0.0
var unknown := false
var _queue := PackedStringArray()
var _index := 0
var _skin: SkinJob
var _task := -1
var _result := {}
var _lock := Mutex.new()
var _report := []
var _phase := ""
var _done := 0
var _total := 0
var _entry := ""
var _bytes := 0
var _started := 0
var _last := 0
var _next_update := 0
var _scan := false
var _needs_scan := false
var _roots := {}
var _seen := {}
var _folders := PackedStringArray()
const Thumbnail := preload("res://src/ui/logic/cover_job.gd")
var _warm_paths: Array = []
var _warm_job: Thumbnail
## Lotti di set .osu in coda: nome mostrato -> voci di OsuFolderImporter.find_sets.
var _batches := {}
## Voci dei set falliti: "Riprova errori" ritrova così la stessa destinazione.
var _failed_sets := {}
const OSU_BATCH := "Mappe .osu"
const MAX_ERROR_LINES := 20


func _ready() -> void:
	set_process(false)
	Library.scan_progress.connect(_scan_progress)
	Library.scan_finished.connect(_scan_finished)
	Library.cache_started.connect(_saving)
	Library.cache_failed.connect(_cache_failed)
	Library.import_warning.connect(_log)
	Library.new_artwork.connect(_remember_art)

	if FileAccess.file_exists(MARKER):
		summary = "Importazione interrotta. Verifica la libreria prima di riprovare."
		_log(summary)


func _cache_failed() -> void:
	if _scan:
		errors += 1
		_log("Cache non salvata. Libreria disponibile in memoria.")


func _exit_tree() -> void:
	if _warm_job != null:
		_warm_job.collect()
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)


func _log(message: String) -> void:
	if events.size() == LIMIT:
		events.remove_at(0)
	events.append(message)


func submit(paths: PackedStringArray, root: String = SkinLoader.SKINS_ROOT) -> void:
	if paths.is_empty() or stopping:
		return
	if not busy:
		_reset()
	_enqueue(paths, root)


func _reset() -> void:
	_queue.clear()
	_roots.clear()
	_seen.clear()
	_batches.clear()
	_failed_sets.clear()
	_index = 0
	failed.clear()
	maps = 0
	skins = 0
	errors = 0


func _enqueue(paths: PackedStringArray, root: String) -> void:
	for path in paths:
		if path.is_empty() or _seen.has(path):
			continue
		_seen[path] = true
		_roots[path] = root
		_queue.append(path)
	if busy or _queue.is_empty():
		return
	busy = true
	summary = "Avvio importazione"
	detail = ""
	unknown = true
	fraction = 0.0
	_phase = ""
	_started = Time.get_ticks_msec()
	_last = _started
	_next_update = 0
	var marker := FileAccess.open(MARKER, FileAccess.WRITE)
	if marker != null:
		marker.store_line("Importazione in corso")
		marker.close()
	set_process(true)
	_advance()
	changed.emit()


## Accoda set .osu già estratti (voci di OsuFolderImporter.find_sets) come un solo lavoro: con
## migliaia di elementi separati la coda ne farebbe uno per fotogramma e riempirebbe il registro.
func submit_osu_sets(entries: Array[Dictionary]) -> void:
	if entries.is_empty() or stopping:
		return
	if not busy:
		_reset()
	var label := OSU_BATCH
	var n := 2
	while _seen.has(label):
		label = "%s (%d)" % [OSU_BATCH, n]
		n += 1
	_batches[label] = entries.duplicate()
	_enqueue(PackedStringArray([label]), SkinLoader.SKINS_ROOT)


func cancel() -> void:
	if not busy or _scan:
		return
	stopping = true
	_log("Arresto richiesto dopo il file corrente")
	_next_update = 0


func retry() -> void:
	if busy:
		return
	var sets: Array[Dictionary] = []
	var files := PackedStringArray()
	for path in failed:
		if _failed_sets.has(path):
			sets.append(_failed_sets[path])
		else:
			files.append(path)
	submit_osu_sets(sets)
	submit(files)


func _advance() -> void:
	if _index >= _queue.size() or stopping:
		if _needs_scan:
			_scan = true
			_entry = ""
			_bytes = 0
			_needs_scan = false
			Library.clear_loaded()
			_progress("Indice libreria", 0, 0)
			_log("Aggiornamento della libreria")
			Library.scan_after_import(_folders)
			_folders = PackedStringArray()
		else:
			_finish()
		return
	var path := _queue[_index]
	_entry = ""
	_bytes = 0
	_progress("Verifica archivio", 0, 0)
	_last = Time.get_ticks_msec()
	_log("File %d · %s" % [_index + 1, path.get_file()])
	if path.get_extension().to_lower() == "osk":
		_skin = SkinLoader.import_osk_async(path, _roots[path])
		_skin.progress.connect(_skin_progress)
		_skin.completed.connect(_skin_finished)
	else:
		_task = WorkerThreadPool.add_task(_extract.bind(path, _batches.get(path, [])), false, "Importazione mappe")


func _extract(path: String, batch: Array) -> void:
	if not batch.is_empty():
		_result = _copy_sets(batch)
	elif DirAccess.dir_exists_absolute(path):
		_result = _import_folder(path)
	elif path.get_extension().to_lower() == "osz":
		var folder := OszImporter.import_osz(path, "user://songs", _sample)
		var files := PackedStringArray()
		if not folder.is_empty():
			preload("res://src/runtime/beatmap_library.gd").collect_osu_files(folder, files)
		_result = {"ok": not files.is_empty(), "count": files.size(), "error": OszImporter.last_error}
	else:
		_result = PackImporter.import_path(path, PackImporter.SONGS_ROOT, Callable(), _sample, true)


func _should_stop() -> bool:
	return stopping


## Cartella trascinata: set .osu, pack .sm/.ssc o entrambi.
func _import_folder(path: String) -> Dictionary:
	var has := {"osu": false, "sm": false}
	_find_kinds(path, has, 0)
	if not has["osu"] and not has["sm"]:
		return {"ok": false, "error": "La cartella non contiene mappe .osu né pack .sm o .ssc"}
	var result := {}
	if has["sm"]:
		result = PackImporter.import_path(path, PackImporter.SONGS_ROOT, Callable(), _sample, true)
	if has["osu"] and not stopping:
		var sets := OsuFolderImporter.find_sets(path, OsuFolderImporter.SONGS_ROOT, _sample, _should_stop)
		var maps_result := {"ok": false, "error": "Nessuna mappa 4K nella cartella"}
		if not sets.is_empty() or stopping:
			maps_result = _copy_sets(sets)
		if result.is_empty() or not result["ok"]:
			return maps_result
		if maps_result["ok"]:
			result["count"] = int(maps_result["count"]) + (result["songs"] as PackedStringArray).size()
			result["songs"] = (result["songs"] as PackedStringArray) + (maps_result["songs"] as PackedStringArray)
			result["warnings"] = (result["warnings"] as PackedStringArray) + (maps_result["warnings"] as PackedStringArray)
			result["failed_sets"] = maps_result["failed_sets"]
	return result


## Si ferma appena trova entrambi i formati.
func _find_kinds(dir: String, has: Dictionary, depth: int) -> void:
	for f in DirAccess.get_files_at(dir):
		match f.get_extension().to_lower():
			"osu": has["osu"] = true
			"sm", "ssc": has["sm"] = true
	if depth >= OsuFolderImporter.MAX_DEPTH:
		return
	for d in DirAccess.get_directories_at(dir):
		if has["osu"] and has["sm"]:
			return
		_find_kinds(dir.path_join(d), has, depth + 1)


## Copia i set uno alla volta. L'arresto vale tra un set e il successivo.
func _copy_sets(entries: Array) -> Dictionary:
	var out := {"ok": true, "count": 0, "songs": PackedStringArray(), "warnings": PackedStringArray(), "failed_sets": []}
	var bytes := 0
	for i in entries.size():
		if stopping:
			break
		var entry: Dictionary = entries[i]
		var fresh := OsuFolderImporter.reread(entry)
		var one := {"ok": false, "error": "Il set non c'è più", "bytes": 0}
		if not fresh.is_empty():
			one = OsuFolderImporter.import_set(fresh)
		bytes += int(one["bytes"])
		if one["ok"]:
			out["count"] += int(one["count"])
			out["songs"].append(one["folder"])
			out["warnings"].append_array(one["warnings"])
		else:
			out["failed_sets"].append([entry, one["error"]])
		_sample("Copia delle mappe", i + 1, entries.size(), entry["name"], bytes)
	return out


# Ultimo campione soltanto. Nessuna chiamata differita per singolo file.
func _sample(phase: String, n: int, total: int, entry: String, bytes: int) -> void:
	_lock.lock()
	_report = [phase, n, total, entry, bytes]
	_lock.unlock()


func _read_report() -> void:
	_lock.lock()
	var sample := _report
	_report = []
	_lock.unlock()
	if not sample.is_empty():
		_entry = sample[3]
		_bytes = sample[4]
		_progress(sample[0], sample[1], sample[2])


func _progress(phase: String, n: int, total: int) -> void:
	if _phase != phase:
		var line: String = ImportProgress.log_line(phase)
		if not line.is_empty():
			_log(line)
	if _phase != phase or _done != n or _total != total:
		_last = Time.get_ticks_msec()
	_phase = phase
	_done = n
	_total = total


func _skin_progress(n: int, total: int, phase: String) -> void:
	_progress(phase, n, total)


func _skin_finished(title: String, ok: bool) -> void:
	if ok:
		skins += 1
		_log("✓ Skin " + title)
		# Skin in uso appena sostituita: la copia in memoria ha le texture vecchie. La prossima
		# schermata che ne ha bisogno la ricarica (dalla cache appena preparata).
		if title == Settings.skin_name:
			Game.skin = null
	else:
		_error(_skin.error)
	_skin = null
	_index += 1
	_advance.call_deferred()


func _error(message: String) -> void:
	errors += 1
	failed.append(_queue[_index])
	_log("✗ " + _queue[_index].get_file() + " · " + message)


func _log_failed_sets(items: Array) -> void:
	for i in items.size():
		var entry: Dictionary = items[i][0]
		errors += 1
		failed.append(entry["source"])
		_failed_sets[entry["source"]] = entry
		if i < MAX_ERROR_LINES:
			_log("✗ %s · %s" % [entry["name"], items[i][1]])
	if items.size() > MAX_ERROR_LINES:
		_log("Altri %d errori" % (items.size() - MAX_ERROR_LINES))


func _collect() -> void:
	WorkerThreadPool.wait_for_task_completion(_task)
	_task = -1
	_read_report()
	if _result.get("ok", false):
		var songs: PackedStringArray = _result.get("songs", PackedStringArray())
		var count := int(_result.get("count", songs.size()))
		maps += count
		_folders.append_array(songs)
		_needs_scan = _needs_scan or count > 0 or not songs.is_empty()
		_log_failed_sets(_result.get("failed_sets", []))
		_log("✓ %s · %d brani/mappe · %s" % [_queue[_index].get_file(), count, String.humanize_size(_bytes)])
		var warnings: PackedStringArray = _result.get("warnings", PackedStringArray())
		for i in mini(5, warnings.size()):
			_log("! " + warnings[i])
		if warnings.size() > 5:
			_log("Altri %d avvisi" % (warnings.size() - 5))
	else:
		_error(str(_result.get("error", "File non valido")))
	_result = {}
	_index += 1
	_advance()


func _scan_progress(n: int, total: int) -> void:
	if _scan:
		_progress("Indicizzazione", n, total)


func _saving() -> void:
	if _scan:
		_progress("Salvataggio cache", 0, 0)


func _scan_finished(count: int) -> void:
	if not _scan or Library.has_pending_scan():
		return
	_scan = false
	_log("✓ Libreria aggiornata · %d chart" % count)
	_advance.call_deferred()


func _remember_art(paths: Array) -> void:
	if _scan:
		_warm_paths = paths
		_warm_paths.reverse()


func _warm_next() -> void:
	if _warm_job != null:
		if not _warm_job.is_done():
			return
		_warm_job.collect()
		_warm_job = null
	var scene := get_tree().current_scene
	if scene == null or scene.scene_file_path not in [Router.HUB, Router.IMPORT]:
		_warm_paths.clear()
	if _warm_paths.is_empty():
		set_process(false)
		return
	_warm_job = Thumbnail.new(_warm_paths.pop_back(), 256)
	_warm_job.start()


func _process(_delta: float) -> void:
	if not busy:
		_warm_next()
		return
	if _task >= 0 and WorkerThreadPool.is_task_completed(_task):
		_collect()
	var now := Time.get_ticks_msec()
	if not busy or now < _next_update:
		return
	_next_update = now + 200
	_read_report()
	var n := _queue.size()
	var phase := ImportProgress.phase_label(_phase)
	summary = phase if _scan else "%d/%d · %s · %s" % [mini(_index + 1, n), n, phase, _queue[_index].get_file().left(40) if _index < n else ""]
	if stopping:
		summary = "Arresto richiesto · " + phase
	var counts := "%d/%d" % [_done, _total] if _total > 0 else "…"
	detail = "%s · %ds · ultimo progresso %ds fa" % [counts if _scan else counts + " · " + String.humanize_size(_bytes), (now - _started)/1000, (now - _last)/1000]
	if not _scan and not _entry.is_empty():
		detail += "\n" + _entry.get_file().left(50)
	unknown = _total <= 0
	var part := float(_done) / maxi(1, _total)
	if _skin != null:
		part = ImportProgress.skin_fraction(_phase, _done, _total)
	elif _phase == "Lettura chart":
		part = 0.8 + part * 0.2
	else:
		part *= 0.8
	fraction = 0.9 + 0.09 * float(_done) / maxi(1, _total) if _scan else ImportProgress.overall(_index, n, part) * 0.9
	changed.emit()


func _finish() -> void:
	busy = false
	set_process(_warm_job != null or not _warm_paths.is_empty())
	var status := "Interrotta" if stopping else ("Completata con errori" if errors else "Completata")
	summary = "%s · %d brani/mappe · %d skin · %d errori" % [status, maps, skins, errors]
	_log(summary + " · %.1f s" % ((Time.get_ticks_msec() - _started) / 1000.0))
	stopping = false
	if FileAccess.file_exists(MARKER):
		DirAccess.remove_absolute(MARKER)
	changed.emit()
	finished.emit()
