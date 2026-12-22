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


## Firma "veloce" della cartella: md5 dell'elenco dei nomi dei file e del contenuto di skin.ini.
## Cambia se un file viene aggiunto, tolto o rinominato, o se skin.ini cambia. Le modifiche alle
## immagini USATE le controlla file_times() (date di modifica), che il manifest conserva: così
## non si interrogano le centinaia di file inutili (suoni, elementi di altre modalità) che molte
## skin contengono. Ogni interrogazione del disco costa ~0,2 ms su Windows.
static func signature(index: Dictionary) -> String:
	var keys: Array = index.keys()
	keys.sort()
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_MD5)
	ctx.update("\n".join(PackedStringArray(keys)).to_utf8_buffer())
	if index.has("skin.ini"):
		ctx.update(FileAccess.get_file_as_bytes(index["skin.ini"]))
	return ctx.finish().hex_encode()


## Date di modifica dei file (in parallelo se sono tanti). paths e risultato hanno lo stesso ordine.
static func file_times(paths: PackedStringArray) -> PackedInt64Array:
	var q := _TimeQuery.new()
	q.paths = paths
	for i in paths.size():
		q.slots.append(_Slot.new())
	if paths.size() > 16:
		var id: int = WorkerThreadPool.add_group_task(q.query, paths.size(), -1, true, "Skin: date dei file")
		WorkerThreadPool.wait_for_group_task_completion(id)
	else:
		for i in paths.size():
			q.query(i)
	var out := PackedInt64Array()
	for s in q.slots:
		out.append((s as _Slot).value)
	return out


## Ogni compito parallelo scrive solo nel PROPRIO oggetto: l'array viene soltanto letto, così
## nessun thread modifica una struttura condivisa.
class _Slot:
	extends RefCounted
	var value: int = 0


class _TimeQuery:
	extends RefCounted
	var paths: PackedStringArray = PackedStringArray()
	var slots: Array[_Slot] = []

	func query(i: int) -> void:
		slots[i].value = FileAccess.get_modified_time(paths[i])


## Cartella di lavoro delle importazioni, accanto a quella delle skin (non dentro): nessun nome
## di skin valido può coincidere con una cartella temporanea e l'elenco delle skin non la vede.
static func staging_root(skins_root: String) -> String:
	return skins_root.trim_suffix("/") + "_import"


## Installa un .osk in dest sostituendo la skin con lo stesso nome. Si estrae in una cartella
## temporanea e si sostituisce quella installata solo se OGNI file è stato scritto: estraendo
## sopra la skin vecchia i suoi file (e un suo skin.ini alla radice) resterebbero mescolati ai
## nuovi. La skin vecchia viene spostata in una copia di riserva e ripristinata se lo
## spostamento della nuova non riesce: un errore non lascia l'utente senza skin.
static func install_osk(zip_path: String, dest: String, progress: Callable = Callable()) -> bool:
	var work: String = staging_root(dest.get_base_dir())
	var stamp: String = "%s-%d" % [dest.get_file(), Time.get_ticks_usec()]
	var staging: String = work.path_join(stamp)
	var backup: String = work.path_join(stamp + "-vecchia")
	DirAccess.make_dir_recursive_absolute(work)
	DirAccess.make_dir_recursive_absolute(dest.get_base_dir())
	if not extract_osk(zip_path, staging, progress, true):
		SkinCache.remove_dir(staging)
		return false
	var had_old: bool = DirAccess.dir_exists_absolute(dest)
	if had_old and DirAccess.rename_absolute(dest, backup) != OK:
		SkinCache.remove_dir(staging)
		return false
	if DirAccess.rename_absolute(staging, dest) != OK:
		if had_old:
			DirAccess.rename_absolute(backup, dest)
		SkinCache.remove_dir(staging)
		return false
	SkinCache.remove_dir(backup)
	return true


## Estrae un archivio .osk (zip) in dest. progress(done, total) viene chiamato dopo ogni file
## (dal thread che esegue l'estrazione). Percorsi pericolosi ("..", assoluti) vengono saltati.
## Restituisce true se l'archivio è stato aperto ed è stato estratto almeno un file; con strict
## anche se ogni file ammesso è stato scritto per intero (installazione che sostituisce una skin).
static func extract_osk(zip_path: String, dest: String, progress: Callable = Callable(), strict: bool = false) -> bool:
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
		var ok: bool = f != null and f.store_buffer(data)
		if f != null:
			f.close()
		if ok:
			written += 1
		elif strict:
			zip.close()
			return false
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
