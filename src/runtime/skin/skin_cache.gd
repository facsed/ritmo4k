## Cache su disco delle skin compilate: user://skin_cache/<id>_v<schema>/ con manifest.json e
## una pagina atlas per file.
##
## Formato delle pagine (page_N.bin): invece di .res/.png usiamo un file binario minimo
## (intestazione + pixel grezzi compressi con zstd). Motivi:
## - si scrive e si legge in modo sicuro da un thread di WorkerThreadPool (solo FileAccess);
## - conserva mipmap e formati compressi (ETC2/ASTC), che il PNG perderebbe;
## - la lettura è una decompressione zstd + Image.create_from_data, senza decodifica PNG.
## La cache è valida se schema, firma della cartella e opzioni coincidono.
class_name SkinCache
extends RefCounted

const MAGIC := "R4KA"
const PAGE_VERSION := 1

## Cartella radice della cache (i test la cambiano per non toccare quella dell'utente).
static var root: String = "user://skin_cache"


## Identificatore della skin: nome della cartella ripulito + 8 caratteri dell'md5 del percorso
## (due cartelle con lo stesso nome in posti diversi non si scontrano).
static func skin_id(folder: String) -> String:
	var base: String = folder.trim_suffix("/").get_file()
	var clean: String = ""
	for ch in base:
		clean += ch if (ch.is_valid_identifier() or ch.is_valid_int() or ch == "-") else "_"
	if clean == "":
		clean = "skin"
	return clean.left(40) + "_" + folder.md5_text().left(8)


static func dir_for(id: String) -> String:
	return root.path_join("%s_v%d" % [id, SkinManifest.SCHEMA])


static func manifest_path(dir: String) -> String:
	return dir.path_join("manifest.json")


## Manifest salvato in dir, o null se manca o è illeggibile.
static func load_manifest(dir: String) -> SkinManifest:
	var path: String = manifest_path(dir)
	if not FileAccess.file_exists(path):
		return null
	return SkinManifest.from_json(FileAccess.get_file_as_string(path))


## La cache corrisponde alla cartella (firma dei nomi + date dei file usati) e alle opzioni attuali?
static func is_valid(m: SkinManifest, signature: String, options: Dictionary, dir: String, index: Dictionary) -> bool:
	if m == null or m.schema != SkinManifest.SCHEMA or m.signature != signature:
		return false
	if JSON.stringify(m.options) != JSON.stringify(_normalized(options)):
		return false
	for p in m.pages:
		if not FileAccess.file_exists(dir.path_join(str(p.get("file", "")))):
			return false
	var rels: Array = m.file_times.keys()
	var paths := PackedStringArray()
	for rel in rels:
		if not index.has(rel):
			return false
		paths.append(index[rel])
	var times: PackedInt64Array = SkinFiles.file_times(paths)
	for i in rels.size():
		if times[i] != int(m.file_times[rels[i]]):
			return false
	return true


## Le opzioni passano per JSON prima del confronto (i numeri diventano float).
static func _normalized(options: Dictionary) -> Dictionary:
	var v: Variant = JSON.parse_string(JSON.stringify(options))
	return v if v is Dictionary else {}


static func save_manifest(dir: String, m: SkinManifest) -> bool:
	DirAccess.make_dir_recursive_absolute(dir)
	m.options = _normalized(m.options)
	var f := FileAccess.open(manifest_path(dir), FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(m.to_json())
	f.close()
	return true


## Scrive un'immagine (anche con mipmap o compressa) nel formato page_N.bin.
static func save_page(path: String, img: Image) -> bool:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return false
	var data: PackedByteArray = img.get_data()
	f.store_buffer(MAGIC.to_ascii_buffer())
	f.store_32(PAGE_VERSION)
	f.store_32(img.get_width())
	f.store_32(img.get_height())
	f.store_32(img.get_format())
	f.store_8(1 if img.has_mipmaps() else 0)
	f.store_32(data.size())
	var packed: PackedByteArray = data.compress(FileAccess.COMPRESSION_ZSTD)
	f.store_32(packed.size())
	f.store_buffer(packed)
	f.close()
	return true


## Legge una pagina salvata con save_page. null se il file manca o è rovinato.
static func load_page(path: String) -> Image:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return null
	if f.get_buffer(4).get_string_from_ascii() != MAGIC or f.get_32() != PAGE_VERSION:
		return null
	var w: int = f.get_32()
	var h: int = f.get_32()
	var fmt: int = f.get_32()
	var mips: bool = f.get_8() == 1
	var raw_size: int = f.get_32()
	var packed_size: int = f.get_32()
	var packed: PackedByteArray = f.get_buffer(packed_size)
	f.close()
	if packed.size() != packed_size or w <= 0 or h <= 0:
		return null
	var data: PackedByteArray = packed.decompress(raw_size, FileAccess.COMPRESSION_ZSTD)
	if data.size() != raw_size:
		return null
	return Image.create_from_data(w, h, mips, fmt as Image.Format, data)


## Cancella una cartella di cache (ricorsivamente).
static func remove_dir(dir: String) -> void:
	if not DirAccess.dir_exists_absolute(dir):
		return
	for f in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(f))
	for d in DirAccess.get_directories_at(dir):
		remove_dir(dir.path_join(d))
	DirAccess.remove_absolute(dir)
