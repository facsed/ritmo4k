## Importa mappe .osu già estratte: ogni cartella che contiene dei .osu è un set.
##
## - find_sets() elenca i set con almeno una chart 4K, senza scrivere niente.
## - import_set() copia le chart 4K con il loro audio e il loro sfondo. Restano fuori le altre
##   modalità, i video, gli storyboard e i suoni personalizzati, che il gioco non usa.
## - L'origine è in sola lettura.
## - Ogni file si scrive come "copia.part" e poi si rinomina, le chart per ultime: un'interruzione non
##   lascia in libreria mappe incomplete.
## Tutto statico e senza stato condiviso: si può chiamare da un thread secondario.
class_name OsuFolderImporter
extends RefCounted

enum Status { NEW, PRESENT, UPDATE }

const SONGS_ROOT := "user://songs"
const BLOCK := 1048576
## Profondità massima delle sottocartelle: ferma i collegamenti che tornano su se stessi.
const MAX_DEPTH := 6


## Set 4K sotto root (anche root stessa). Ogni voce:
## {"kind": "osu", "source": cartella, "name": cartella di destinazione, "title", "artist",
##  "charts": numero di chart 4K, "files": [[origine, percorso relativo, byte], ...] chart per ultime,
##  "bytes": peso totale, "pending": byte da copiare, "status": Status, "missing": file audio assenti}.
## report(fase, fatti, totale, voce, byte) e stop() -> bool sono facoltativi.
## stats["excluded"] conta le cartelle senza chart 4K.
static func find_sets(root: String, songs_root: String = SONGS_ROOT, report: Callable = Callable(),
		stop: Callable = Callable(), stats: Dictionary = {}) -> Array[Dictionary]:
	var found: Array[Array] = []
	_walk(root, "", _normal(songs_root), 0, found, report, stop)
	var out: Array[Dictionary] = []
	stats["excluded"] = 0
	for i in found.size():
		if stop.is_valid() and stop.call():
			return out
		var rel: String = found[i][0]
		var entry: Dictionary = _read_set(root if rel == "" else root.path_join(rel), found[i][1])
		if entry.is_empty():
			stats["excluded"] += 1
		else:
			entry["rel"] = rel if rel != "" else _normal(root).get_file()
			out.append(entry)
		if report.is_valid():
			report.call("Lettura mappe", i + 1, found.size(), rel, 0)
	_name_sets(out)
	for entry in out:
		_compare(entry, songs_root)
	return out


## Rilegge un set già elencato conservando la destinazione: tra l'elenco e la copia, o prima di un
## nuovo tentativo, i file possono essere cambiati. {} se non ha più chart 4K.
static func reread(entry: Dictionary, songs_root: String = SONGS_ROOT) -> Dictionary:
	var fresh: Dictionary = _read_set(entry["source"], DirAccess.get_files_at(entry["source"])) \
			if DirAccess.dir_exists_absolute(entry["source"]) else {}
	if not fresh.is_empty():
		fresh["rel"] = entry["rel"]
		fresh["name"] = entry["name"]
		_compare(fresh, songs_root)
	return fresh


## Copia un set. Restituisce {"ok", "error", "count": chart, "bytes": byte copiati, "folder", "warnings"}.
static func import_set(entry: Dictionary, songs_root: String = SONGS_ROOT) -> Dictionary:
	var dest: String = songs_root.path_join(entry["name"])
	var missing: PackedStringArray = entry["missing"]
	var result: Dictionary = {"ok": false, "error": "", "count": 0, "bytes": 0, "folder": dest,
			"warnings": PackedStringArray()}
	if int(entry["charts"]) == 0:
		result["error"] = "Audio mancante: " + ", ".join(missing)
		return result
	for file: Array in entry["files"]:
		var source: String = file[0]
		var target: String = dest.path_join(file[1])
		if not _is_same(source, target):
			DirAccess.make_dir_recursive_absolute(target.get_base_dir())
			var error: String = _copy(source, target)
			if error != "":
				result["error"] = error
				return result
			result["bytes"] += int(file[2])
	if not missing.is_empty():
		result["warnings"].append("%s: chart saltate, audio mancante (%s)" % [entry["name"], ", ".join(missing)])
	result["ok"] = true
	result["count"] = entry["charts"]
	return result


# ------------------------------------------------------------------ interni

static func _normal(path: String) -> String:
	return ProjectSettings.globalize_path(path).replace("\\", "/").simplify_path().trim_suffix("/")


## Cartelle con dei .osu: [percorso relativo, nomi dei file]. Dentro un set non si scende: le sue
## sottocartelle contengono solo immagini e suoni.
static func _walk(root: String, rel: String, own_library: String, depth: int, out: Array[Array],
		report: Callable, stop: Callable) -> void:
	if depth > MAX_DEPTH or (stop.is_valid() and stop.call()):
		return
	var here: String = root if rel == "" else root.path_join(rel)
	if _normal(here).nocasecmp_to(own_library) == 0:
		return  # la libreria di Ritmo4K non è mai un'origine
	var da: DirAccess = DirAccess.open(here)
	if da == null:
		return
	var files: PackedStringArray = da.get_files()
	var is_set: bool = false
	for f in files:
		if f.get_extension().to_lower() == "osu":
			is_set = true
			break
	if is_set:
		out.append([rel, files])
		if report.is_valid():
			report.call("Ricerca delle cartelle", out.size(), 0, rel, 0)
		if rel != "":
			return
	for d in da.get_directories():
		_walk(root, d if rel == "" else rel + "/" + d, own_library, depth + 1, out, report, stop)


## Voce per una cartella, {} se non ha chart 4K.
static func _read_set(dir: String, names: PackedStringArray) -> Dictionary:
	var by_lower: Dictionary = {}
	for n in names:
		by_lower[n.to_lower()] = n
	var media: Dictionary = {}  # percorso relativo -> [origine, relativo, byte]
	var charts: Array[Array] = []
	var missing: PackedStringArray = PackedStringArray()
	var entry: Dictionary = {}
	for n in names:
		if n.get_extension().to_lower() != "osu":
			continue
		var path: String = dir.path_join(n)
		var b: BeatmapData = OsuParser.parse_file_report(path, true, {})
		if b == null:
			continue
		if entry.is_empty():
			entry = {"kind": "osu", "source": dir, "title": b.display_title(), "artist": b.display_artist()}
		var audio: String = _resolve(dir, b.audio_filename, by_lower)
		if audio == "":
			var label: String = b.audio_filename if b.audio_filename != "" else "non indicato"
			if not missing.has(label):
				missing.append(label)
			continue
		# Si conserva il nome scritto nella chart: funziona anche dove le maiuscole contano.
		_add_media(media, audio, b.audio_filename)
		var image: String = _resolve(dir, b.background_filename, by_lower)
		if image != "":
			_add_media(media, image, b.background_filename)
		charts.append([path, n, FileAccess.get_size(path)])
	if entry.is_empty():
		return {}
	var files: Array = media.values()
	files.append_array(charts)
	entry["files"] = files
	entry["charts"] = charts.size()
	entry["missing"] = missing
	return entry


static func _add_media(media: Dictionary, source: String, declared: String) -> void:
	var rel: String = _relative(declared)
	if not media.has(rel):
		media[rel] = [source, rel, FileAccess.get_size(source)]


## Percorso dichiarato in una chart, ripulito. "" se è vuoto o esce dalla cartella del set.
static func _relative(declared: String) -> String:
	var rel: String = declared.replace("\\", "/")
	if rel.begins_with("/") or rel.contains(":"):
		return ""
	var parts: PackedStringArray = PackedStringArray()
	for p in rel.split("/", false):
		if p == "..":
			return ""
		if p != ".":
			parts.append(p)
	return "/".join(parts)


## File vero indicato da una chart, senza distinguere le maiuscole ("" se non c'è).
static func _resolve(dir: String, declared: String, by_lower: Dictionary) -> String:
	var rel: String = _relative(declared)
	if rel == "":
		return ""
	var parts: PackedStringArray = rel.split("/")
	if parts.size() == 1:
		return dir.path_join(by_lower[rel.to_lower()]) if by_lower.has(rel.to_lower()) else ""
	var here: String = dir
	for i in parts.size():
		var last: bool = i == parts.size() - 1
		var match_name: String = ""
		for n in (DirAccess.get_files_at(here) if last else DirAccess.get_directories_at(here)):
			if n.nocasecmp_to(parts[i]) == 0:
				match_name = n
				break
		if match_name == "":
			return ""
		here = here.path_join(match_name)
	return here


## Nome della cartella di destinazione, lo stesso che darebbe un .osz. Se due set ne avrebbero uno
## uguale, chi non lo porta già sul disco prende un codice ricavato dal percorso: è stabile, quindi
## reimportare ritrova la stessa cartella.
static func _name_sets(sets: Array[Dictionary]) -> void:
	var uses: Dictionary = {}
	for entry in sets:
		entry["name"] = OszImporter.sanitize_name(String(entry["rel"]).replace("/", " - "))
		var key: String = String(entry["name"]).to_lower()
		uses[key] = int(uses.get(key, 0)) + 1
	for entry in sets:
		if int(uses[String(entry["name"]).to_lower()]) > 1 and entry["rel"] != entry["name"]:
			entry["name"] = "%s [%s]" % [entry["name"], String(entry["rel"]).sha256_text().left(8)]


static func _compare(entry: Dictionary, songs_root: String) -> void:
	var dest: String = songs_root.path_join(entry["name"])
	var exists: bool = DirAccess.dir_exists_absolute(dest)
	var total: int = 0
	var pending: int = 0
	var changed: int = 0
	for file: Array in entry["files"]:
		total += int(file[2])
		var target: String = dest.path_join(file[1])
		if not exists or not FileAccess.file_exists(target) or FileAccess.get_size(target) != int(file[2]):
			pending += int(file[2])
			changed += 1
	entry["bytes"] = total
	entry["pending"] = pending
	entry["status"] = Status.NEW if not exists else (Status.UPDATE if changed > 0 else Status.PRESENT)


## Le chart si confrontano per contenuto (sono piccole e cambiano spesso a parità di peso),
## audio e immagini per dimensione.
static func _is_same(source: String, target: String) -> bool:
	if not FileAccess.file_exists(target) or FileAccess.get_size(target) != FileAccess.get_size(source):
		return false
	if source.get_extension().to_lower() != "osu":
		return true
	return FileAccess.get_file_as_bytes(source) == FileAccess.get_file_as_bytes(target)


## Copia a blocchi, così un audio grande non sta mai tutto in memoria. "" se riesce.
static func _copy(source: String, target: String) -> String:
	var input := FileAccess.open(source, FileAccess.READ)
	if input == null:
		return "Impossibile leggere: " + source.get_file()
	# Nome corto e fisso: aggiungere ".part" a un nome già lungo supererebbe il limite del disco.
	var part: String = target.get_base_dir().path_join("copia.part")
	var output := FileAccess.open(part, FileAccess.WRITE)
	if output == null:
		return "Impossibile scrivere: " + target.get_file()
	var left: int = input.get_length()
	while left > 0:
		var buffer: PackedByteArray = input.get_buffer(mini(BLOCK, left))
		if buffer.is_empty() or not output.store_buffer(buffer):
			output.close()
			DirAccess.remove_absolute(part)
			return "Copia non riuscita: " + source.get_file()
		left -= buffer.size()
	output.close()
	if FileAccess.get_size(part) != input.get_length():  # disco pieno durante la chiusura
		DirAccess.remove_absolute(part)
		return "Copia non riuscita: " + source.get_file()
	if DirAccess.rename_absolute(part, target) != OK:
		DirAccess.remove_absolute(part)
		return "Impossibile scrivere: " + target.get_file()
	return ""
