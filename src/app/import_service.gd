## Importazione globale (autoload "ImportService", v0.6 piano 3.3).
##
## Prima l'importazione viveva solo nella schermata Importa (files_dropped collegato lì).
## Ora:
##  - trascinare .osz/.osk/.zip/cartelle sulla finestra funziona da QUALSIASI schermata;
##  - la coda gira in background, un file alla volta, senza bloccare l'interfaccia, e mostra un
##    toast non bloccante (ImportToastOverlay) con avanzamento, riepilogo e azioni
##    ("Attiva skin", "Apri in selezione");
##  - durante una partita i file vengono solo ACCODATI: l'I/O parte al ritorno ai menu, così non
##    ci sono scatti di audio o di frame;
##  - Android: il selettore di file nativo (Storage Access Framework, nessun permesso di
##    archiviazione) restituisce URI content://: li copiamo a blocchi in user://tmp_import/ e,
##    se non hanno estensione, riconosciamo il tipo dal contenuto dell'archivio.
## La logica pura (tipi, doppioni, riepilogo, falliti) è ImportQueue in src/core/import/.
extends Node

signal batch_started(total: int)
signal job_started(job: ImportQueue.ImportJob)
## Avanzamento complessivo: file corrente (0-based), totale, frazione del file, fase.
signal job_progress(index: int, total: int, fraction: float, phase: String)
signal job_finished(job: ImportQueue.ImportJob)
signal beatmap_imported(osu_path: String)
signal skin_imported(skin_name: String)
signal batch_finished(summary: ImportQueue.ImportBatchSummary)
## I file sono in attesa perché si sta giocando.
signal deferred_for_gameplay(count: int)

const TMP_DIR := "user://tmp_import"
const FAILED_PATH := "user://import_failed_queue.json"
## Copia degli URI a blocchi da 1 MiB (niente file interi in memoria).
const COPY_CHUNK := 1 << 20

## Script della libreria: serve la funzione statica collect_osu_files dal thread di estrazione.
const LibraryScript := preload("res://src/runtime/beatmap_library.gd")

var queue := ImportQueue.new()
## Cartella delle skin (le prove la cambiano per non toccare quelle vere).
var skins_root: String = SkinLoader.SKINS_ROOT
## Se false niente toast (prove automatiche, schermata Importa che ha la sua lista).
var show_toasts: bool = true

var _busy: bool = false
var _running: ImportQueue.ImportJob = null
var _local_path: String = ""     ## file su disco elaborato per il job corrente (copia per gli URI)
var _temp_files: PackedStringArray = []
var _fraction: float = 0.0
var _phase: String = ""
var _skin_job: SkinJob = null
var _osz_task: int = -1
var _osz_mutex := Mutex.new()
var _osz_folder: String = ""
var _osz_count: int = 0
var _osz_error: String = ""
var _known_maps: Dictionary = {}  ## percorsi delle mappe già in libreria all'inizio del gruppo
var _await_scan: bool = false
var _pending_summary: ImportQueue.ImportBatchSummary = null
var _deferred_notice: bool = false
var _toast: CanvasLayer = null


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(TMP_DIR)
	_clean_temp_dir()
	get_tree().root.files_dropped.connect(enqueue_paths)
	Library.scan_finished.connect(_on_scan_finished)
	_toast = ImportToastOverlay.new()
	add_child(_toast)


func is_busy() -> bool:
	return _busy


## Accoda file/cartelle/URI. Da trascinamento, selettore di file o "Riprova falliti".
func enqueue_paths(paths: PackedStringArray) -> void:
	if paths.is_empty():
		return
	var starting: bool = not _busy
	if starting:
		queue.start_new_batch()
		_known_maps.clear()
		for info in Library.get_all():
			_known_maps[info.osu_path] = true
	var added: int = 0
	for p in paths:
		var is_dir: bool = not p.begins_with("content://") and DirAccess.dir_exists_absolute(p)
		var size: int = -1
		var mtime: int = -1
		if not is_dir and not p.begins_with("content://") and FileAccess.file_exists(p):
			size = FileAccess.get_size(p)
			mtime = FileAccess.get_modified_time(p)
		var j: ImportQueue.ImportJob = queue.enqueue(p, size, mtime, is_dir)
		if j != null:
			added += 1
			if j.status == ImportQueue.Status.SKIPPED:
				job_finished.emit(j)
	if added == 0 and starting:
		return
	_busy = true
	if starting:
		batch_started.emit(queue.jobs.size())
	_emit_progress()


## Riprende i file falliti dell'ultima volta (salvati su disco).
func retry_failed() -> int:
	var paths: PackedStringArray = load_failed()
	enqueue_paths(paths)
	return paths.size()


static func load_failed() -> PackedStringArray:
	if not FileAccess.file_exists(FAILED_PATH):
		return PackedStringArray()
	return ImportQueue.failed_from_json(FileAccess.get_file_as_string(FAILED_PATH))


## Attiva una skin appena importata (azione "Attiva skin" del toast).
func activate_skin(skin_name: String) -> void:
	Settings.set_value("skin_name", skin_name)
	Game.skin = SkinLoader.load_by_name(skin_name)


## Porta al Song Select con la mappa importata selezionata (azione "Apri in selezione").
func open_in_song_select(osu_path: String) -> void:
	Settings.last_played_osu = osu_path
	Settings.save_settings()
	var scene: Node = get_tree().current_scene
	if scene != null and scene.has_method("select_imported"):
		scene.call("select_imported", osu_path)
	else:
		Router.goto(Router.SONG_SELECT)


func _process(_delta: float) -> void:
	if _osz_task >= 0:
		_poll_osz()
		return
	if not _busy or _running != null or _skin_job != null:
		return
	# In partita niente I/O pesante: i file aspettano il ritorno ai menu.
	if Router.is_in_gameplay():
		if not _deferred_notice:
			_deferred_notice = true
			deferred_for_gameplay.emit(queue.jobs.size() - queue.done_count())
		return
	_deferred_notice = false
	var j: ImportQueue.ImportJob = queue.next_job()
	if j == null:
		_finish_batch()
		return
	_run(j)


func _run(j: ImportQueue.ImportJob) -> void:
	_running = j
	_fraction = 0.0
	_phase = ""
	job_started.emit(j)
	_emit_progress()
	_local_path = j.path
	if j.path.begins_with("content://"):
		_local_path = _stage_uri(j)
		if _local_path == "":
			_done(false, "impossibile leggere il file dal sistema")
			return
	if j.kind == ImportQueue.Kind.UNKNOWN_URI:
		queue.set_kind(j, _detect_kind(_local_path))
		if j.status == ImportQueue.Status.SKIPPED:
			_end_job()
			return
		_local_path = _with_extension(_local_path, ImportQueue.extension_for(j.kind))
	if j.kind != ImportQueue.Kind.FOLDER:
		if not queue.register_hash(j, FileAccess.get_sha256(_local_path)):
			_end_job()  # doppione esatto in questo gruppo
			return
	match j.kind:
		ImportQueue.Kind.SKIN_OSK:
			_phase = "skin"
			_skin_job = SkinLoader.import_osk_async(_local_path, skins_root)
			_skin_job.progress.connect(_on_skin_progress)
			_skin_job.completed.connect(_on_skin_completed)
		ImportQueue.Kind.BEATMAP_OSZ:
			_phase = "estrazione"
			_osz_folder = ""
			_osz_task = WorkerThreadPool.add_task(_extract_osz.bind(_local_path), false, "Importazione mappa")
		ImportQueue.Kind.PACK_ZIP, ImportQueue.Kind.FOLDER:
			_start_pack(_local_path)
		ImportQueue.Kind.CHART_FILE:
			_import_chart_file(_local_path)
		_:
			_done(false, "formato non supportato")


# ------------------------------------------------------------------ tipi di file

func _start_pack(path: String) -> void:
	_phase = "pack"
	Library.pack_import_progress.connect(_on_pack_progress)
	Library.pack_import_finished.connect(_on_pack_finished, CONNECT_ONE_SHOT)
	Library.import_pack_async(path)


## .osu trascinato da solo: si importa tutta la sua cartella (audio e sfondo compresi).
## .sm/.ssc: la cartella è un brano StepMania, la importa il pack importer.
func _import_chart_file(path: String) -> void:
	var dir: String = path.get_base_dir()
	if path.get_extension().to_lower() != "osu":
		_start_pack(dir)
		return
	var dest: String = "user://songs".path_join(OszImporter.sanitize_name(dir.get_file()))
	var n: int = _copy_dir(dir, dest)
	var files: PackedStringArray = []
	LibraryScript.collect_osu_files(dest, files)
	_done(files.size() > 0, "%d mappe" % files.size() if files.size() > 0 else "nessuna mappa nella cartella", files.size())
	if n == 0:
		push_warning("ImportService: cartella vuota " + dir)


static func _copy_dir(from: String, to: String) -> int:
	DirAccess.make_dir_recursive_absolute(to)
	var n: int = 0
	for f in DirAccess.get_files_at(from):
		if DirAccess.copy_absolute(from.path_join(f), to.path_join(f)) == OK:
			n += 1
	for d in DirAccess.get_directories_at(from):
		n += _copy_dir(from.path_join(d), to.path_join(d))
	return n


## Gira su un thread: solo estrazione (OszImporter è logica senza nodi). Nessun segnale qui.
func _extract_osz(path: String) -> void:
	var folder: String = OszImporter.import_osz(path)
	var count: int = 0
	if folder != "":
		var files: PackedStringArray = []
		LibraryScript.collect_osu_files(folder, files)
		count = files.size()
	_osz_mutex.lock()
	_osz_folder = folder
	_osz_count = count
	_osz_error = OszImporter.last_error
	_osz_mutex.unlock()


func _poll_osz() -> void:
	if not WorkerThreadPool.is_task_completed(_osz_task):
		return
	WorkerThreadPool.wait_for_task_completion(_osz_task)
	_osz_task = -1
	_osz_mutex.lock()
	var ok: bool = _osz_folder != "" and _osz_count > 0
	var count: int = _osz_count
	var err: String = _osz_error
	_osz_mutex.unlock()
	_done(ok, ("%d mappe" % count) if ok else ("nessuna mappa trovata (%s)" % err), count)


func _on_pack_progress(done: int, total: int) -> void:
	_fraction = float(done) / float(maxi(1, total))
	_emit_progress()


func _on_pack_finished(result: Dictionary) -> void:
	if Library.pack_import_progress.is_connected(_on_pack_progress):
		Library.pack_import_progress.disconnect(_on_pack_progress)
	var ok: bool = bool(result.get("ok", false))
	var songs: int = int(result.get("songs", 0))
	_done(ok, ("%d brani" % songs) if ok else str(result.get("error", "errore")), songs)


func _on_skin_progress(done: int, total: int, phase: String) -> void:
	_phase = phase
	_fraction = ImportProgress.skin_fraction(phase, done, total)
	_emit_progress()


func _on_skin_completed(skin_name: String, ok: bool) -> void:
	var why: String = _skin_job.error if _skin_job != null else ""
	_skin_job = null
	_done(ok, ("skin «%s»" % skin_name) if ok else ("skin non valida (%s)" % why), 0, skin_name if ok else "")
	if ok:
		skin_imported.emit(skin_name)


# ------------------------------------------------------------------ Android: URI content://

## Copia un URI content:// in user://tmp_import/ a blocchi. "" se non si riesce a leggerlo.
func _stage_uri(j: ImportQueue.ImportJob) -> String:
	var src: FileAccess = FileAccess.open(j.path, FileAccess.READ)
	if src == null:
		return ""
	var tail: String = j.path.get_file().uri_decode().get_file()
	var ext: String = tail.get_extension().to_lower()
	if ext == "":
		ext = "bin"
	var base: String = tail.get_basename() if tail.get_basename() != "" else "importato"
	var dest: String = TMP_DIR.path_join("%s_%s.%s" % [OszImporter.sanitize_name(base), j.path.md5_text().left(8), ext])
	var out: FileAccess = FileAccess.open(dest, FileAccess.WRITE)
	if out == null:
		return ""
	var total: int = maxi(1, src.get_length())
	while src.get_position() < src.get_length():
		out.store_buffer(src.get_buffer(COPY_CHUNK))
		_fraction = 0.3 * float(src.get_position()) / float(total)
		_phase = "copia"
	out.close()
	_temp_files.append(dest)
	return dest


static func _detect_kind(path: String) -> int:
	var z := ZIPReader.new()
	if z.open(path) != OK:
		return ImportQueue.Kind.UNSUPPORTED
	var entries: PackedStringArray = z.get_files()
	z.close()
	return ImportQueue.kind_from_archive_entries(entries)


func _with_extension(path: String, ext: String) -> String:
	if path.get_extension().to_lower() == ext:
		return path
	var dest: String = path.get_basename() + "." + ext
	if DirAccess.rename_absolute(path, dest) == OK:
		_temp_files.append(dest)
		return dest
	return path


# ------------------------------------------------------------------ fine dei job e del gruppo

func _done(ok: bool, message: String, maps: int = 0, skin_name: String = "") -> void:
	if _running != null:
		queue.complete(_running, ok, message, maps, skin_name)
	_end_job()


func _end_job() -> void:
	var j: ImportQueue.ImportJob = _running
	_running = null
	for t in _temp_files:
		if FileAccess.file_exists(t):
			DirAccess.remove_absolute(t)
	_temp_files.clear()
	if j != null:
		job_finished.emit(j)
	_emit_progress()


func _finish_batch() -> void:
	_busy = false
	var s: ImportQueue.ImportBatchSummary = queue.summary()
	var failed: PackedStringArray = queue.failed_paths()
	if failed.is_empty():
		if FileAccess.file_exists(FAILED_PATH):
			DirAccess.remove_absolute(FAILED_PATH)
	else:
		var f := FileAccess.open(FAILED_PATH, FileAccess.WRITE)
		if f != null:
			f.store_string(ImportQueue.failed_to_json(failed))
	if s.maps > 0:
		# Le mappe estratte entrano in libreria con una scansione incrementale in background;
		# a scansione finita si sa quali sono nuove (per selezionarle).
		_pending_summary = s
		_await_scan = true
		if not Library.is_scanning():
			Library.scan_async()
		return
	batch_finished.emit(s)


func _on_scan_finished(_count: int) -> void:
	if not _await_scan:
		return
	_await_scan = false
	var first_new: String = ""
	for info in Library.get_all():
		if not _known_maps.has(info.osu_path):
			first_new = info.osu_path
			break
	var s: ImportQueue.ImportBatchSummary = _pending_summary
	_pending_summary = null
	if first_new != "":
		beatmap_imported.emit(first_new)
	batch_finished.emit(s if s != null else queue.summary())


func _emit_progress() -> void:
	job_progress.emit(queue.done_count(), queue.jobs.size(), _fraction, _phase)


func _clean_temp_dir() -> void:
	for f in DirAccess.get_files_at(TMP_DIR):
		DirAccess.remove_absolute(TMP_DIR.path_join(f))


func _exit_tree() -> void:
	if _osz_task >= 0:
		WorkerThreadPool.wait_for_task_completion(_osz_task)
		_osz_task = -1
