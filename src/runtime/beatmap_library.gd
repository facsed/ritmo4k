## Libreria brani (autoload "Library"). Interfaccia CONGELATA, proprietario: Agent A.
##
## - All'avvio (_ready) la lista arriva subito dalla cache su disco: è questo l'"avvio a caldo".
## - scan_async(): verifica in background (WorkerThreadPool) e scansione INCREMENTALE:
##   * cartelle: per ogni cartella si ricorda la data di modifica e il suo contenuto (file .osu e
##     sottocartelle). Se la data non è cambiata non la si rilegge (aggiungere, togliere o rinominare
##     un file cambia la data della cartella; modificare il contenuto di un file no, per quello c'è
##     il controllo sui file qui sotto);
##   * file: una voce della cache si riusa se percorso, modified_time e dimensione sono uguali,
##     altrimenti la mappa si rilegge (parsing completo: servono gli oggetti per statistiche e densità).
## - I segnali vengono emessi SEMPRE sul thread principale (call_deferred).
## - Cache su disco: user://library_cache.bin (binaria, vedi save_cache_file). Se manca si legge la
##   vecchia user://library_cache.json (formato v0.2), così l'aggiornamento non riscansiona tutto.
##   Cambiare CACHE_VERSION invalida tutte le voci (es. se cambia il calcolo della densità).
## - load_full(): BeatmapData completa con cache LRU delle ultime LRU_SIZE mappe.
## - import_osz(): estrae in user://songs e aggiunge le mappe nuove.
## - search(): ricerca con la FuzzySearch di Godot 4.8 (tollera refusi).
##
## Misure (500 mappe da 1.200 note, tests/unit/perf/test_perf_library.gd): parsing completo
## ~8 ms a mappa, solo intestazioni ~1,2 ms, build_info (parsing + densità + statistiche) ~14 ms.
## Le sole intestazioni NON bastano per una BeatmapInfo (numero di oggetti, durata e densità
## vengono dagli oggetti): per questo la densità resta nella cache e si calcola nel thread di
## scansione solo per le mappe nuove o cambiate.
extends Node

signal scan_started
signal scan_progress(done: int, total: int)
signal scan_finished(count: int)
signal cache_started
signal cache_failed
signal import_warning(message: String)
signal new_artwork(paths: Array)
var _import_dirs := PackedStringArray()
signal library_changed
## Import di un pack StepMania (import_pack_async): avanzamento (file copiati, totale) e fine.
signal pack_import_progress(done: int, total: int)
signal pack_import_finished(result: Dictionary)

## Cartelle in cui cercare i .osu (ogni mappa nella sua sottocartella).
const SONG_ROOTS: Array[String] = ["res://songs", "user://songs"]
const CACHE_PATH := "user://library_cache.bin"
## Cache della versione 0.2 (JSON): letta solo se manca quella binaria.
const LEGACY_CACHE_PATH := "user://library_cache.json"
const CACHE_VERSION := 4
## Firma iniziale del file di cache binario.
const CACHE_MAGIC := "R4KL"
const LRU_SIZE := 15
## Estensioni indicizzate dalla scansione. Un .sm/.ssc contiene più chart: ognuno è una voce con
## percorso "file.ssc#n" (vedi SmParser).
const INDEXED_EXTENSIONS: PackedStringArray = ["osu", "sm", "ssc"]
## Meta di BeatmapInfo con la dimensione del file .osu (il modello è congelato: niente campo nuovo).
const SIZE_META := &"file_size"

## Percorso della cache (modificabile nei test).
var cache_path: String = CACHE_PATH
## Cartelle scansionate (modificabile nei test).
var song_roots: Array[String] = SONG_ROOTS.duplicate()

var _infos: Array[BeatmapInfo] = []
var _scanning: bool = false
## true dopo la prima scansione completa di questa sessione (vedi verify_once).
var _verified: bool = false
var _task_id: int = -1
## Task dell'import di un pack in corso (-1 = nessuno) e scansione da rifare appena finisce quella attuale.
var _pack_task: int = -1
var _rescan_pending: bool = false
## Cache su disco caricata: osu_path -> BeatmapInfo.
var _cache: Dictionary = {}
## Contenuto delle cartelle già viste: percorso -> [mtime: int, file .osu: PackedStringArray, sottocartelle: PackedStringArray].
var _dirs: Dictionary = {}
## Testi di ricerca di _infos (ricostruiti solo quando la lista cambia).
var _search_targets: PackedStringArray = PackedStringArray()
var _search_dirty: bool = true
## LRU delle mappe complete: osu_path -> BeatmapData; _lru_order dal meno al più recente.
var _lru: Dictionary = {}
var _lru_order: PackedStringArray = []
var _lru_mutex := Mutex.new()
## Tempo (ms) dell'ultima lettura della cache all'avvio (per l'overlay prestazioni e i test).
var last_cache_load_ms: float = 0.0


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute("user://songs")
	# La cache da disco rende subito disponibile la lista (la scansione poi la aggiorna).
	var t0: int = Time.get_ticks_usec()
	var data: Dictionary = read_cache(cache_path)
	if data.is_empty() and cache_path == CACHE_PATH:
		data = read_cache(LEGACY_CACHE_PATH)
	_cache = data.get("infos", {})
	_dirs = data.get("dirs", {})
	_infos.clear()
	for p in _cache:
		_infos.append(_cache[p])
	_sort_infos(_infos)
	_search_dirty = true
	last_cache_load_ms = (Time.get_ticks_usec() - t0) / 1000.0
	# Il parser .sm sta nel core (niente autoload): gli passiamo le impostazioni con una Callable.
	# (si cerca l'autoload per nome invece di scriverlo nel codice: così lo script compila anche
	# nei test, dove gli autoload non esistono)
	var settings: Node = get_node_or_null("/root/Settings") if is_inside_tree() else null
	if settings != null:
		SmParser.settings_provider = func() -> Dictionary:
			return {"mines": bool(settings.get("mines_enabled")),
					"compensation_ms": float(settings.get("sm_offset_compensation_ms")),
					"pack_offsets": settings.get("pack_offsets_ms")}


func is_scanning() -> bool:
	return _scanning


## true se in questa sessione la lista viene ancora solo dalla cache su disco (nessuna scansione).
func needs_verification() -> bool:
	return not _verified


## Verifica la cache UNA volta per sessione con la scansione incrementale in background: toglie
## le mappe cancellate, aggiunge quelle copiate a mano e quelle nuove di un aggiornamento del
## gioco, e scrive la cache binaria (dopo la v0.2 si leggeva la vecchia JSON a ogni avvio).
## Prima la scansione partiva solo con la libreria vuota, ma con la cache all'avvio non lo è mai.
## Le schermate (Hub, Song Select) la chiamano all'apertura; dopo la prima volta non fa nulla.
func verify_once() -> void:
	if _verified or _scanning:
		return
	scan_async()


## Tutte le mappe conosciute (4K e Tamburo).
func get_all() -> Array[BeatmapInfo]:
	return _infos


## Voce della libreria per un percorso .osu (null se non c'è).
func find_by_path(path: String) -> BeatmapInfo:
	return _cache.get(path) as BeatmapInfo


## Ricerca sfocata su tutta la libreria (vedi search()); i testi di ricerca restano in memoria.
func search_all(query: String, keep_order: bool = true) -> Array[BeatmapInfo]:
	if _search_dirty:
		_search_targets = search_targets(_infos)
		_search_dirty = false
	return search(_infos, query, keep_order, _search_targets)


## Avvia la scansione in background. Emette scan_started, scan_progress, scan_finished e library_changed.
func has_pending_scan() -> bool:
	return _rescan_pending


func scan_after_import(folders := PackedStringArray()) -> void:
	_import_dirs.append_array(folders)
	_verified = false
	if _scanning:
		_rescan_pending = true
	else:
		scan_async()


func scan_async() -> void:
	if _scanning:
		return
	_scanning = true
	scan_started.emit()
	var roots: Array[String] = song_roots.duplicate()
	var cache_copy: Dictionary = _cache.duplicate()
	var dirs_copy: Dictionary = _dirs.duplicate()
	_task_id = WorkerThreadPool.add_task(_scan_worker.bind(roots, cache_copy, dirs_copy, cache_path, _import_dirs), false, "Scansione libreria")
	_import_dirs = PackedStringArray()


## Scansione sincrona (stesso lavoro di scan_async, sul thread chiamante). Per strumenti e test.
func scan_now() -> int:
	if _scanning:
		return _infos.size()
	_scanning = true
	scan_started.emit()
	var dirs: Dictionary = _dirs.duplicate()
	var result: Array[BeatmapInfo] = scan_folders(song_roots, _cache, func(done: int, total: int) -> void:
		scan_progress.emit(done, total), dirs)
	_finish_scan(result, dirs)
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
	# .sm/.ssc: parser dedicato (percorso "file.ssc#n"); il resto passa dal parser .osu
	var b: BeatmapData = SmParser.parse_file(path) if SmParser.is_sm_file(path) else OsuParser.parse_file(path)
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


## Importa un pack StepMania (.zip o cartella) su un thread e poi aggiorna la libreria con una
## scansione incrementale in background. Emette pack_import_progress durante la copia e
## pack_import_finished(result) alla fine (result: vedi PackImporter.import_path; ok=false con
## "error" in italiano se il formato non è supportato, es. .rar/.7z).
func import_pack_async(path: String) -> void:
	if _pack_task >= 0:
		return  # un import alla volta
	var progress: Callable = func(done: int, total: int) -> void:
		call_deferred("_emit_pack_progress", done, total)
	_pack_task = PackImporter.import_async(path, "user://songs", _on_pack_imported, progress)


func _emit_pack_progress(done: int, total: int) -> void:
	pack_import_progress.emit(done, total)


func _on_pack_imported(result: Dictionary) -> void:
	if _pack_task >= 0:
		WorkerThreadPool.wait_for_task_completion(_pack_task)
		_pack_task = -1
	if bool(result.get("ok", false)):
		clear_loaded()
		_verified = false
		if _scanning:
			_rescan_pending = true
		else:
			scan_async()
	pack_import_finished.emit(result)


## Importa un .osz e aggiorna la libreria. Restituisce il numero di mappe aggiunte.
func import_osz(path: String) -> int:
	if _scanning:
		return 0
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
		_search_dirty = true
		save_cache_file(cache_path, _infos, _dirs)
		library_changed.emit()
	return added


# ------------------------------------------------------------------ statiche (thread-safe)

## Crea la voce di libreria leggendo la mappa (parsing completo: servono oggetti e densità).
## Non tocca stato condiviso: si può chiamare da un thread secondario.
static func build_info(osu_path: String) -> BeatmapInfo:
	var b: BeatmapData = null
	if SmParser.is_sm_file(osu_path):
		b = SmParser.parse_file(osu_path)
	else:
		var report: Dictionary = {}
		b = OsuParser.parse_file_report(osu_path, false, report)
	if b == null:
		return null
	return info_from_beatmap(b, osu_path)


## Voce di libreria per una mappa già letta. osu_path può essere un chart ("file.ssc#n"): data e
## dimensione per l'invalidazione della cache sono quelle del file vero.
static func info_from_beatmap(b: BeatmapData, osu_path: String) -> BeatmapInfo:
	var real_file: String = SmParser.file_of(osu_path)
	var info := BeatmapInfo.new()
	info.osu_path = osu_path
	info.folder_path = b.folder_path
	info.modified_time = FileAccess.get_modified_time(real_file)
	info.set_meta(SIZE_META, FileAccess.get_size(real_file))
	info.pack_name = b.pack_name
	info.source_format = b.source_format
	info.warning = "; ".join(b.warnings) if b.source_format != "osu" else ""
	info.mode = b.mode
	info.key_count = b.key_count() if b.mode == BeatmapData.Mode.MANIA else 0
	info.title = b.title
	info.title_unicode = b.title_unicode
	info.artist = b.artist
	info.artist_unicode = b.artist_unicode
	info.creator = b.creator
	info.version = b.version
	info.tags = b.tags
	info.beatmap_id = b.beatmap_id
	info.beatmap_set_id = b.beatmap_set_id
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
	var holds: int = 0
	for o in b.hit_objects:
		if o.kind == HitObjectData.Kind.HOLD or o.kind == HitObjectData.Kind.DRUMROLL or o.kind == HitObjectData.Kind.SWELL:
			holds += 1
	info.hold_count = holds
	info.density = ChartDensityCalculator.compute(b)
	return info


## Scansiona le cartelle: riusa le voci di cache non cambiate (stesso modified_time e, se nota,
## stessa dimensione), legge le altre. progress(done, total) viene chiamato dopo ogni file
## (sul thread chiamante). dir_cache (facoltativo): contenuto delle cartelle già viste, vedi
## collect_osu_files_cached; viene AGGIORNATO qui dentro (si passa una copia se serve).
static func scan_folders(roots: Array[String], cache: Dictionary, progress: Callable = Callable(),
		dir_cache: Dictionary = {}) -> Array[BeatmapInfo]:
	var files: PackedStringArray = []
	var seen: Dictionary = {}
	for root in roots:
		# (la data di una cartella che non esiste darebbe un errore nel log)
		if DirAccess.dir_exists_absolute(root):
			collect_osu_files_cached(root, files, dir_cache, seen)
	# le cartelle sparite non restano in cache
	for d: String in dir_cache.keys():
		if not seen.has(d):
			dir_cache.erase(d)
	var result: Array[BeatmapInfo] = []
	for i in files.size():
		var path: String = files[i]
		if SmParser.is_sm_file(path):
			result.append_array(_infos_for_sm_file(path, cache))
			if progress.is_valid():
				progress.call(i + 1, files.size())
			continue
		var info: BeatmapInfo = cache.get(path) as BeatmapInfo
		if info == null or not _same_file(info, path):
			info = build_info(path)
		if info != null:
			result.append(info)
		if progress.is_valid():
			progress.call(i + 1, files.size())
	_sort_infos(result)
	return result


## Voci di tutti i chart dance-single di un .sm/.ssc. Si riusa la cache se il file non è cambiato
## (la voce "file#0" ha la stessa data e dimensione); altrimenti il file si rilegge UNA volta.
static func _infos_for_sm_file(file: String, cache: Dictionary) -> Array[BeatmapInfo]:
	var out: Array[BeatmapInfo] = []
	var first: BeatmapInfo = cache.get(SmParser.make_chart_path(file, 0)) as BeatmapInfo
	if first != null and _same_file(first, file):
		var i: int = 0
		while cache.has(SmParser.make_chart_path(file, i)):
			out.append(cache[SmParser.make_chart_path(file, i)] as BeatmapInfo)
			i += 1
		return out
	var charts: Array[BeatmapData] = SmParser.parse_file_all(file)
	for k in charts.size():
		out.append(info_from_beatmap(charts[k], SmParser.make_chart_path(file, k)))
	return out


## True se il file su disco è quello descritto dalla voce di cache (modified_time e dimensione).
## Le voci senza dimensione nota (cache vecchia, test) si confrontano solo con modified_time.
static func _same_file(info: BeatmapInfo, path: String) -> bool:
	if info.modified_time != FileAccess.get_modified_time(path):
		return false
	var known: int = int(info.get_meta(SIZE_META, -1))
	return known < 0 or known == FileAccess.get_size(path)


## Se in una cartella ci sono sia .ssc sia .sm, i .sm si scartano (il .ssc ha la precedenza).
static func _prefer_ssc(names: PackedStringArray) -> PackedStringArray:
	var has_ssc: bool = false
	for n in names:
		if n.get_extension().to_lower() == "ssc":
			has_ssc = true
			break
	if not has_ssc:
		return names
	var out: PackedStringArray = PackedStringArray()
	for n in names:
		if n.get_extension().to_lower() != "sm":
			out.append(n)
	return out


## Tutti i file indicizzabili (.osu, .sm, .ssc) sotto dir (ricorsivo, senza cache).
static func collect_osu_files(dir: String, out: PackedStringArray) -> void:
	if DirAccess.dir_exists_absolute(dir):
		collect_osu_files_cached(dir, out, {}, {})


## Come collect_osu_files ma con la cache delle cartelle: dir_cache[percorso] =
## [mtime, nomi dei .osu, nomi delle sottocartelle]. Una cartella con la stessa data di modifica
## non viene riletta (una lettura di cartella costa ~0,4 ms su Windows, una data ~0,08 ms).
## Data 0 = sconosciuta (es. file dentro il pacchetto .pck): la cartella si rilegge sempre.
## seen raccoglie le cartelle visitate (per togliere dalla cache quelle sparite).
static func collect_osu_files_cached(dir: String, out: PackedStringArray, dir_cache: Dictionary, seen: Dictionary) -> void:
	var mtime: int = FileAccess.get_modified_time(dir)
	var cached: Array = dir_cache.get(dir, [])
	var names: PackedStringArray
	var subdirs: PackedStringArray
	if mtime != 0 and cached.size() == 3 and int(cached[0]) == mtime:
		names = cached[1]
		subdirs = cached[2]
	else:
		var da: DirAccess = DirAccess.open(dir)
		if da == null:
			dir_cache.erase(dir)
			return
		# Una sola lettura della cartella per file e sottocartelle.
		da.list_dir_begin()
		var entry: String = da.get_next()
		while entry != "":
			if da.current_is_dir():
				subdirs.append(entry)
			elif entry.get_extension().to_lower() in INDEXED_EXTENSIONS:
				names.append(entry)
			entry = da.get_next()
		da.list_dir_end()
		names = _prefer_ssc(names)
		names.sort()
		subdirs.sort()
		# La data ha la risoluzione di 1 secondo: una cartella cambiata in questo stesso secondo
		# potrebbe cambiare ancora DOPO la lettura senza che la data si sposti. In quel caso
		# salvo -1 ("da rileggere la prossima volta").
		var recent: bool = mtime >= int(Time.get_unix_time_from_system()) - 1
		dir_cache[dir] = [-1 if recent else mtime, names, subdirs]
	seen[dir] = true
	for n in names:
		out.append(dir.path_join(n))
	for d in subdirs:
		collect_osu_files_cached(dir.path_join(d), out, dir_cache, seen)


## Scrive la cache in modo atomico (.tmp + rinomina). Restituisce true se riuscito.
## Formato: "R4KL", versione (u32), lunghezza (u32) + var_to_bytes([voci, cartelle]), MD5 (16 byte).
## Ogni voce è un Array di valori in ordine fisso (_encode_info): niente nomi di campo ripetuti
## e i grafici di densità restano PackedFloat32Array. Leggerla costa molto meno del JSON v0.2
## (500 mappe: ~110 ms il JSON + from_dict, vedi i benchmark).
static func save_cache_file(path: String, infos: Array[BeatmapInfo], dirs: Dictionary = {}) -> bool:
	var entries: Array = []
	entries.resize(infos.size())
	for i in infos.size():
		entries[i] = _encode_info(infos[i])
	var body: PackedByteArray = var_to_bytes([entries, dirs])
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_MD5)
	ctx.update(body)
	var digest: PackedByteArray = ctx.finish()
	var tmp: String = path + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		return false
	f.store_buffer(CACHE_MAGIC.to_ascii_buffer())
	f.store_32(CACHE_VERSION)
	f.store_32(body.size())
	f.store_buffer(body)
	f.store_buffer(digest)
	var ok: bool = f.get_error() == OK
	f.close()
	if not ok:
		DirAccess.remove_absolute(tmp)
		return false
	if DirAccess.rename_absolute(tmp, path) != OK:
		DirAccess.remove_absolute(path)
		return DirAccess.rename_absolute(tmp, path) == OK
	return true


## Legge la cache: osu_path -> BeatmapInfo. Vuota se manca, è rotta o di un'altra versione.
static func load_cache_file(path: String) -> Dictionary:
	return read_cache(path).get("infos", {})


## Legge la cache completa: {"infos": osu_path -> BeatmapInfo, "dirs": cache delle cartelle}.
## Riconosce anche il vecchio formato JSON (v0.2, solo voci). Vuoto se manca o è rotta.
static func read_cache(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var bytes: PackedByteArray = FileAccess.get_file_as_bytes(path)
	var magic_len: int = CACHE_MAGIC.length()
	if bytes.size() >= magic_len and bytes.slice(0, magic_len).get_string_from_ascii() == CACHE_MAGIC:
		return _read_binary_cache(bytes)
	return _read_legacy_json_cache(bytes.get_string_from_utf8())


static func _read_binary_cache(bytes: PackedByteArray) -> Dictionary:
	var pos: int = CACHE_MAGIC.length()
	if bytes.size() < pos + 8 + 16 or bytes.decode_u32(pos) != CACHE_VERSION:
		return {}
	var body_len: int = bytes.decode_u32(pos + 4)
	pos += 8
	if pos + body_len + 16 != bytes.size():
		return {}
	var body: PackedByteArray = bytes.slice(pos, pos + body_len)
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_MD5)
	ctx.update(body)
	if ctx.finish() != bytes.slice(pos + body_len):
		return {}  # file troncato o corrotto: meglio riscansionare che leggere dati sbagliati
	var root: Variant = bytes_to_var(body)
	if not root is Array or (root as Array).size() != 2 or not root[0] is Array or not root[1] is Dictionary:
		return {}
	var infos: Dictionary = {}
	for e: Variant in root[0]:
		var info: BeatmapInfo = _decode_info(e)
		if info != null and info.osu_path != "":
			infos[info.osu_path] = info
	return {"infos": infos, "dirs": root[1]}


static func _read_legacy_json_cache(text: String) -> Dictionary:
	var parsed: Variant = JSON.parse_string(text)
	# la v0.2 scriveva "version": 2 con il formato BeatmapInfo.to_dict()
	if not parsed is Dictionary or int(parsed.get("version", -1)) != 2:
		return {}
	var infos: Dictionary = {}
	for d: Variant in parsed.get("entries", []):
		if d is Dictionary:
			var info: BeatmapInfo = BeatmapInfo.from_dict(d)
			if info.osu_path != "":
				infos[info.osu_path] = info
	return {"infos": infos, "dirs": {}}


## Numero di valori di una voce della cache (vedi _encode_info).
const _INFO_FIELDS := 31


## BeatmapInfo -> Array di valori in ordine fisso (assegnazioni dirette: niente get_property_list,
## che costava ~0,1 ms a voce).
static func _encode_info(info: BeatmapInfo) -> Array:
	var dens: Variant = null
	var d: ChartDensityData = info.density
	if d != null:
		var layers: Array = []
		for l in d.layers:
			layers.append(l)
		dens = [d.start_ms, d.end_ms, d.bucket_count, layers, d.kiai, d.specials, d.peak_nps, d.average_nps]
	return [info.osu_path, info.folder_path, info.modified_time, int(info.get_meta(SIZE_META, -1)),
			int(info.mode), info.key_count, info.title, info.title_unicode, info.artist, info.artist_unicode,
			info.creator, info.version, info.tags, info.beatmap_id, info.beatmap_set_id, info.audio_path,
			info.background_path, info.preview_time_ms, info.overall_difficulty, info.hp_drain,
			info.duration_ms, info.first_object_ms, info.bpm_min, info.bpm_max, info.bpm_dominant,
			info.object_count, info.hold_count, dens, info.pack_name, info.source_format, info.warning]


## Inverso di _encode_info. null se la voce non ha la forma attesa.
static func _decode_info(v: Variant) -> BeatmapInfo:
	if not v is Array:
		return null
	var e: Array = v
	if e.size() != _INFO_FIELDS or not e[0] is String:
		return null
	var info := BeatmapInfo.new()
	info.osu_path = e[0]
	info.folder_path = e[1]
	info.modified_time = e[2]
	if int(e[3]) >= 0:
		info.set_meta(SIZE_META, int(e[3]))
	info.mode = int(e[4]) as BeatmapData.Mode
	info.key_count = e[5]
	info.title = e[6]
	info.title_unicode = e[7]
	info.artist = e[8]
	info.artist_unicode = e[9]
	info.creator = e[10]
	info.version = e[11]
	info.tags = e[12]
	info.beatmap_id = e[13]
	info.beatmap_set_id = e[14]
	info.audio_path = e[15]
	info.background_path = e[16]
	info.preview_time_ms = e[17]
	info.overall_difficulty = e[18]
	info.hp_drain = e[19]
	info.duration_ms = e[20]
	info.first_object_ms = e[21]
	info.bpm_min = e[22]
	info.bpm_max = e[23]
	info.bpm_dominant = e[24]
	info.object_count = e[25]
	info.hold_count = e[26]
	if e[27] is Array and (e[27] as Array).size() == 8:
		var dv: Array = e[27]
		var d := ChartDensityData.new()
		d.start_ms = dv[0]
		d.end_ms = dv[1]
		d.bucket_count = dv[2]
		for l: Variant in dv[3]:
			d.layers.append(l as PackedFloat32Array)
		d.kiai = dv[4]
		d.specials = dv[5]
		d.peak_nps = dv[6]
		d.average_nps = dv[7]
		info.density = d
	info.pack_name = String(e[28])
	info.source_format = String(e[29])
	info.warning = String(e[30])
	return info


## Ricerca nella libreria sul testo di ogni mappa (BeatmapInfo.search_text(): titolo, artista,
## autore, difficoltà, tag), in due passi:
## 1) esatta: ogni parola della ricerca deve comparire nel testo (come SongListLogic.matches);
## 2) solo se la 1 non trova niente: FuzzySearch, la ricerca "sfocata" che Godot 4.8 espone agli
##    script (la stessa del Quick Open dell'editor), che tollera refusi ("grupo" trova "gruppo").
##    Da sola sarebbe troppo larga per filtrare una lista: cerca le lettere anche sparse, così
##    "12" trova qualsiasi testo con un 1 seguito più avanti da un 2 (misurato: 505 mappe su 505).
## keep_order = true restituisce i risultati nell'ordine della lista (come serve al Song Select),
## false (solo per la ricerca sfocata) dal più pertinente. targets: i search_text() già pronti
## (stessa lunghezza di infos) per non ricostruirli a ogni tasto; se vuoto si costruiscono qui.
static func search(infos: Array[BeatmapInfo], query: String, keep_order: bool = true,
		targets: PackedStringArray = PackedStringArray()) -> Array[BeatmapInfo]:
	var q: String = query.strip_edges().to_lower()
	if q == "":
		return infos.duplicate()
	if targets.size() != infos.size():
		targets = search_targets(infos)
	var words: PackedStringArray = q.split(" ", false)
	var out: Array[BeatmapInfo] = []
	for i in infos.size():
		var hay: String = targets[i]
		var ok: bool = true
		for w in words:
			if not hay.contains(w):
				ok = false
				break
		if ok:
			out.append(infos[i])
	if not out.is_empty():
		return out
	var fs := FuzzySearch.new()
	fs.max_results = infos.size()
	var matches: Array = fs.search_all(q, targets)
	var picked: PackedInt32Array = []
	for m: FuzzySearchMatch in matches:
		picked.append(m.original_index)
	if keep_order:
		picked.sort()
	for i in picked:
		out.append(infos[i])
	return out


## Testi di ricerca (minuscoli) di tutte le voci, da passare a search() e ricalcolare solo quando
## la libreria cambia.
static func search_targets(infos: Array[BeatmapInfo]) -> PackedStringArray:
	var targets: PackedStringArray = []
	targets.resize(infos.size())
	for i in infos.size():
		targets[i] = infos[i].search_text()
	return targets


## Ordine stabile della lista: artista, titolo, poi difficoltà (numero di oggetti).
## Le chiavi si calcolano una volta per voce (prima si ricostruivano a ogni confronto).
static func _sort_infos(list: Array[BeatmapInfo]) -> void:
	var keys: Dictionary = {}
	for info in list:
		keys[info] = (info.display_artist() + "\u0001" + info.display_title()).to_lower()
	list.sort_custom(func(a: BeatmapInfo, b: BeatmapInfo) -> bool:
		var ka: String = keys[a]
		var kb: String = keys[b]
		if ka != kb:
			return ka < kb
		if a.object_count != b.object_count:
			return a.object_count < b.object_count
		return a.osu_path < b.osu_path)


# ------------------------------------------------------------------ interni

## Gira su un thread del WorkerThreadPool: nessun segnale qui, solo call_deferred.
func _scan_worker(roots: Array[String], cache: Dictionary, dirs: Dictionary, path: String, folders: PackedStringArray) -> void:
	var next := [0]
	var result: Array[BeatmapInfo] = scan_folders(roots, cache, func(done: int, total: int) -> void:
		var now := Time.get_ticks_msec()
		if now >= next[0] or done == total:
			next[0] = now + 200
			call_deferred("_emit_progress", done, total), dirs)
	var lookup := {}
	var covers := {}
	for info in result:
		lookup[info.osu_path] = info
		if covers.size() < 128 and not info.background_path.is_empty() and cache.get(info.osu_path) != info:
			covers[info.background_path] = true
	if not covers.is_empty():
		call_deferred("emit_signal", "new_artwork", covers.keys())
	if not folders.is_empty():
		var warnings := {}
		for folder in folders:
			warnings[folder] = "Nessun chart 4K"
		for info in result:
			var dir := info.osu_path.get_base_dir()
			if warnings.has(dir):
				warnings[dir] = info.warning
		var n := 0
		for dir in warnings:
			if not warnings[dir].is_empty():
				n += 1
				if n <= 5:
					call_deferred("emit_signal", "import_warning", "! " + dir.get_file() + " · " + warnings[dir])
		if n > 5:
			call_deferred("emit_signal", "import_warning", "Altri %d avvisi" % (n - 5))
	call_deferred("_cache_started")
	var saved := save_cache_file(path, result, dirs)
	call_deferred("_finish_scan_from_thread", result, dirs, lookup, saved)


func _cache_started() -> void:
	cache_started.emit()


func _emit_progress(done: int, total: int) -> void:
	scan_progress.emit(done, total)


func _finish_scan_from_thread(result: Array[BeatmapInfo], dirs: Dictionary, lookup: Dictionary, saved: bool) -> void:
	if _task_id >= 0:
		WorkerThreadPool.wait_for_task_completion(_task_id)
		_task_id = -1
	_publish_scan(result, dirs, lookup, saved)


func _finish_scan(result: Array[BeatmapInfo], dirs: Dictionary) -> void:
	var lookup := {}
	for info in result:
		lookup[info.osu_path] = info
	cache_started.emit()
	_publish_scan(result, dirs, lookup, save_cache_file(cache_path, result, dirs))


func _publish_scan(result: Array[BeatmapInfo], dirs: Dictionary, lookup: Dictionary, saved: bool) -> void:
	_evict_changed(lookup)
	_infos = result
	_dirs = dirs
	_cache = lookup
	_search_dirty = true
	if not saved:
		cache_failed.emit()
	_scanning = false
	_verified = true
	scan_finished.emit(_infos.size())
	library_changed.emit()
	if _rescan_pending:
		_rescan_pending = false
		scan_async()


## Toglie dalla cache LRU le mappe rimosse o cambiate (data o dimensione del file diverse):
## altrimenti load_full() darebbe alla partita la versione vecchia di un file sostituito.
func _evict_changed(lookup: Dictionary) -> void:
	_lru_mutex.lock()
	for path: String in _lru_order.duplicate():
		var old: BeatmapInfo = _cache.get(path) as BeatmapInfo
		var now: BeatmapInfo = lookup.get(path) as BeatmapInfo
		var same: bool = old != null and now != null and old.modified_time == now.modified_time \
				and int(old.get_meta(SIZE_META, -1)) == int(now.get_meta(SIZE_META, -1))
		if not same:
			_lru.erase(path)
			_lru_order.remove_at(_lru_order.find(path))
	_lru_mutex.unlock()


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


# Le schermate possono uscire senza bloccare il cambio scena. Nessun riferimento
# a nodi UI nei lavori ceduti. Solo allo spegnimento si attende il lavoro residuo.
var _retired: Array[RefCounted] = []


func retire_job(job: RefCounted) -> void:
	_retired.append(job)
	set_process(true)


func _process(_delta: float) -> void:
	for i in range(_retired.size() - 1, -1, -1):
		var job: Variant = _retired[i]
		if job.is_done():
			job.collect()
			_retired.remove_at(i)
	if _retired.is_empty():
		set_process(false)


func _exit_tree() -> void:
	for job: Variant in _retired:
		job.collect()
	_retired.clear()
	# non lasciare un task appeso alla chiusura
	if _task_id >= 0:
		WorkerThreadPool.wait_for_task_completion(_task_id)
		_task_id = -1
