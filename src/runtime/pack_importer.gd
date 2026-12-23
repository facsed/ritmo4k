## Importa un pack StepMania (.zip oppure cartella già estratta) in user://songs/<pack>/<canzone>/.
##
## - Struttura accettata: "Pack/Canzone/*.ssc|*.sm", "Canzone/*.ssc|*.sm" (il pack prende il nome
##   dell'archivio), oppure i file direttamente nella radice (pack e canzone = nome dell'archivio).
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
## Fino a questo peso due file si confrontano per contenuto, oltre basta la dimensione.
const COMPARE_LIMIT := 2097152


## Importa un .zip o una cartella. Restituisce:
## {"ok": bool, "error": String, "packs": PackedStringArray, "songs": PackedStringArray (cartelle create),
##  "files": int, "warnings": PackedStringArray}.
## progress(done: int, total: int) è facoltativa e viene chiamata sul thread che esegue l'import.
static func import_path(source: String, songs_root: String = SONGS_ROOT, progress: Callable = Callable(), report: Callable = Callable(), validate_in_library := false) -> Dictionary:
	var result: Dictionary = _empty_result()
	if validate_in_library:
		result["validate_in_library"] = true
	var ext: String = source.get_extension().to_lower()
	if DirAccess.dir_exists_absolute(source):
		return _import_folder(source, songs_root, progress, result, report)
	if ext == "rar" or ext == "7z":
		result["error"] = UNSUPPORTED_ARCHIVE_MESSAGE
		return result
	if ext != "zip":
		result["error"] = "Formato non riconosciuto (serve un .zip o una cartella): " + source.get_file()
		return result
	return _import_zip(source, songs_root, progress, result, report)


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
		out.append_array(list_files_recursive(root, d if rel == "" else rel + "/" + d))
	return out


## Pack .sm/.ssc di una cartella di brani, senza scrivere niente. Se root è già un pack (i brani sono
## direttamente sotto) la voce è una sola. Ogni voce: {"kind": "sm", "source", "name", "title",
## "artist": "", "charts": numero di brani, "bytes", "pending", "status": OsuFolderImporter.Status}.
static func find_packs(root: String, songs_root: String = SONGS_ROOT, report: Callable = Callable(),
		stop: Callable = Callable()) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var dirs: PackedStringArray = DirAccess.get_directories_at(root)
	var folders: PackedStringArray = PackedStringArray()
	var root_is_pack: bool = _preferred_chart_file(root) != ""
	for d in dirs:
		if stop.is_valid() and stop.call():
			return out
		folders.append(root.path_join(d))
		root_is_pack = root_is_pack or _preferred_chart_file(root.path_join(d)) != ""
	if root_is_pack:
		folders = PackedStringArray([root])
	for i in folders.size():
		if stop.is_valid() and stop.call():
			return out
		var folder: String = folders[i]
		var title: String = folder.trim_suffix("/").get_file()
		var plan: Dictionary = plan_layout(list_files_recursive(folder), title)
		if plan["ok"]:
			out.append(_pack_entry(folder, title, plan, songs_root))
		if report.is_valid():
			report.call("Lettura pack", i + 1, folders.size(), title, 0)
	return out


static func _pack_entry(folder: String, title: String, plan: Dictionary, songs_root: String) -> Dictionary:
	var exists: bool = false
	for p: String in plan["packs"]:
		exists = exists or DirAccess.dir_exists_absolute(songs_root.path_join(p))
	var bytes: int = 0
	var pending: int = 0
	var changed: int = 0
	var map: Dictionary = plan["map"]
	for e: String in map:
		var size: int = FileAccess.get_size(folder.path_join(e))
		bytes += size
		var dest: String = songs_root.path_join(map[e])
		if not exists or not FileAccess.file_exists(dest) or FileAccess.get_size(dest) != size:
			pending += size
			changed += 1
	return {"kind": "sm", "source": folder, "name": title, "title": title, "artist": "",
			"charts": (plan["songs"] as PackedStringArray).size(), "bytes": bytes, "pending": pending,
			"status": OsuFolderImporter.Status.NEW if not exists else (
					OsuFolderImporter.Status.UPDATE if changed > 0 else OsuFolderImporter.Status.PRESENT)}


## Piano di copia (puro, testabile): per ogni voce quale file di destinazione (relativo a songs_root).
## entries = percorsi dei file (le cartelle dello zip, che finiscono con "/", si saltano da sole).
## Restituisce {"ok", "error", "map": {voce: destinazione}, "packs": PackedStringArray,
## "songs": PackedStringArray ("pack/canzone")}.
static func plan_layout(entries: PackedStringArray, fallback_name: String) -> Dictionary:
	var plan: Dictionary = {"ok": false, "error": "", "map": {}, "packs": PackedStringArray(), "songs": PackedStringArray()}
	var clean: Dictionary = {}  # voce -> percorso relativo pulito
	for e in entries:
		if e.ends_with("/") or e.ends_with("\\"):
			continue
		var rel: String = OszImporter.safe_relative_path(e)
		if rel == "":
			plan["error"] = "Percorso non sicuro nel pacchetto, importazione annullata: " + e
			return plan
		clean[e] = rel
	var fallback: String = OszImporter.sanitize_name(fallback_name)
	# cartelle che contengono direttamente un .sm/.ssc ("" = radice)
	var song_dirs: Dictionary = {}
	for e: String in clean:
		var ext: String = (clean[e] as String).get_extension().to_lower()
		if ext == "sm" or ext == "ssc":
			song_dirs[(clean[e] as String).get_base_dir()] = true
	if song_dirs.is_empty():
		plan["error"] = "Il pacchetto non contiene chart .sm o .ssc"
		return plan
	# nome di destinazione di ogni cartella-canzone
	var dest_of_dir: Dictionary = {}
	var packs: Dictionary = {}
	var songs: PackedStringArray = PackedStringArray()
	for d: String in song_dirs:
		var parts: PackedStringArray = d.split("/", false)
		var pack: String = fallback
		var song: String = fallback
		if parts.size() == 1:
			song = parts[0]
		elif parts.size() >= 2:
			pack = parts[0]
			song = " - ".join(parts.slice(1))
		dest_of_dir[d] = pack.path_join(song)
		packs[pack] = true
		songs.append(pack.path_join(song))
	var map: Dictionary = {}
	for e: String in clean:
		var rel2: String = clean[e]
		var d: String = _deepest_song_dir(rel2.get_base_dir(), song_dirs)
		if d == "" and not song_dirs.has(""):
			continue  # file fuori da ogni canzone (es. banner del pack): non serve
		var inner: String = rel2 if d == "" else rel2.substr(d.length() + 1)
		map[e] = String(dest_of_dir[d]).path_join(inner)
	plan["ok"] = true
	plan["map"] = map
	plan["packs"] = PackedStringArray(packs.keys())
	songs.sort()
	plan["songs"] = songs
	return plan


## La cartella-canzone più profonda che contiene dir ("" se è la radice o non ce n'è).
static func _deepest_song_dir(dir: String, song_dirs: Dictionary) -> String:
	var d: String = dir
	while true:
		if song_dirs.has(d):
			return d
		if d == "":
			return ""
		d = d.get_base_dir()
	return ""


# ------------------------------------------------------------------ interni

static func _empty_result() -> Dictionary:
	return {"ok": false, "error": "", "packs": PackedStringArray(), "songs": PackedStringArray(),
			"files": 0, "warnings": PackedStringArray()}


static func _import_zip(zip_path: String, songs_root: String, progress: Callable, result: Dictionary, report: Callable) -> Dictionary:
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
	var bytes := 0
	for entry: String in map:
		var dest: String = songs_root.path_join(map[entry])
		DirAccess.make_dir_recursive_absolute(dest.get_base_dir())
		var buffer := zip.read_file(entry)
		# Evita di invalidare la cache per un duplicato byte per byte.
		if buffer.size() > 0 and buffer.size() <= 2097152 and FileAccess.file_exists(dest):
			var old := FileAccess.open(dest, FileAccess.READ)
			if old != null and old.get_length() == buffer.size() and old.get_buffer(buffer.size()) == buffer:
				old.close()
				done += 1
				bytes += buffer.size()
				if report.is_valid():
					report.call("Già presente", done, total, entry, bytes)
				if progress.is_valid():
					progress.call(done, total)
				continue
			if old != null:
				old.close()
		var f := FileAccess.open(dest, FileAccess.WRITE)
		if f == null:
			zip.close()
			result["error"] = "Impossibile scrivere: " + dest
			return result
		# un file alla volta: il buffer si libera all'iterazione successiva
		if not f.store_buffer(buffer):
			f.close()
			zip.close()
			result["error"] = "Scrittura non riuscita: " + entry
			return result
		f.close()
		done += 1
		bytes += buffer.size()
		if report.is_valid():
			report.call("Estrazione", done, total, entry, bytes)
		if progress.is_valid():
			progress.call(done, total)
	zip.close()
	return _finish(plan, songs_root, done, result, report, bytes)


## True se i due percorsi indicano lo stesso file (su Windows senza distinguere le maiuscole).
static func _same_file(a: String, b: String) -> bool:
	var pa: String = ProjectSettings.globalize_path(a).replace("\\", "/").simplify_path()
	var pb: String = ProjectSettings.globalize_path(b).replace("\\", "/").simplify_path()
	if OS.has_feature("windows"):
		return pa.to_lower() == pb.to_lower()
	return pa == pb


## True se dest è già una copia di source: non riscriverla evita copie inutili e lascia valida la
## cache della libreria.
static func _is_identical(source: String, dest: String) -> bool:
	if not FileAccess.file_exists(dest):
		return false
	var size: int = FileAccess.get_size(source)
	if size != FileAccess.get_size(dest):
		return false
	return size > COMPARE_LIMIT or FileAccess.get_file_as_bytes(source) == FileAccess.get_file_as_bytes(dest)


static func _import_folder(folder: String, songs_root: String, progress: Callable, result: Dictionary, report: Callable) -> Dictionary:
	var entries: PackedStringArray = list_files_recursive(folder)
	var plan: Dictionary = plan_layout(entries, folder.trim_suffix("/").trim_suffix("\\").get_file())
	if not plan["ok"]:
		result["error"] = plan["error"]
		return result
	var map: Dictionary = plan["map"]
	var total: int = map.size()
	var done: int = 0
	var bytes := 0
	for entry: String in map:
		var dest: String = songs_root.path_join(map[entry])
		DirAccess.make_dir_recursive_absolute(dest.get_base_dir())
		var source: String = folder.path_join(entry)
		if _is_identical(source, dest):
			done += 1
			if report.is_valid():
				report.call("Già presente", done, total, entry, bytes)
			if progress.is_valid():
				progress.call(done, total)
			continue
		# Prima si legge, poi si apre in scrittura: aprire con WRITE svuota il file, e se
		# sorgente e destinazione coincidono (pack già installato trascinato di nuovo) lo si
		# perderebbe. In quel caso il file è già al suo posto.
		var buffer := FileAccess.get_file_as_bytes(source)
		if _same_file(source, dest):
			done += 1
			bytes += buffer.size()
			continue
		var f := FileAccess.open(dest, FileAccess.WRITE)
		if f == null:
			result["error"] = "Impossibile scrivere: " + dest
			return result
		if not f.store_buffer(buffer):
			f.close()
			result["error"] = "Scrittura non riuscita: " + entry
			return result
		f.close()
		done += 1
		bytes += buffer.size()
		if report.is_valid():
			report.call("Estrazione", done, total, entry, bytes)
		if progress.is_valid():
			progress.call(done, total)
	return _finish(plan, songs_root, done, result, report, bytes)


## Chiude l'import: raccoglie gli avvisi leggendo le intestazioni di un chart per canzone.
static func _finish(plan: Dictionary, songs_root: String, written: int, result: Dictionary, report: Callable, bytes: int) -> Dictionary:
	result["ok"] = true
	result["files"] = written
	result["packs"] = plan["packs"]
	var created: PackedStringArray = PackedStringArray()
	var warnings: PackedStringArray = PackedStringArray()
	for s in plan["songs"] as PackedStringArray:
		var dir: String = songs_root.path_join(s)
		created.append(dir)
		if result.has("validate_in_library"):
			continue
		if report.is_valid():
			report.call("Lettura chart", created.size(), plan["songs"].size(), s, bytes)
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
