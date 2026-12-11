## Accesso ai file di una skin: indice case-insensitive, firma della cartella (per la cache),
## estrazione sicura dei .osk con avanzamento.
class_name SkinFiles
extends RefCounted

## Profondità massima delle sottocartelle indicizzate.
const MAX_DEPTH := 4


## Tutti i file della skin: percorso relativo minuscolo (con "/") -> percorso reale.
## Serve perché su Android/Linux "Mania-Note1.PNG" e "mania-note1.png" sono file diversi,
## mentre skin.ini e i nomi standard non distinguono le maiuscole.
static func build_index(folder: String, max_depth: int = MAX_DEPTH) -> Dictionary:
	var out: Dictionary = {}
	_index_dir(folder, "", out, max_depth)
	return out


static func _index_dir(base: String, rel: String, out: Dictionary, depth: int) -> void:
	var dir: String = base.path_join(rel) if rel != "" else base
	for f in DirAccess.get_files_at(dir):
		var r: String = rel.path_join(f) if rel != "" else f
		out[r.to_lower()] = dir.path_join(f)
	if depth <= 0:
		return
	for d in DirAccess.get_directories_at(dir):
		_index_dir(base, rel.path_join(d) if rel != "" else d, out, depth - 1)


## Cartella che contiene davvero la skin: alcuni .osk hanno una sola sottocartella con dentro
## skin.ini. Restituisce folder stessa se non serve scendere.
static func find_skin_root(folder: String) -> String:
	if not DirAccess.dir_exists_absolute(folder):
		return folder
	for f in DirAccess.get_files_at(folder):
		if f.to_lower() == "skin.ini":
			return folder
	var subs: PackedStringArray = DirAccess.get_directories_at(folder)
	if subs.size() == 1:
		var sub: String = folder.path_join(subs[0])
		for f in DirAccess.get_files_at(sub):
			if f.to_lower() == "skin.ini":
				return sub
	return folder


## Firma della cartella: md5 dei percorsi relativi e delle date di modifica (niente lettura dei
## file, quindi veloce anche con centinaia di immagini). Cambia se un file viene aggiunto,
## tolto, rinominato o modificato.
static func signature(index: Dictionary) -> String:
	var keys: Array = index.keys()
	keys.sort()
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_MD5)
	for k in keys:
		var path: String = index[k]
		ctx.update(("%s|%d\n" % [k, FileAccess.get_modified_time(path)]).to_utf8_buffer())
	return ctx.finish().hex_encode()


## Estrae un archivio .osk (zip) in dest. progress(done, total) viene chiamato dopo ogni file
## (dal thread che esegue l'estrazione). Percorsi pericolosi ("..", assoluti) vengono saltati.
## Restituisce true se l'archivio è stato aperto ed è stato estratto almeno un file.
static func extract_osk(zip_path: String, dest: String, progress: Callable = Callable()) -> bool:
	var zip := ZIPReader.new()
	if zip.open(zip_path) != OK:
		return false
	var files: PackedStringArray = zip.get_files()
	DirAccess.make_dir_recursive_absolute(dest)
	var written: int = 0
	for i in files.size():
		var rel: String = files[i].replace("\\", "/")
		if rel.ends_with("/") or not is_safe_relative(rel):
			if progress.is_valid():
				progress.call(i + 1, files.size())
			continue
		var out_path: String = dest.path_join(rel)
		DirAccess.make_dir_recursive_absolute(out_path.get_base_dir())
		var data: PackedByteArray = zip.read_file(files[i])
		var f := FileAccess.open(out_path, FileAccess.WRITE)
		if f != null:
			f.store_buffer(data)
			f.close()
			written += 1
		if progress.is_valid():
			progress.call(i + 1, files.size())
	zip.close()
	return written > 0


## True se rel è un percorso relativo che resta dentro la cartella di destinazione.
static func is_safe_relative(rel: String) -> bool:
	if rel == "" or rel.begins_with("/") or rel.contains(":"):
		return false
	for part in rel.split("/"):
		if part == "..":
			return false
	return true
