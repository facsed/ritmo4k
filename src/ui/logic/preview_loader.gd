## Pipeline locale. La coda conserva una sola intenzione oltre al lavoro attivo.
extends RefCounted

const Queue := preload("res://src/ui/logic/latest_job.gd")
const MIB := 1024 * 1024
var queue := Queue.new()
var maps := LruCache.new(15, 8 * MIB)
var audio := LruCache.new(15, 16 * MIB)


func ready(info: BeatmapInfo) -> bool:
	return maps.has(info.osu_path) and (info.audio_path.is_empty() or audio.has(info.audio_path))


func request(info: BeatmapInfo) -> void:
	var job := LoadJob.new()
	job.osu_path = info.osu_path
	job.need_map = not maps.has(info.osu_path)
	if not audio.has(info.audio_path):
		job.audio_path = info.audio_path
	queue.submit(job)


func poll() -> bool:
	var job: LoadJob = queue.poll()
	if job == null:
		return false
	if job.need_map:
		# Stima prudenziale per oggetti e punti di timing, non un contatore RAM.
		var cost := 4096
		if job.beatmap != null:
			cost += 512 * (job.beatmap.hit_objects.size() + job.beatmap.timing_points.size())
		maps.put(job.osu_path, job.beatmap, cost)
	if not job.audio_path.is_empty():
		audio.put(job.audio_path, job.stream, job.audio_bytes)
	return true


func reset() -> void:
	queue.invalidate()
	maps.clear()
	audio.clear()


## Un caricamento in background (mappa e/o audio). Il thread scrive solo qui dentro.
## L'audio importato da Godot (res://) passa invece da `ResourceLoader.load_threaded_request`,
## il canale asincrono ufficiale: chiamare `load()` da un thread del pool lascia risorse
## appese all'uscita. I file esterni (user://, mappe importate) si leggono nel thread.
class LoadJob extends RefCounted:
	var osu_path: String = ""
	var audio_path: String = ""
	var need_map: bool = false
	var need_audio: bool = false      ## audio esterno letto nel thread
	var res_request: bool = false     ## audio res:// chiesto al ResourceLoader
	var task_id: int = -1
	var beatmap: BeatmapData = null
	var stream: AudioStream = null

	# Formato importato o costo ignoto: trattare come un intero budget.
	var audio_bytes := 16 * MIB

	func start() -> void:
		if not audio_path.is_empty():
			if ResourceLoader.exists(audio_path):
				res_request = ResourceLoader.load_threaded_request(audio_path) == OK
			need_audio = not res_request
		if need_map or need_audio:
			task_id = WorkerThreadPool.add_task(run, false, "Anteprima " + osu_path.get_file())

	func run() -> void:
		if need_map:
			beatmap = OsuParser.parse_file(osu_path)
		if need_audio and audio_path != "":
			stream = AudioLoader.load_audio(audio_path)
			if stream != null and not audio_path.begins_with("res://"):
				var file := FileAccess.open(audio_path, FileAccess.READ)
				if file != null:
					audio_bytes = maxi(4096, file.get_length())

	## True quando sia il thread sia l'eventuale richiesta al ResourceLoader hanno finito.
	func is_done() -> bool:
		if task_id >= 0 and not WorkerThreadPool.is_task_completed(task_id):
			return false
		if res_request and ResourceLoader.load_threaded_get_status(audio_path) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			return false
		return true

	## Raccoglie i risultati (blocca se non ha finito: solo allo spegnimento si attende un task ancora attivo).
	func collect() -> void:
		if task_id >= 0:
			WorkerThreadPool.wait_for_task_completion(task_id)
			task_id = -1
		if res_request:
			stream = ResourceLoader.load_threaded_get(audio_path) as AudioStream
			res_request = false
			need_audio = true
