## Importa un pack StepMania (.zip oppure cartella già estratta) in user://songs/<pack>/<canzone>/.
##
## - Struttura: rilevata "dal basso" da PackLayoutPlanner (cartelle-canzone = quelle con un .sm/.ssc,
##   pack = cartella sopra). Wrapper in più, "Songs/" nello zip, archivi con più pack e spazzatura
##   di sistema (__MACOSX, ._*, .DS_Store) sono gestiti; banner e Pack.ini vanno nella radice del pack.
## - Zip Slip: se anche UNA sola voce ha ".." o un percorso assoluto/con unità, l'intero archivio è
##   rifiutato e non si scrive niente (un pacchetto così è sospetto, meglio non fidarsi del resto).
## - Estrazione un file alla volta con ZIPReader: ogni PackedByteArray si libera prima del
##   successivo, quindi un pack da centinaia di MB non sta mai tutto in RAM.
## - .rar e .7z non si possono leggere senza librerie native: messaggio chiaro, nessun file scritto.
## - Gli avvisi (audio .flac/.m4a non supportato, audio mancante, nessun 4K) NON bloccano l'import.
## - Se la canzone esiste già in destinazione, i file si sovrascrivono (re-importare è innocuo).
## - import_async() lavora su un thread del WorkerThreadPool e chiama on_done sul thread principale.
class_name PackImporter
extends RefCounted

const UNSUPPORTED_ARCHIVE_MESSAGE := "I file .rar e .7z non sono supportati: estrai in una cartella o usa .zip"
const SONGS_ROOT := "user://songs"


## Importa un .zip o una cartella. Restituisce:
## {"ok": bool, "error": String, "packs": PackedStringArray, "songs": PackedStringArray (cartelle create),
##  "files": int, "warnings": PackedStringArray}.
## progress(done: int, total: int) è facoltativa e viene chiamata sul thread che esegue l'import.
static func import_path(source: String, songs_root: String = SONGS_ROOT, progress: Callable = Callable()) -> Dictionary:
	var result: Dictionary = _empty_result()
	var ext: String = source.get_extension().to_lower()
	if DirAccess.dir_exists_absolute(source):
		return _import_folder(source, songs_root, progress, result)
	if ext == "rar" or ext == "7z":
		result["error"] = UNSUPPORTED_ARCHIVE_MESSAGE
		return result
	if ext != "zip":
		result["error"] = "Formato non riconosciuto (serve un .zip o una cartella): " + source.get_file()
		return result
	return _import_zip(source, songs_root, progress, result)


## Come import_path ma su un thread: on_done(result: Dictionary) arriva sul thread principale.
## Restituisce l'id del task (chi lo chiama deve fare WorkerThreadPool.wait_for_task_completion).
static func import_async(source: String, songs_root: String, on_done: Callable, progress: Callable = Callable()) -> int:
	var job: Callable = func() -> void:
		var r: Dictionary = import_path(source, songs_root, progress)
		on_done.call_deferred(r)
	return WorkerThreadPool.add_task(job, false, "Import pack")


## Percorsi (relativi, con "/") di tutti i file sotto root, ricorsivo.
static func list_files_recursive(root: String, rel: String = "") -> PackedStringArray:
	var out: PackedStringArray = PackedStringArray()
	var here: String = root if rel == "" else root.path_join(rel)
	for f in DirAccess.get_files_at(here):
		out.append(f if rel == "" else rel + "/" + f)
	for d in DirAccess.get_directories_at(here):
		# niente discesa in .git/__MACOSX: il piano li ignorerebbe comunque, ma possono essere enormi
		if PackLayoutPlanner.is_junk_path(d):
			continue
		out.append_array(list_files_recursive(root, d if rel == "" else rel + "/" + d))
	return out


## Piano di copia (puro, testabile): per ogni voce quale file di destinazione (relativo a songs_root).
## Il lavoro vero lo fa PackLayoutPlanner (src/core/import/), che rileva pack e canzoni "dal basso";
## qui resta solo un rinvio, così chi chiamava PackImporter.plan_layout non deve cambiare.
## Restituisce {"ok", "error", "map": {voce: destinazione}, "packs": PackedStringArray,
## "songs": PackedStringArray ("pack/canzone")}.
static func plan_layout(entries: PackedStringArray, fallback_name: String) -> Dictionary:
	return PackLayoutPlanner.plan_layout(entries, fallback_name)


# ------------------------------------------------------------------ interni

static func _empty_result() -> Dictionary:
	return {"ok": false, "error": "", "packs": PackedStringArray(), "songs": PackedStringArray(),
			"files": 0, "warnings": PackedStringArray()}


static func _import_zip(zip_path: String, songs_root: String, progress: Callable, result: Dictionary) -> Dictionary:
	var zip := ZIPReader.new()
	if zip.open(zip_path) != OK:
		result["error"] = "Impossibile aprire l'archivio: " + zip_path.get_file()
		return result
	var plan: Dictionary = plan_layout(zip.get_files(), zip_path.get_file().get_basename())
	if not plan["ok"]:
		zip.close()
		result["error"] = plan["error"]
		return result
	var map: Dictionary = plan["map"]
	var total: int = map.size()
	var done: int = 0
	for entry: String in map:
		var dest: String = songs_root.path_join(map[entry])
		DirAccess.make_dir_recursive_absolute(dest.get_base_dir())
		var f := FileAccess.open(dest, FileAccess.WRITE)
		if f == null:
			zip.close()
			result["error"] = "Impossibile scrivere: " + dest
			return result
		# un file alla volta: il buffer si libera all'iterazione successiva
		f.store_buffer(zip.read_file(entry))
		f.close()
		done += 1
		if progress.is_valid():
			progress.call(done, total)
	zip.close()
	return _finish(plan, songs_root, done, result)


static func _import_folder(folder: String, songs_root: String, progress: Callable, result: Dictionary) -> Dictionary:
	var entries: PackedStringArray = list_files_recursive(folder)
	var plan: Dictionary = plan_layout(entries, folder.trim_suffix("/").trim_suffix("\\").get_file())
	if not plan["ok"]:
		result["error"] = plan["error"]
		return result
	var map: Dictionary = plan["map"]
	var total: int = map.size()
	var done: int = 0
	for entry: String in map:
		var dest: String = songs_root.path_join(map[entry])
		DirAccess.make_dir_recursive_absolute(dest.get_base_dir())
		var f := FileAccess.open(dest, FileAccess.WRITE)
		if f == null:
			result["error"] = "Impossibile scrivere: " + dest
			return result
		f.store_buffer(FileAccess.get_file_as_bytes(folder.path_join(entry)))
		f.close()
		done += 1
		if progress.is_valid():
			progress.call(done, total)
	return _finish(plan, songs_root, done, result)


## Chiude l'import: raccoglie gli avvisi leggendo le intestazioni di un chart per canzone.
static func _finish(plan: Dictionary, songs_root: String, written: int, result: Dictionary) -> Dictionary:
	result["ok"] = true
	result["files"] = written
	result["packs"] = plan["packs"]
	var created: PackedStringArray = PackedStringArray()
	var warnings: PackedStringArray = PackedStringArray()
	for s in plan["songs"] as PackedStringArray:
		var dir: String = songs_root.path_join(s)
		created.append(dir)
		var chart_file: String = _preferred_chart_file(dir)
		var charts: Array[BeatmapData] = SmParser.parse_file_all(chart_file, true, 0) if chart_file != "" else []
		if charts.is_empty():
			warnings.append("%s: nessun chart 4K (dance-single)" % s)
		else:
			for w in charts[0].warnings:
				warnings.append("%s: %s" % [s, w])
	result["songs"] = created
	result["warnings"] = warnings
	return result


## .ssc se c'è, altrimenti il primo .sm della cartella ("" se nessuno).
static func _preferred_chart_file(dir: String) -> String:
	var sm: String = ""
	for f in DirAccess.get_files_at(dir):
		var ext: String = f.get_extension().to_lower()
		if ext == "ssc":
			return dir.path_join(f)
		if ext == "sm" and sm == "":
			sm = dir.path_join(f)
	return sm
