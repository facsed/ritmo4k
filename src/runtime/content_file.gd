## File scelti con il selettore di Android. Il sistema non restituisce un percorso ma un indirizzo
## "content://": FileAccess lo legge, mentre nome ed estensione vanno chiesti a parte e gli
## importatori ne hanno bisogno. Qui il file si copia in una cartella temporanea con il nome giusto.
class_name ContentFile
extends RefCounted

const TEMP_ROOT := "user://import_tmp"
const EXTENSIONS: Array[String] = ["osz", "osk", "zip"]
const CHUNK := 1048576


static func is_content(path: String) -> bool:
	return path.begins_with("content://")


## Nome mostrato dal sistema ("canzone.osz"). Da chiamare sul thread principale (usa Java).
static func display_name(uri: String) -> String:
	if Engine.has_singleton("AndroidRuntime"):
		var context: Variant = Engine.get_singleton("AndroidRuntime").call("getApplicationContext")
		var uri_class: JavaClass = JavaClassWrapper.wrap("android.net.Uri")
		var document_class: JavaClass = JavaClassWrapper.wrap("androidx.documentfile.provider.DocumentFile")
		if context != null and uri_class != null and document_class != null:
			var document: Variant = document_class.call("fromSingleUri", context, uri_class.call("parse", uri))
			var found: Variant = document.call("getName") if document != null else null
			if JavaClassWrapper.get_exception() == null and found != null and str(found) != "":
				return str(found)
	return name_from_uri(uri)


## Ripiego senza Java: molti indirizzi finiscono con il percorso ("…/primary%3ADownload%2Fa.osz").
static func name_from_uri(uri: String) -> String:
	return uri.get_slice("#", 0).get_slice("?", 0).uri_decode().get_file().get_slice(":", 0)


## Nome sicuro per la copia. Alcuni browser salvano "canzone.osz.zip": conta l'estensione interna.
static func clean_name(shown: String) -> String:
	var name: String = shown
	if name.get_extension().to_lower() == "zip" and name.get_basename().get_extension().to_lower() in ["osz", "osk"]:
		name = name.get_basename()
	var ext: String = name.get_extension().to_lower()
	var base: String = OszImporter.sanitize_name(name.get_basename() if ext in EXTENSIONS else name)
	if base == "":
		base = "file"
	return base + "." + ext if ext in EXTENSIONS else base


## Copia in dest_dir e restituisce {"path": String, "error": String}. Può girare su un thread.
static func fetch(source: String, shown: String, dest_dir: String, report: Callable = Callable()) -> Dictionary:
	var input := FileAccess.open(source, FileAccess.READ)
	if input == null:
		return {"path": "", "error": "File non leggibile. Sceglilo di nuovo."}
	DirAccess.make_dir_recursive_absolute(dest_dir)
	var dest: String = dest_dir.path_join(clean_name(shown))
	var output := FileAccess.open(dest, FileAccess.WRITE)
	if output == null:
		return {"path": "", "error": "Copia non riuscita: spazio esaurito?"}
	var total: int = input.get_length()
	var done: int = 0
	while done < total:
		var data: PackedByteArray = input.get_buffer(mini(CHUNK, total - done))
		if data.is_empty() or not output.store_buffer(data):
			output.close()
			discard(dest)
			return {"path": "", "error": "Copia interrotta. Controlla lo spazio libero e riprova."}
		done += data.size()
		if report.is_valid():
			report.call("Copia del file", 0, 0, shown, done)
	input.close()
	output.close()
	var ext: String = archive_kind(dest)
	if ext == "":
		discard(dest)
		return {"path": "", "error": "Non è una mappa .osz, un pack .zip o una skin .osk"}
	if dest.get_extension() != ext:
		var base: String = dest.get_basename() if dest.get_extension() in EXTENSIONS else dest
		var renamed: String = base + "." + ext
		if DirAccess.rename_absolute(dest, renamed) != OK:
			return {"path": "", "error": "Copia non riuscita"}
		dest = renamed
	return {"path": dest, "error": ""}


## Tipo di archivio: vale l'estensione .osz/.osk, altrimenti decide il contenuto. "" = non è per noi.
static func archive_kind(path: String) -> String:
	var ext: String = path.get_extension().to_lower()
	if ext in ["osz", "osk"]:
		return ext
	var zip := ZIPReader.new()
	if zip.open(path) != OK:
		return "zip" if ext == "zip" else ""
	var has_osu: bool = false
	var has_stepmania: bool = false
	var has_skin: bool = false
	for entry: String in zip.get_files():
		var kind: String = entry.get_extension().to_lower()
		has_osu = has_osu or kind == "osu"
		has_stepmania = has_stepmania or kind in ["sm", "ssc"]
		has_skin = has_skin or entry.get_file().to_lower() == "skin.ini"
	zip.close()
	if has_stepmania:
		return "zip"
	if has_osu:
		return "zip" if ext == "zip" else "osz"
	if has_skin:
		return "osk"
	return ext if ext == "zip" else ""


## Cancella la copia temporanea e la sua cartella. Fuori da TEMP_ROOT non tocca nulla.
static func discard(path: String) -> void:
	if not path.begins_with(TEMP_ROOT + "/"):
		return
	DirAccess.remove_absolute(path)
	DirAccess.remove_absolute(path.get_base_dir())


## Copie rimaste da una chiusura improvvisa.
static func clear_temp() -> void:
	if not DirAccess.dir_exists_absolute(TEMP_ROOT):
		return
	for dir: String in DirAccess.get_directories_at(TEMP_ROOT):
		for file: String in DirAccess.get_files_at(TEMP_ROOT.path_join(dir)):
			DirAccess.remove_absolute(TEMP_ROOT.path_join(dir).path_join(file))
		DirAccess.remove_absolute(TEMP_ROOT.path_join(dir))
