## Decode e riduzione nel worker. Solo la UI crea ImageTexture.
extends RefCounted

const CACHE_DIR := "user://resonance_thumbs"
# Indirizzamento diretto. 512 slot da 384 KiB al massimo, comprese le firme.
const SLOTS := 512
const MAX_ENTRY := 384 * 1024
## Oltre questo lato la copertina non passa dal disco: pesa troppo e si legge comunque in fretta.
const MAX_DISK_EDGE := 1024
const MAX_SOURCE := 32 * 1024 * 1024
const MAX_PIXELS := 24_000_000
static var _disk := Mutex.new()
## Lato delle copertine del carosello su questo schermo: lo precisa LibraryStrip, 0 = non ancora noto.
static var strip_edge := 0

var path: String
var edge: int
## Solo il quadrato centrale, quello che il carosello mostra: tutti i pixel letti servono.
var square: bool
var image: Image
var task := -1
var disk_hit := false


func _init(source: String, side: int = 256, crop: bool = false) -> void:
	path = source
	square = crop
	edge = clampi(side, 1, 2048)


func start() -> void:
	task = WorkerThreadPool.add_task(_run, false, "Miniatura")


func is_done() -> bool:
	return task < 0 or WorkerThreadPool.is_task_completed(task)


func collect() -> void:
	if task >= 0:
		WorkerThreadPool.wait_for_task_completion(task)
		task = -1


func _run() -> void:
	var real := AudioLoader._find_case_insensitive(path)
	if real.is_empty():
		return
	var file := FileAccess.open(real, FileAccess.READ)
	if file == null or file.get_length() > MAX_SOURCE:
		return
	var key := ("%s|%d|%d|%d%s" % [real, FileAccess.get_modified_time(real), file.get_length(), edge, "|q" if square else ""]).sha256_text()
	var slot := CACHE_DIR.path_join("%d.bin" % (key.hash() % SLOTS))
	var on_disk := edge <= MAX_DISK_EDGE
	var cached := PackedByteArray()
	if on_disk:
		_disk.lock()
		cached = _read(slot, key)
		_disk.unlock()
	if not cached.is_empty():
		image = Image.new()
		if image.load_webp_from_buffer(cached) == OK and maxi(image.get_width(), image.get_height()) <= edge:
			disk_hit = true
			_finish()
			return
		image = null
	if real.get_extension().to_lower() == "png" and file.get_length() >= 24:
		file.big_endian = true
		file.seek(16)
		var width := file.get_32()
		var height := file.get_32()
		if width > MAX_PIXELS or height > MAX_PIXELS or width * height > MAX_PIXELS:
			return
	file.close()
	image = Image.load_from_file(real)
	if image == null or image.is_empty() or image.get_width() * image.get_height() > MAX_PIXELS:
		image = null
		return
	if square:
		var side := mini(image.get_width(), image.get_height())
		image = image.get_region(Rect2i((image.get_size() - Vector2i.ONE * side) / 2, Vector2i.ONE * side))
	var ratio := float(edge) / maxi(image.get_width(), image.get_height())
	if ratio < 1.0:
		image.resize(maxi(1, roundi(image.get_width() * ratio)), maxi(1, roundi(image.get_height() * ratio)), Image.INTERPOLATE_LANCZOS)
	var data := image.save_webp_to_buffer(true, 0.92) if on_disk else PackedByteArray()
	_finish()
	if data.is_empty() or data.size() + 64 > MAX_ENTRY:
		return
	_disk.lock()
	_write(slot, key, data)
	_disk.unlock()


## La scheda grafica vuole RGBA: convertire qui evita di farlo nel thread del gioco.
func _finish() -> void:
	if image.get_format() == Image.FORMAT_RGB8:
		image.convert(Image.FORMAT_RGBA8)
	image.generate_mipmaps()


static func _read(slot: String, key: String) -> PackedByteArray:
	var file := FileAccess.open(slot, FileAccess.READ)
	if file == null or file.get_length() <= 64 or file.get_length() > MAX_ENTRY:
		return PackedByteArray()
	if file.get_buffer(64).get_string_from_ascii() != key:
		return PackedByteArray()
	return file.get_buffer(file.get_length() - 64)


static func _write(slot: String, key: String, data: PackedByteArray) -> void:
	if DirAccess.make_dir_recursive_absolute(CACHE_DIR) != OK:
		return
	var file := FileAccess.open(slot, FileAccess.WRITE)
	if file != null:
		file.store_buffer(key.to_ascii_buffer())
		file.store_buffer(data)
