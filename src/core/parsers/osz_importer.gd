## Importa un pacchetto .osz (zip con .osu, audio, sfondi) in una cartella della libreria.
## Interfaccia CONGELATA. Proprietario: Agent A (versione base dell'Orchestrator).
class_name OszImporter
extends RefCounted

static var last_error: String = ""


## Estrae zip_path in songs_root/<nome pulito>/ e restituisce la cartella creata, "" se fallisce.
## Stessa funzione per gli .osk delle skin (destinazione diversa), vedi extract_zip().
static func import_osz(zip_path: String, songs_root: String = "user://songs") -> String:
	var name: String = sanitize_name(zip_path.get_file().get_basename())
	var dest: String = songs_root.path_join(name)
	if not extract_zip(zip_path, dest):
		return ""
	return dest


## Estrae tutto lo zip in dest. Rifiuta percorsi con ".." (zip slip).
static func extract_zip(zip_path: String, dest: String) -> bool:
	last_error = ""
	var zip := ZIPReader.new()
	if zip.open(zip_path) != OK:
		last_error = "Impossibile aprire l'archivio: " + zip_path
		return false
	DirAccess.make_dir_recursive_absolute(dest)
	for f in zip.get_files():
		if f.ends_with("/"):
			continue
		var rel: String = f.replace("\\", "/")
		if rel.begins_with("/") or ".." in rel.split("/"):
			push_warning("[OszImporter] percorso sospetto saltato: " + f)
			continue
		var out_path: String = dest.path_join(rel)
		DirAccess.make_dir_recursive_absolute(out_path.get_base_dir())
		var fa := FileAccess.open(out_path, FileAccess.WRITE)
		if fa == null:
			last_error = "Impossibile scrivere: " + out_path
			zip.close()
			return false
		fa.store_buffer(zip.read_file(f))
		fa.close()
	zip.close()
	return true


static func sanitize_name(n: String) -> String:
	var out: String = ""
	for ch in n:
		out += ch if not ch in "<>:\"/\\|?*" else "_"
	return out.strip_edges().left(120)
