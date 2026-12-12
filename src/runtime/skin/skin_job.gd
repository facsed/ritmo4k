## Importazione o caricamento di una skin IN BACKGROUND, con segnali di avanzamento.
##
## Il lavoro pesante (estrazione dello zip, decodifica, atlas, cache) gira su un Thread dedicato
## (che a sua volta usa WorkerThreadPool per le parti parallele). Il thread principale, a ogni
## frame, legge l'avanzamento e, a lavoro finito, carica sulla GPU UNA pagina atlas per frame
## (ImageTexture.create_from_image dal thread principale: è il modo più sicuro e veloce, vedi
## docs/RICERCA.md §3), così nessun frame si blocca.
##
## Uso tipico:
##   var job: SkinJob = SkinLoader.import_osk_async(path)
##   job.progress.connect(func(done, total, phase): ...)
##   job.completed.connect(func(name, ok): ...)
## Nei test (senza ciclo dei frame) si chiama job.wait() che finisce tutto in modo sincrono.
class_name SkinJob
extends RefCounted

## Avanzamento della fase corrente (fasi: "estrazione", "indice", "decodifica",
## "preparazione", "packing", "pagine", "cache", "caricamento gpu").
signal progress(done: int, total: int, phase: String)
## Fine del lavoro: nome della skin (cartella in user://skins) e esito.
signal completed(skin_name: String, ok: bool)
## Solo per i caricamenti: la skin pronta, con le texture già sulla GPU.
signal loaded(skin: SkinConfig)

enum Kind { IMPORT, LOAD }

var kind: int = Kind.LOAD
var osk_path: String = ""
## Cartella della skin (per IMPORT diventa nota dopo l'estrazione).
var folder: String = ""
var skin_name: String = ""
var skins_root: String = ""
var options: SkinBuildOptions = null
## Risultato (solo LOAD) ed esito.
var skin: SkinConfig = null
var ok: bool = false
var finished: bool = false
var error: String = ""
## Tempi misurati (ms) e provenienza ("cache" o "compilata").
var stats: Dictionary = {}

var _thread: Thread = null
var _pipeline: SkinBuildPipeline = null
var _mutex := Mutex.new()
var _extract_done: int = 0
var _extract_total: int = 0
var _worker_done: bool = false
var _result: Dictionary = {}
var _upload_index: int = 0
var _pages: Array[Texture2D] = []
var _last_progress: Array = []
var _connected: bool = false
var _t0: int = 0


static func create_import(p_osk_path: String, p_root: String, p_options: SkinBuildOptions) -> SkinJob:
	var j := SkinJob.new()
	j.kind = Kind.IMPORT
	j.osk_path = p_osk_path
	j.skins_root = p_root
	j.options = p_options
	return j


static func create_load(p_folder: String, p_options: SkinBuildOptions) -> SkinJob:
	var j := SkinJob.new()
	j.kind = Kind.LOAD
	j.folder = p_folder
	j.skin_name = p_folder.trim_suffix("/").get_file()
	j.options = p_options
	return j


## Avvia il lavoro in background e si aggancia ai frame del SceneTree (se c'è).
func start() -> void:
	_t0 = Time.get_ticks_usec()
	_pipeline = SkinBuildPipeline.create("", options, "")
	_thread = Thread.new()
	_thread.start(_worker)
	var tree := Engine.get_main_loop() as SceneTree
	if tree != null and not _connected:
		tree.process_frame.connect(_on_frame)
		# Se il gioco si chiude durante un import, aspettiamo il thread (altrimenti Godot
		# avvisa "Thread destroyed without wait_to_finish" e la cache potrebbe restare a metà).
		tree.root.tree_exiting.connect(_on_app_exit, CONNECT_ONE_SHOT)
		_connected = true


## Completa tutto in modo sincrono (per test e strumenti senza ciclo dei frame).
func wait() -> void:
	if finished:
		return
	if _thread != null and _thread.is_started():
		_thread.wait_to_finish()
	_worker_done = true
	while not finished:
		_step_main_thread()


## Avanzamento corrente: { "done", "total", "phase" }.
func get_progress() -> Dictionary:
	_mutex.lock()
	var ex_total: int = _extract_total
	var ex_done: int = _extract_done
	_mutex.unlock()
	if not _worker_done and ex_total > 0 and ex_done < ex_total:
		return {"done": ex_done, "total": ex_total, "phase": "estrazione"}
	if _worker_done and _result.has("images"):
		return {"done": _upload_index, "total": (_result["images"] as Array).size(), "phase": "caricamento gpu"}
	return _pipeline.get_progress() if _pipeline != null else {"done": 0, "total": 1, "phase": ""}


# ------------------------------------------------------------------ thread di lavoro

func _worker() -> void:
	if kind == Kind.IMPORT:
		var name: String = OszImporter.sanitize_name(osk_path.get_file().get_basename())
		if name == "":
			_finish_worker({"ok": false, "error": "nome non valido"})
			return
		var dest: String = skins_root.path_join(name)
		var extracted: bool = SkinFiles.extract_osk(osk_path, dest, _on_extract_progress)
		if not extracted:
			_finish_worker({"ok": false, "error": "archivio non leggibile"})
			return
		skin_name = name
		folder = SkinFiles.find_skin_root(dest)
	else:
		folder = SkinFiles.find_skin_root(folder)
	var r: Dictionary = SkinLoader.compile_or_load(folder, options, _pipeline)
	# Per un'importazione non servono le immagini in RAM: la cache su disco è pronta.
	if kind == Kind.IMPORT:
		r.erase("images")
	r["ok"] = r.get("manifest") != null
	_finish_worker(r)


func _on_extract_progress(done: int, total: int) -> void:
	_mutex.lock()
	_extract_done = done
	_extract_total = total
	_mutex.unlock()


func _finish_worker(r: Dictionary) -> void:
	_mutex.lock()
	_result = r
	_mutex.unlock()


# ------------------------------------------------------------------ thread principale

func _on_app_exit() -> void:
	if _thread != null and _thread.is_started():
		_thread.wait_to_finish()
		_worker_done = true


func _on_frame() -> void:
	if finished:
		return
	if not _worker_done:
		if _thread != null and _thread.is_started() and not _thread.is_alive():
			_thread.wait_to_finish()
			_worker_done = true
		else:
			_emit_progress()
			return
	_step_main_thread()


## Un passo sul thread principale: carica al massimo una pagina sulla GPU, poi chiude.
func _step_main_thread() -> void:
	_mutex.lock()
	var r: Dictionary = _result
	_mutex.unlock()
	if not bool(r.get("ok", false)):
		error = str(r.get("error", "compilazione fallita"))
		_finish(false)
		return
	if kind == Kind.IMPORT:
		stats = r.get("stats", {})
		_finish(true)
		return
	var images: Array = r.get("images", [])
	if _upload_index < images.size():
		_pages.append(SkinTextureBinder.upload_page(images[_upload_index]))
		_upload_index += 1
		_emit_progress()
		return
	var m: SkinManifest = r["manifest"]
	skin = SkinTextureBinder.make_config(folder, m)
	SkinTextureBinder.bind(skin, _pages)
	stats = r.get("stats", {})
	stats["total_ms_with_upload"] = (Time.get_ticks_usec() - _t0) / 1000.0
	_finish(true)


func _emit_progress() -> void:
	var p: Dictionary = get_progress()
	var key: Array = [p["done"], p["total"], p["phase"]]
	if key == _last_progress:
		return
	_last_progress = key
	progress.emit(int(p["done"]), int(p["total"]), str(p["phase"]))


func _finish(success: bool) -> void:
	ok = success
	finished = true
	if _connected:
		var tree := Engine.get_main_loop() as SceneTree
		if tree != null and tree.process_frame.is_connected(_on_frame):
			tree.process_frame.disconnect(_on_frame)
		_connected = false
	if success and skin != null:
		loaded.emit(skin)
	completed.emit(skin_name, success)
	SkinLoader._forget_job(self)
