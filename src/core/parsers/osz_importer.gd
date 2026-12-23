## Importa un pacchetto .osz (zip con .osu, audio, sfondi) in una cartella della libreria.
## Interfaccia CONGELATA (import_osz, extract_zip, sanitize_name). Proprietario: Agent A.
##
## Robustezza:
## - zip slip: si rifiutano percorsi assoluti, con lettera di unità ("C:") o con ".." (file saltato);
## - cartella già esistente: si aggiunge un suffisso " (2)", " (3)", ... invece di sovrascrivere;
## - .osz "piatto" (file nella radice, il caso normale) o con un'unica cartella che contiene tutto:
##   in quel caso la cartella interna viene tolta, così i .osu stanno direttamente in songs/<nome>/;
## - un .osz senza nessun .osu viene rifiutato (non si crea niente).
class_name OszImporter
extends RefCounted

## Lunghezza massima di un nome di file: 255 byte su Android e Linux (su Windows 255 caratteri).
const MAX_FILE_NAME_BYTES := 255

static var last_error: String = ""


## Estrae zip_path in songs_root/<nome pulito>/ e restituisce la cartella creata, "" se fallisce.
## Stessa funzione per gli .osk delle skin (destinazione diversa), vedi extract_zip().
static func import_osz(zip_path: String, songs_root: String = "user://songs", report: Callable = Callable()) -> String:
	last_error = ""
	var zip := ZIPReader.new()
	if zip.open(zip_path) != OK:
		last_error = "Impossibile aprire l'archivio: " + zip_path
		return ""
	var has_osu: bool = false
	var playable: bool = false
	var reason: String = ""
	for f in zip.get_files():
		if f.get_extension().to_lower() != "osu":
			continue
		has_osu = true
		# Conta solo ciò che l'estrazione scriverà davvero: i percorsi sospetti vengono saltati.
		if safe_relative_path(f) == "":
			reason = "percorso rifiutato: " + f
			continue
		# Lettura completa, come farà la libreria: le sole intestazioni lascerebbero passare
		# mappe senza oggetti validi. Il report locale evita lo stato statico condiviso
		# con le altre letture nei thread (anteprime, scansione).
		var parse_report: Dictionary = {}
		if OsuParser.parse_text_report(zip.read_file(f).get_string_from_utf8(), "", false, parse_report) != null:
			playable = true
			break
		reason = str(parse_report.get("error", ""))
	zip.close()
	if not has_osu:
		last_error = "L'archivio non contiene mappe (.osu): " + zip_path.get_file()
		return ""
	if not playable:
		last_error = "Nessuna mappa giocabile (solo 4K) in %s: %s" % [zip_path.get_file(), reason]
		return ""
	DirAccess.make_dir_recursive_absolute(songs_root)
	var dest: String = unique_folder(songs_root, sanitize_name(zip_path.get_file().get_basename()))
	if not extract_zip(zip_path, dest, report):
		return ""
	return dest


## Estrae tutto lo zip in dest. Rifiuta i percorsi pericolosi (zip slip) saltandoli.
## Se tutti i file stanno sotto un'unica cartella, quella cartella viene tolta.
static func extract_zip(zip_path: String, dest: String, report: Callable = Callable()) -> bool:
	last_error = ""
	var zip := ZIPReader.new()
	if zip.open(zip_path) != OK:
		last_error = "Impossibile aprire l'archivio: " + zip_path
		return false
	var files: PackedStringArray = zip.get_files()
	var strip: String = _common_root_folder(files)
	DirAccess.make_dir_recursive_absolute(dest)
	var written: int = 0
	var bytes := 0
	for f in files:
		if f.ends_with("/") or f.ends_with("\\"):
			continue
		var rel: String = safe_relative_path(f)
		if rel == "":
			push_warning("[OszImporter] percorso sospetto saltato: " + f)
			continue
		if strip != "":
			rel = rel.trim_prefix(strip + "/")
		var out_path: String = dest.path_join(rel)
		DirAccess.make_dir_recursive_absolute(out_path.get_base_dir())
		var fa := FileAccess.open(out_path, FileAccess.WRITE)
		if fa == null:
			last_error = "Impossibile scrivere: " + out_path
			zip.close()
			return false
		var buffer := zip.read_file(f)
		if not fa.store_buffer(buffer):
			last_error = "Scrittura non riuscita: " + rel
			fa.close()
			zip.close()
			return false
		bytes += buffer.size()
		fa.close()
		written += 1
		if report.is_valid():
			report.call("Estrazione", written, files.size(), rel, bytes)
	zip.close()
	if written == 0:
		last_error = "Archivio vuoto: " + zip_path.get_file()
		return false
	return true


## Percorso relativo "pulito" di una voce dello zip, "" se pericoloso (assoluto, unità, "..").
static func safe_relative_path(entry: String) -> String:
	var rel: String = entry.replace("\\", "/")
	if rel.begins_with("/"):
		return ""
	# lettera di unità Windows ("C:/...") o URL tipo "res://": il primo pezzo contiene ":"
	if rel.get_slice("/", 0).contains(":"):
		return ""
	var parts: PackedStringArray = []
	for p in rel.split("/"):
		if p == "" or p == ".":
			continue
		if p == "..":
			return ""
		parts.append(p)
	# I nomi dei file si conservano interi: le chart indicano audio e sfondo per nome.
	var is_folder: bool = rel.ends_with("/")
	for i in parts.size():
		var is_file: bool = i == parts.size() - 1 and not is_folder
		parts[i] = _sanitize_file_name(parts[i]) if is_file else sanitize_name(parts[i])
	return "/".join(parts)


## Nome di file valido. Si accorcia solo oltre il limite dei dischi: resta l'estensione, e un
## codice ricavato dal nome intero tiene distinte le difficoltà che iniziano allo stesso modo.
static func _sanitize_file_name(n: String) -> String:
	var clean: String = _valid_name(n)
	if clean.to_utf8_buffer().size() <= MAX_FILE_NAME_BYTES:
		return clean
	var ext: String = clean.get_extension().left(10)
	var tail: String = " " + clean.sha256_text().left(8) + ("." + ext if ext != "" else "")
	var room: int = MAX_FILE_NAME_BYTES - tail.to_utf8_buffer().size()
	var stem: String = clean.get_basename().left(room)
	while stem.to_utf8_buffer().size() > room:
		stem = stem.left(stem.length() - 1)
	return stem + tail


## Nome di cartella valido su tutti i sistemi, al massimo 120 caratteri. Mai vuoto.
static func sanitize_name(n: String) -> String:
	return _valid_name(n, 120)


## Toglie caratteri vietati, punti finali e nomi riservati di Windows come CON o NUL.
static func _valid_name(n: String, limit: int = -1) -> String:
	var out: String = ""
	for ch in n:
		var code: int = ch.unicode_at(0)
		out += "_" if (ch in "<>:\"/\\|?*" or code < 32) else ch
	out = out.strip_edges()
	while out.ends_with("."):
		out = out.left(out.length() - 1).strip_edges()
	if limit > 0:
		out = out.left(limit)
	if out.get_basename().to_upper() in ["CON", "PRN", "AUX", "NUL", "COM1", "COM2", "COM3", "COM4", "LPT1", "LPT2", "LPT3"]:
		out = "_" + out
	return out if out != "" else "mappa"


## Cartella libera dentro root: "nome", poi "nome (2)", "nome (3)", ...
static func unique_folder(root: String, folder_name: String) -> String:
	var candidate: String = root.path_join(folder_name)
	var n: int = 2
	while DirAccess.dir_exists_absolute(candidate) or FileAccess.file_exists(candidate):
		candidate = root.path_join("%s (%d)" % [folder_name, n])
		n += 1
	return candidate


## Se tutte le voci stanno sotto la stessa cartella di primo livello e nessun file è nella radice,
## restituisce il nome di quella cartella (già pulito), altrimenti "".
static func _common_root_folder(files: PackedStringArray) -> String:
	var root: String = ""
	for f in files:
		var rel: String = safe_relative_path(f)
		if rel == "":
			continue
		var slash: int = rel.find("/")
		var is_dir_entry: bool = f.ends_with("/") or f.ends_with("\\")
		if slash < 0:
			if is_dir_entry:
				# voce "cartella/" da sola
				if root == "":
					root = rel
				elif root != rel:
					return ""
				continue
			return ""  # un file nella radice: niente da togliere
		var first: String = rel.substr(0, slash)
		if root == "":
			root = first
		elif root != first:
			return ""
	return root
