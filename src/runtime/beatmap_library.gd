## Libreria brani (autoload "Library"). Interfaccia CONGELATA, proprietario: Agent A.
## Versione base dell'Orchestrator: scansione SINCRONA senza cache.
## Agent A: scansione in background con WorkerThreadPool (solo intestazioni + statistiche
## leggere + densità), cache in user://library_cache.json invalidata da modified_time,
## parsing completo solo alla selezione, cache LRU delle ultime 15 BeatmapData.
extends Node

signal scan_started
signal scan_progress(done: int, total: int)
signal scan_finished(count: int)
signal library_changed

## Cartelle in cui cercare i .osu (ogni mappa nella sua sottocartella).
const SONG_ROOTS: Array[String] = ["res://songs", "user://songs"]
const CACHE_PATH := "user://library_cache.json"

var _infos: Array[BeatmapInfo] = []
var _scanning: bool = false


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute("user://songs")


func is_scanning() -> bool:
	return _scanning


## Tutte le mappe conosciute (4K e Tamburo).
func get_all() -> Array[BeatmapInfo]:
	return _infos


## Avvia la scansione. Emette scan_finished alla fine.
func scan_async() -> void:
	if _scanning:
		return
	_scanning = true
	scan_started.emit()
	var files: PackedStringArray = []
	for root in SONG_ROOTS:
		_collect(root, files)
	_infos.clear()
	for i in files.size():
		var info: BeatmapInfo = build_info(files[i])
		if info != null:
			_infos.append(info)
		scan_progress.emit(i + 1, files.size())
	_scanning = false
	scan_finished.emit(_infos.size())
	library_changed.emit()


## Mappa completa per una voce della libreria.
func load_full(info: BeatmapInfo) -> BeatmapData:
	return OsuParser.parse_file(info.osu_path)


## Importa un .osz e aggiorna la libreria. Restituisce il numero di mappe aggiunte.
func import_osz(path: String) -> int:
	var folder: String = OszImporter.import_osz(path)
	if folder == "":
		return 0
	var files: PackedStringArray = []
	_collect(folder, files)
	var added: int = 0
	for f in files:
		var info: BeatmapInfo = build_info(f)
		if info != null:
			_infos.append(info)
			added += 1
	library_changed.emit()
	return added


## Crea la voce di libreria leggendo la mappa (versione base: parsing completo).
static func build_info(osu_path: String) -> BeatmapInfo:
	var b: BeatmapData = OsuParser.parse_file(osu_path)
	if b == null:
		return null
	var info := BeatmapInfo.new()
	info.osu_path = osu_path
	info.folder_path = b.folder_path
	info.modified_time = FileAccess.get_modified_time(osu_path)
	info.mode = b.mode
	info.key_count = b.key_count()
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
	info.hold_count = b.count_kind(HitObjectData.Kind.HOLD)
	info.density = ChartDensityCalculator.compute(b)
	return info


func _collect(dir: String, out: PackedStringArray) -> void:
	if not DirAccess.dir_exists_absolute(dir):
		return
	for f in DirAccess.get_files_at(dir):
		if f.get_extension().to_lower() == "osu":
			out.append(dir.path_join(f))
	for d in DirAccess.get_directories_at(dir):
		_collect(dir.path_join(d), out)
