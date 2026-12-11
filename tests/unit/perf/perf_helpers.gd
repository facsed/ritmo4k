## Funzioni comuni ai benchmark (non è un file di test: il runner carica solo test_*.gd).
## Generano dati sintetici con seed fisso e misurano il tempo con Time.get_ticks_usec().
class_name PerfHelpers
extends RefCounted


## Mappa 4K densa sintetica: `notes` oggetti a `nps` note al secondo, circa 1 nota lunga ogni 8.
## Gli accordi (due note nello stesso istante) servono a mettere alla prova i cursori per colonna.
static func dense_mania(notes: int, nps: float = 20.0, seed_value: int = 7) -> BeatmapData:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var b := BeatmapData.new()
	b.mode = BeatmapData.Mode.MANIA
	b.circle_size = 4.0
	b.overall_difficulty = 8.0
	var tp := TimingPointData.new()
	tp.time_ms = 0.0
	tp.beat_length = 60000.0 / 180.0
	tp.uninherited = true
	b.timing_points.append(tp)
	var step: float = 1000.0 / nps
	var t: float = 1000.0
	# fine dell'ultima nota lunga per colonna: niente sovrapposizioni nella stessa colonna
	var busy_until := PackedInt32Array([0, 0, 0, 0])
	var made: int = 0
	while made < notes:
		var col: int = rng.randi_range(0, 3)
		var tries: int = 0
		while busy_until[col] >= int(t) and tries < 4:
			col = (col + 1) % 4
			tries += 1
		if busy_until[col] < int(t):
			var o := HitObjectData.new()
			o.time_ms = int(t)
			o.column = col
			if rng.randi_range(0, 7) == 0:
				o.kind = HitObjectData.Kind.HOLD
				o.end_time_ms = o.time_ms + rng.randi_range(150, 600)
				busy_until[col] = o.end_time_ms + 30
			else:
				o.kind = HitObjectData.Kind.NOTE
				busy_until[col] = o.time_ms + 30
			b.hit_objects.append(o)
			made += 1
		t += step
	b.sort_and_reindex()
	return b


## Mappa del Tamburo densa: colpi centro/bordo (alcuni grandi), con un rullo e una girandola ogni tanto.
static func dense_taiko(hits: int, nps: float = 16.0, seed_value: int = 11) -> BeatmapData:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var b := BeatmapData.new()
	b.mode = BeatmapData.Mode.TAIKO
	b.overall_difficulty = 6.0
	var tp := TimingPointData.new()
	tp.time_ms = 0.0
	tp.beat_length = 500.0
	tp.uninherited = true
	b.timing_points.append(tp)
	var step: float = 1000.0 / nps
	var t: float = 1000.0
	var made: int = 0
	while made < hits:
		var o := HitObjectData.new()
		o.time_ms = int(t)
		if made > 0 and made % 200 == 0:
			o.kind = HitObjectData.Kind.DRUMROLL
			o.end_time_ms = o.time_ms + 1000
			o.ticks_ms = OsuParser.drumroll_ticks(o.time_ms, o.end_time_ms, 500.0, 1.0)
			t += 1200.0
		elif made > 0 and made % 333 == 0:
			o.kind = HitObjectData.Kind.SWELL
			o.end_time_ms = o.time_ms + 1500
			o.required_hits = 10
			t += 1700.0
		else:
			o.kind = HitObjectData.Kind.TAIKO_HIT
			o.is_kat = rng.randi_range(0, 1) == 1
			o.is_big = rng.randi_range(0, 9) == 0
			t += step
		b.hit_objects.append(o)
		made += 1
	b.sort_and_reindex()
	return b


## Simula una partita in autoplay a `fps` fotogrammi al secondo come fa il gameplay:
## a ogni fotogramma gli input arrivati, poi update(t) e is_finished().
## Restituisce i microsecondi spesi nel solo update()+is_finished() (gli input sono esclusi)
## e il numero di fotogrammi: {"usec": int, "frames": int, "max_usec": int}.
static func simulate_frames(r: Ruleset, fps: float = 60.0) -> Dictionary:
	var frames: Array = r.autoplay_frames()
	var end_ms: float = float(r.beatmap.last_object_end_ms()) + 1000.0
	var dt: float = 1000.0 / fps
	var fi: int = 0
	var t: float = 0.0
	var total: int = 0
	var worst: int = 0
	var update_only: int = 0
	var n: int = 0
	while t <= end_ms:
		while fi < frames.size() and float(frames[fi][0]) <= t:
			var f: Array = frames[fi]
			if bool(f[2]):
				r.press(int(f[1]), float(f[0]))
			else:
				r.release(int(f[1]), float(f[0]))
			fi += 1
		var t0: int = Time.get_ticks_usec()
		r.update(t)
		var t1: int = Time.get_ticks_usec()
		var _fin: bool = r.is_finished()
		var t2: int = Time.get_ticks_usec()
		var el: int = t2 - t0
		total += el
		update_only += t1 - t0
		worst = maxi(worst, el)
		n += 1
		t += dt
	return {"usec": total, "update_usec": update_only, "frames": n, "max_usec": worst}


## Cartella temporanea FUORI dal repository (cartella temp del sistema), vuota.
static func temp_dir(name: String) -> String:
	var dir: String = OS.get_temp_dir().path_join("ritmo4k_bench").path_join(name)
	remove_tree(dir)
	DirAccess.make_dir_recursive_absolute(dir)
	return dir


static func remove_tree(path: String) -> void:
	if not DirAccess.dir_exists_absolute(path):
		return
	for f in DirAccess.get_files_at(path):
		DirAccess.remove_absolute(path.path_join(f))
	for d in DirAccess.get_directories_at(path):
		remove_tree(path.path_join(d))
	DirAccess.remove_absolute(path)
