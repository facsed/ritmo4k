## Libreria brani (autoload "Library"). Interfaccia CONGELATA, proprietario: Agent A.
##
## - scan_async(): scansione in background con WorkerThreadPool. Per ogni .osu si riusa la voce della
##   cache se il file non è cambiato (modified_time), altrimenti si legge la mappa (parsing completo:
##   servono gli oggetti per statistiche e densità) e si crea una BeatmapInfo.
## - I segnali vengono emessi SEMPRE sul thread principale (call_deferred).
## - Cache su disco: user://library_cache.json ({"version", "entries": [BeatmapInfo.to_dict()]}).
##   Cambiare CACHE_VERSION invalida tutte le voci (es. se cambia il calcolo della densità).
## - load_full(): BeatmapData completa con cache LRU delle ultime LRU_SIZE mappe.
## - import_osz(): estrae in user://songs e aggiunge le mappe nuove.
extends Node

signal scan_started
signal scan_progress(done: int, total: int)
signal scan_finished(count: int)
signal library_changed

## Cartelle in cui cercare i .osu (ogni mappa nella sua sottocartella).
const SONG_ROOTS: Array[String] = ["res://songs", "user://songs"]
const CACHE_PATH := "user://library_cache.json"
const CACHE_VERSION := 2
const LRU_SIZE := 15

## Percorso della cache (modificabile nei test).
var cache_path: String = CACHE_PATH
## Cartelle scansionate (modificabile nei test).
var song_roots: Array[String] = SONG_ROOTS.duplicate()

var _infos: Array[BeatmapInfo] = []
var _scanning: bool = false
var _task_id: int = -1
## Cache su disco caricata: osu_path -> BeatmapInfo.
var _cache: Dictionary = {}
## LRU delle mappe complete: osu_path -> BeatmapData; _lru_order dal meno al più recente.
var _lru: Dictionary = {}
var _lru_order: PackedStringArray = []
var _lru_mutex := Mutex.new()


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute("user://songs")
	# La cache da disco rende subito disponibile la lista (la scansione poi la aggiorna).
	_cache = load_cache_file(cache_path)
	_infos.clear()
	for p in _cache:
		_infos.append(_cache[p])
	_sort_infos(_infos)


func is_scanning() -> bool:
	return _scanning


## Tutte le mappe conosciute (4K e Tamburo).
func get_all() -> Array[BeatmapInfo]:
	return _infos


## Voce della libreria per un percorso .osu (null se non c'è).
func find_by_path(path: String) -> BeatmapInfo:
	for info in _infos:
		if info.osu_path == path:
			return info
	return null


## Avvia la scansione in background. Emette scan_started, scan_progress, scan_finished e library_changed.
func scan_async() -> void:
	if _scanning:
		return
	_scanning = true
	scan_started.emit()
	var roots: Array[String] = song_roots.duplicate()
	var cache_copy: Dictionary = _cache.duplicate()
	_task_id = WorkerThreadPool.add_task(_scan_worker.bind(roots, cache_copy), false, "Scansione libreria")


## Scansione sincrona (stesso lavoro di scan_async, sul thread chiamante). Per strumenti e test.
func scan_now() -> int:
	if _scanning:
		return _infos.size()
	_scanning = true
	scan_started.emit()
	var result: Array[BeatmapInfo] = scan_folders(song_roots, _cache, func(done: int, total: int) -> void:
		scan_progress.emit(done, total))
	_finish_scan(result)
	return _infos.size()


## Mappa completa per una voce della libreria (cache LRU delle ultime 15).
func load_full(info: BeatmapInfo) -> BeatmapData:
	if info == null:
		return null
	var path: String = info.osu_path
	_lru_mutex.lock()
	var cached: BeatmapData = _lru.get(path) as BeatmapData
	_lru_mutex.unlock()
	if cached != null:
		_touch_lru(path, cached)
		return cached
	var b: BeatmapData = OsuParser.parse_file(path)
	if b != null:
		_touch_lru(path, b)
	return b


## Svuota la cache LRU (es. dopo una modifica del file).
func clear_loaded() -> void:
	_lru_mutex.lock()
	_lru.clear()
	_lru_order.clear()
	_lru_mutex.unlock()


## Quante mappe complete sono in memoria (per i test della LRU).
func loaded_count() -> int:
	return _lru.size()


## Importa un .osz e aggiorna la libreria. Restituisce il numero di mappe aggiunte.
func import_osz(path: String) -> int:
	var folder: String = OszImporter.import_osz(path)
	if folder == "":
		return 0
	var files: PackedStringArray = []
	collect_osu_files(folder, files)
	var added: int = 0
	for f in files:
		var info: BeatmapInfo = build_info(f)
		if info == null:
			continue
		var old: BeatmapInfo = find_by_path(f)
		if old != null:
			_infos.erase(old)
		_infos.append(info)
		_cache[f] = info
		added += 1
	if added > 0:
		_sort_infos(_infos)
		save_cache_file(cache_path, _infos)
		library_changed.emit()
	return added


# ------------------------------------------------------------------ statiche (thread-safe)

## Crea la voce di libreria leggendo la mappa (parsing completo: servono oggetti e densità).
## Non tocca stato condiviso: si può chiamare da un thread secondario.
static func build_info(osu_path: String) -> BeatmapInfo:
	var report: Dictionary = {}
	var b: BeatmapData = OsuParser.parse_file_report(osu_path, false, report)
	if b == null:
		return null
	var info := BeatmapInfo.new()
	info.osu_path = osu_path
	info.folder_path = b.folder_path
	info.modified_time = FileAccess.get_modified_time(osu_path)
	info.mode = b.mode
	info.key_count = b.key_count() if b.mode == BeatmapData.Mode.MANIA else 0
	for k in ["title", "title_unicode", "artist", "artist_unicode", "creator", "version", "tags", "beatmap_id", "beatmap_set_id"]:
		info.set(k, b.get(k))
	info.audio_path = b.audio_path()
	info.background_path = b.background_path()
	info.preview_time_ms = b.preview_time_ms
	info.overall_difficulty = b.overall_difficulty
	info.hp_drain = b.hp_drain
	info.duration_ms = b.duration_ms()
	info.first_object_ms = b.first_object_time_ms()
	info.bpm_dominant = b.dominant_bpm()
	info.bpm_min = 1e9
	info.bpm_max = 0.0
	for tp in b.timing_points:
		if tp.uninherited:
			info.bpm_min = minf(info.bpm_min, tp.bpm())
			info.bpm_max = maxf(info.bpm_max, tp.bpm())
	if info.bpm_max == 0.0:
		info.bpm_min = info.bpm_dominant
		info.bpm_max = info.bpm_dominant
	info.object_count = b.hit_objects.size()
	info.hold_count = b.count_kind(HitObjectData.Kind.HOLD) + b.count_kind(HitObjectData.Kind.DRUMROLL) + b.count_kind(HitObjectData.Kind.SWELL)
	info.density = ChartDensityCalculator.compute(b)
	return info


## Scansiona le cartelle: riusa le voci di cache non cambiate, legge le altre.
## progress(done, total) viene chiamato dopo ogni file (sul thread chiamante).
static func scan_folders(roots: Array[String], cache: Dictionary, progress: Callable = Callable()) -> Array[BeatmapInfo]:
	var files: PackedStringArray = []
	for root in roots:
		collect_osu_files(root, files)
	var result: Array[BeatmapInfo] = []
	for i in files.size():
		var path: String = files[i]
		var mtime: int = FileAccess.get_modified_time(path)
		var info: BeatmapInfo = cache.get(path) as BeatmapInfo
		if info == null or info.modified_time != mtime:
			info = build_info(path)
		if info != null:
			result.append(info)
		if progress.is_valid():
			progress.call(i + 1, files.size())
	_sort_infos(result)
	return result


## Tutti i .osu sotto dir (ricorsivo).
static func collect_osu_files(dir: String, out: PackedStringArray) -> void:
	if not DirAccess.dir_exists_absolute(dir):
		return
	for f in DirAccess.get_files_at(dir):
		if f.get_extension().to_lower() == "osu":
			out.append(dir.path_join(f))
	for d in DirAccess.get_directories_at(dir):
		collect_osu_files(dir.path_join(d), out)


## Scrive la cache JSON. Restituisce true se riuscito.
static func save_cache_file(path: String, infos: Array[BeatmapInfo]) -> bool:
	var entries: Array = []
	for info in infos:
		entries.append(info.to_dict())
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify({"version": CACHE_VERSION, "entries": entries}))
	f.close()
	return true


## Legge la cache JSON: osu_path -> BeatmapInfo. Vuota se manca, è rotta o di un'altra versione.
static func load_cache_file(path: String) -> Dictionary:
	var out: Dictionary = {}
	if not FileAccess.file_exists(path):
		return out
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not parsed is Dictionary or int(parsed.get("version", -1)) != CACHE_VERSION:
		return out
	for d in parsed.get("entries", []):
		if d is Dictionary:
			var info: BeatmapInfo = BeatmapInfo.from_dict(d)
			if info.osu_path != "":
				out[info.osu_path] = info
	return out


## Ordine stabile della lista: artista, titolo, poi difficoltà (numero di oggetti).
static func _sort_infos(list: Array[BeatmapInfo]) -> void:
	list.sort_custom(func(a: BeatmapInfo, b: BeatmapInfo) -> bool:
		var ka: String = (a.display_artist() + "\u0001" + a.display_title()).to_lower()
		var kb: String = (b.display_artist() + "\u0001" + b.display_title()).to_lower()
		if ka != kb:
			return ka < kb
		if a.object_count != b.object_count:
			return a.object_count < b.object_count
		return a.osu_path < b.osu_path)


# ------------------------------------------------------------------ interni

## Gira su un thread del WorkerThreadPool: nessun segnale qui, solo call_deferred.
func _scan_worker(roots: Array[String], cache: Dictionary) -> void:
	var result: Array[BeatmapInfo] = scan_folders(roots, cache, func(done: int, total: int) -> void:
		call_deferred("_emit_progress", done, total))
	call_deferred("_finish_scan_from_thread", result)


func _emit_progress(done: int, total: int) -> void:
	scan_progress.emit(done, total)


func _finish_scan_from_thread(result: Array[BeatmapInfo]) -> void:
	if _task_id >= 0:
		WorkerThreadPool.wait_for_task_completion(_task_id)
		_task_id = -1
	_finish_scan(result)


func _finish_scan(result: Array[BeatmapInfo]) -> void:
	_infos = result
	_cache.clear()
	for info in _infos:
		_cache[info.osu_path] = info
	save_cache_file(cache_path, _infos)
	_scanning = false
	scan_finished.emit(_infos.size())
	library_changed.emit()


func _touch_lru(path: String, b: BeatmapData) -> void:
	_lru_mutex.lock()
	_lru[path] = b
	var i: int = _lru_order.find(path)
	if i >= 0:
		_lru_order.remove_at(i)
	_lru_order.append(path)
	while _lru_order.size() > LRU_SIZE:
		_lru.erase(_lru_order[0])
		_lru_order.remove_at(0)
	_lru_mutex.unlock()


func _exit_tree() -> void:
	# non lasciare un task appeso alla chiusura
	if _task_id >= 0:
		WorkerThreadPool.wait_for_task_completion(_task_id)
		_task_id = -1
