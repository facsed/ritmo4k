## Archivio dei punteggi su disco. Sostituisce il vecchio user://scores.json monolitico.
##
## Due parti:
## - INDICE `scores_index.json`: una riga JSON per partita con i soli dati leggeri (punteggio,
##   accuracy, grado, mod, conteggi...). Lo legge Song Select per i "migliori punteggi".
##   Formato "JSON Lines": prima riga {"format": "ritmo4k-scores", "version": 1}, poi una voce per riga.
##   Tenere le righe già serializzate in memoria rende il salvataggio quasi gratuito: si aggiunge
##   una riga e si riscrive il file senza rifare JSON.stringify di tutte le voci.
##   All'avvio le righe NON vengono decodificate: si legge solo il percorso della mappa all'inizio
##   di ogni riga e si decodifica una voce quando qualcuno la chiede (best_scores).
## - REPLAY `replays/<id>.r4k`: un file per partita, compresso con Zstandard, con TUTTI gli eventi
##   (per lo scatter dei Risultati). Si legge solo quando serve (load_events).
##   Contiene anche una copia della voce dell'indice: se l'indice si rompe lo si ricostruisce dai replay.
##
## Sicurezza dei dati:
## - scrittura atomica: si scrive su "<file>.tmp" e poi si rinomina sopra il file vero, così un'app
##   chiusa a metà salvataggio lascia o il file vecchio o quello nuovo, mai uno troncato;
## - migrazione dal vecchio scores.json: si scrivono e si RILEGGONO indice e replay, solo dopo il
##   vecchio file diventa scores.json.bak (non viene mai cancellato);
## - file rotti: righe illeggibili dell'indice -> indice ricostruito dai replay (la copia rotta resta
##   come scores_index.json.corrupt); replay rotto -> nessun evento, nessun crash.
##
## Non è un Node né un autoload: lo usa Game (src/app/game_state.gd). La cartella `root` si può
## cambiare nei test. Tutti i metodi vanno chiamati dallo stesso thread (o uno alla volta).
class_name ScoreStorage
extends RefCounted

const INDEX_FILE := "scores_index.json"
const REPLAY_DIR := "replays"
const REPLAY_EXT := ".r4k"
const LEGACY_FILE := "scores.json"
const LEGACY_BACKUP := "scores.json.bak"
const FORMAT_NAME := "ritmo4k-scores"
const INDEX_VERSION := 1
## Intestazione binaria dei replay ("R4K" + versione del formato).
const REPLAY_MAGIC := "R4K"
const REPLAY_VERSION := 1

## Bit del campo "flags" di ogni evento nel replay.
const FLAG_TAIL := 1
const FLAG_STRONG := 2

## Cartella che contiene indice, replay e vecchio file (user:// nel gioco, una cartella temporanea nei test).
var root: String = "user://"

## Righe JSON dell'indice, una per partita (senza l'intestazione).
var _lines: PackedStringArray = PackedStringArray()
## Voci già decodificate: posizione in _lines -> Dictionary. All'avvio NON si decodifica niente:
## il JSON di 1.000 righe costa ~15-20 ms, mentre Song Select ne chiede poche alla volta.
var _cache: Dictionary = {}
## Chiave del percorso (il percorso così come compare nel JSON, virgolette comprese) ->
## PackedInt32Array con le posizioni in _lines. Così best_scores trova le righe senza decodificarle tutte.
var _by_path: Dictionary = {}
var _loaded: bool = false
## v0.7: percorso -> timestamp (s) dell'ultima partita salvata. Costruito al primo uso
## (last_played_map) e poi aggiornato a ogni save(): niente rilettura dei file.
var _last_played: Dictionary = {}
var _last_played_ready: bool = false
## Cosa è successo all'ultimo caricamento (per i test e il log): "ok", "empty", "migrated",
## "rebuilt" (indice ricostruito dai replay), "legacy_corrupt".
var last_load_status: String = ""
## true = save() scrive i file in background (lo attiva Game); false = scrive subito (test, strumenti).
var async_writes: bool = false
var _write_task: int = -1


func _init(p_root: String = "user://") -> void:
	root = p_root


func index_path() -> String:
	return root.path_join(INDEX_FILE)


func replay_dir() -> String:
	return root.path_join(REPLAY_DIR)


func replay_path(id: String) -> String:
	return replay_dir().path_join(id + REPLAY_EXT)


func legacy_path() -> String:
	return root.path_join(LEGACY_FILE)


## True se c'è un vecchio scores.json da migrare (dopo la migrazione diventa scores.json.bak).
func needs_migration() -> bool:
	return FileAccess.file_exists(legacy_path())


## Carica l'indice (una volta sola; le chiamate successive non fanno nulla).
## Se serve, ricostruisce l'indice dai replay e migra il vecchio scores.json (le sue partite
## si AGGIUNGONO a quelle già presenti nell'indice).
func ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true
	_clear_memory()
	if not FileAccess.file_exists(index_path()):
		# Nessun indice: se ci sono replay (es. indice cancellato a mano) lo ricostruisco.
		if _replay_files().is_empty():
			last_load_status = "empty"
		else:
			_rebuild_from_replays()
	elif _read_index():
		last_load_status = "ok"
	else:
		# Indice rotto: tengo la copia per un eventuale recupero a mano e lo rifaccio dai replay.
		_clear_memory()
		DirAccess.copy_absolute(index_path(), index_path() + ".corrupt")
		_rebuild_from_replays()
	if needs_migration():
		_migrate_legacy()


## Ricarica da disco al prossimo accesso (es. dopo che un altro processo ha cambiato i file).
func invalidate() -> void:
	wait_writes()
	_loaded = false


## Numero di partite salvate.
func count() -> int:
	ensure_loaded()
	return _lines.size()


## Salva una partita: prima il replay con gli eventi, poi l'indice. Restituisce l'id ("" se fallisce).
## Il PlayResult riceve il meta "score_id" (così i Risultati possono ricaricare gli eventi).
## Con async_writes = true la memoria si aggiorna subito e i file si scrivono su un thread
## del WorkerThreadPool (il thread principale spende ~0,1 ms); l'esito arriva solo nel log.
func save(r: PlayResult) -> String:
	ensure_loaded()
	var entry: Dictionary = entry_from_result(r)
	var id: String = _new_id(r.timestamp)
	entry["id"] = id
	_append_entry(entry, _serialize(entry))
	r.set_meta("score_id", id)
	# I PackedStringArray si copiano "per valore" ma in modo pigro (copy-on-write): questa
	# fotografia delle righe non costa nulla finché il thread principale non aggiunge altro.
	var lines_now: PackedStringArray = _lines
	if async_writes:
		wait_writes()  # un salvataggio alla volta (di solito il precedente è finito da un pezzo)
		_write_task = WorkerThreadPool.add_task(
				_write_files.bind(id, entry, r.hit_events.duplicate(), lines_now), false, "Salvataggio punteggio")
		return id
	return id if _write_files(id, entry, r.hit_events, lines_now) else ""


## Aspetta che l'eventuale salvataggio in background sia finito (prima di leggere i file o di uscire).
func wait_writes() -> void:
	if _write_task >= 0:
		WorkerThreadPool.wait_for_task_completion(_write_task)
		_write_task = -1


## Scrive replay e indice (può girare su un thread secondario: tocca solo file, non la memoria).
func _write_files(id: String, entry: Dictionary, events: Array[HitEvent], lines: PackedStringArray) -> bool:
	DirAccess.make_dir_recursive_absolute(replay_dir())
	if not write_replay(replay_path(id), entry, events):
		push_error("ScoreStorage: replay non salvato (%s)" % replay_path(id))
		return false
	if not _write_index_lines(lines):
		push_error("ScoreStorage: indice non salvato (%s)" % index_path())
		return false
	return true


## Migliori risultati di una mappa, dal più alto. Leggono solo l'indice: hit_events è VUOTO,
## gli eventi si caricano con load_events(r) (il PlayResult ha il meta "score_id").
func best_scores(osu_path: String, limit: int = 10) -> Array[PlayResult]:
	ensure_loaded()
	var out: Array[PlayResult] = []
	var positions: PackedInt32Array = _by_path.get(_path_key(osu_path), PackedInt32Array())
	for pos in positions:
		var d: Dictionary = _entry_at(pos)
		if not d.is_empty():
			out.append(result_from_entry(d))
	out.sort_custom(func(a: PlayResult, b: PlayResult) -> bool:
		if a.score != b.score:
			return a.score > b.score
		return a.timestamp < b.timestamp)  # a parità vince chi l'ha fatto prima
	return out.slice(0, limit)


## Tutte le voci dell'indice (Dictionary leggeri, senza eventi). Copia: modificarla non tocca l'archivio.
func entries() -> Array[Dictionary]:
	ensure_loaded()
	var out: Array[Dictionary] = []
	for pos in _lines.size():
		var d: Dictionary = _entry_at(pos)
		if not d.is_empty():
			out.append(d.duplicate(true))
	return out


## v0.7: ultima partita GIOCATA per mappa (osu_path -> timestamp unix in secondi). Serve
## all'ordinamento "Giocate di recente" e alla playlist dell'hub. Si basa solo sui punteggi
## salvati (mai sulla semplice selezione o sull'importazione). Copia: modificarla non tocca niente.
func last_played_map() -> Dictionary:
	ensure_loaded()
	if not _last_played_ready:
		_last_played_ready = true
		_last_played.clear()
		for pos in _lines.size():
			_note_played(_entry_at(pos))
	return _last_played.duplicate()


func _note_played(d: Dictionary) -> void:
	var p: String = String(d.get("osu_path", ""))
	if p == "":
		return
	var t: int = int(d.get("timestamp", 0))
	if t >= int(_last_played.get(p, -1)):
		_last_played[p] = t


## Eventi di una partita salvata (vuoto se il replay manca o è rotto).
func load_events(id: String) -> Array[HitEvent]:
	wait_writes()
	var data: Dictionary = read_replay(replay_path(id))
	var events: Array[HitEvent] = []
	if data.is_empty():
		return events
	events.assign(data["events"])
	return events


## Eventi del PlayResult: quelli già in memoria, altrimenti dal replay (meta "score_id").
func events_for(r: PlayResult) -> Array[HitEvent]:
	if r == null:
		return []
	if not r.hit_events.is_empty() or not r.has_meta("score_id"):
		return r.hit_events
	return load_events(String(r.get_meta("score_id")))


# ------------------------------------------------------------------ conversioni (statiche)

## Voce dell'indice: gli stessi campi di PlayResult.to_dict() tranne gli eventi (e practice/autoplay,
## che non si salvano mai), più il numero di eventi ("events").
## Costruita a mano invece di to_dict() + erase: to_dict() creerebbe un Dictionary per ogni evento.
static func entry_from_result(r: PlayResult) -> Dictionary:
	var counts: Dictionary = {}
	for k: Variant in r.counts:
		counts[str(k)] = int(r.counts[k])
	return {
		"osu_path": r.osu_path, "title": r.title, "artist": r.artist, "version": r.version,
		"mode": int(r.mode), "mods": r.mods.duplicate(), "rate": _finite(r.rate),
		"scoring_mode": int(r.scoring_mode), "score": r.score, "accuracy": _finite(r.accuracy),
		"max_combo": r.max_combo, "max_possible_combo": r.max_possible_combo, "counts": counts,
		"unstable_rate": _finite(r.unstable_rate), "mean_offset_ms": _finite(r.mean_offset_ms),
		"grade": r.grade, "passed": r.passed, "final_hp": _finite(r.final_hp),
		"timestamp": r.timestamp, "events": r.hit_events.size(),
		"od_used": snappedf(r.od_used, 0.1) if r.od_used >= 0.0 else -1.0, "od_custom": r.od_custom,
		"hp_used": snappedf(r.hp_used, 0.1) if r.hp_used >= 0.0 else -1.0,
	}


## JSON non sa scrivere NaN/infinito: li salviamo come 0.
static func _finite(v: float) -> float:
	return v if is_finite(v) else 0.0


static func result_from_entry(d: Dictionary) -> PlayResult:
	var r: PlayResult = PlayResult.from_dict(d)
	if d.has("id"):
		r.set_meta("score_id", String(d["id"]))
	return r


# ------------------------------------------------------------------ replay (statiche, thread-safe)

## Scrive un replay compresso (Zstandard) in modo atomico (.tmp + rinomina).
## Contenuto (prima della compressione):
##   "R4K", versione (u8), lunghezza (u32) + voce JSON, numero di eventi n (u32),
##   poi gli eventi "per colonne" (Structure of Arrays): object_index (i32 × n), judgement (u8 × n),
##   offset_ms (f32 × n, NaN = senza scarto), time_ms (f64 × n), lane+1 (u8 × n), flags (u8 × n),
##   e in fondo l'MD5 (16 byte) di tutto quello che precede.
## Le colonne omogenee si comprimono molto meglio di una riga per evento.
## Perché l'MD5: FileAccess.open_compressed NON si accorge di un file troncato (misurato: metà file
## può ancora "decomprimersi" in dati plausibili ma sbagliati), quindi il controllo lo facciamo noi.
static func write_replay(path: String, entry: Dictionary, events: Array[HitEvent]) -> bool:
	var n: int = events.size()
	var idx := PackedInt32Array()
	var judg := PackedByteArray()
	var off := PackedFloat32Array()
	var times := PackedFloat64Array()
	var lanes := PackedByteArray()
	var flags := PackedByteArray()
	idx.resize(n)
	judg.resize(n)
	off.resize(n)
	times.resize(n)
	lanes.resize(n)
	flags.resize(n)
	for i in n:
		var e: HitEvent = events[i]
		idx[i] = e.object_index
		judg[i] = clampi(int(e.judgement), 0, 255)
		off[i] = e.offset_ms
		times[i] = e.time_ms
		lanes[i] = clampi(e.lane + 1, 0, 255)
		flags[i] = (FLAG_TAIL if e.is_tail else 0) | (FLAG_STRONG if e.is_strong else 0)
	var json_bytes: PackedByteArray = JSON.stringify(entry).to_utf8_buffer()
	var payload: PackedByteArray = REPLAY_MAGIC.to_ascii_buffer()
	payload.append(REPLAY_VERSION)
	payload.append_array(_u32(json_bytes.size()))
	payload.append_array(json_bytes)
	payload.append_array(_u32(n))
	payload.append_array(idx.to_byte_array())
	payload.append_array(judg)
	payload.append_array(off.to_byte_array())
	payload.append_array(times.to_byte_array())
	payload.append_array(lanes)
	payload.append_array(flags)
	var tmp: String = path + ".tmp"
	var f: FileAccess = FileAccess.open_compressed(tmp, FileAccess.WRITE, FileAccess.COMPRESSION_ZSTD)
	if f == null:
		return false
	f.store_buffer(payload)
	f.store_buffer(_md5(payload))
	var ok: bool = f.get_error() == OK
	f.close()
	if not ok:
		DirAccess.remove_absolute(tmp)
		return false
	return _replace_file(tmp, path)


## Legge un replay: {"entry": Dictionary, "events": Array[HitEvent]}; vuoto se manca o è rotto.
## with_events = false non crea gli HitEvent (serve a ricostruire l'indice più in fretta).
static func read_replay(path: String, with_events: bool = true) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var f: FileAccess = FileAccess.open_compressed(path, FileAccess.READ, FileAccess.COMPRESSION_ZSTD)
	if f == null:
		return {}
	var length: int = f.get_length()
	var all: PackedByteArray = f.get_buffer(length) if length > 16 else PackedByteArray()
	var read_ok: bool = f.get_error() == OK or f.get_error() == ERR_FILE_EOF
	f.close()
	if not read_ok or all.size() != length or length <= 16:
		return {}
	var payload: PackedByteArray = all.slice(0, length - 16)
	if _md5(payload) != all.slice(length - 16):
		return {}
	return _decode_payload(payload, with_events)


static func _decode_payload(p: PackedByteArray, with_events: bool) -> Dictionary:
	var magic_len: int = REPLAY_MAGIC.length()
	if p.size() < magic_len + 1 + 4 + 4:
		return {}
	if p.slice(0, magic_len).get_string_from_ascii() != REPLAY_MAGIC or p[magic_len] != REPLAY_VERSION:
		return {}
	var pos: int = magic_len + 1
	var json_len: int = p.decode_u32(pos)
	pos += 4
	if pos + json_len + 4 > p.size():
		return {}
	var parsed: Variant = JSON.parse_string(p.slice(pos, pos + json_len).get_string_from_utf8())
	if not parsed is Dictionary:
		return {}
	pos += json_len
	var n: int = p.decode_u32(pos)
	pos += 4
	var bytes_per_event: int = 4 + 1 + 4 + 8 + 1 + 1
	if pos + n * bytes_per_event != p.size():
		return {}
	if not with_events:
		return {"entry": parsed, "events": []}
	var idx: PackedInt32Array = p.slice(pos, pos + n * 4).to_int32_array()
	pos += n * 4
	var judg: PackedByteArray = p.slice(pos, pos + n)
	pos += n
	var off: PackedFloat32Array = p.slice(pos, pos + n * 4).to_float32_array()
	pos += n * 4
	var times: PackedFloat64Array = p.slice(pos, pos + n * 8).to_float64_array()
	pos += n * 8
	var lanes: PackedByteArray = p.slice(pos, pos + n)
	pos += n
	var flags: PackedByteArray = p.slice(pos, pos + n)
	var events: Array[HitEvent] = []
	events.resize(n)
	for i in n:
		var e := HitEvent.make(idx[i], judg[i] as Judgement.Type, off[i], times[i], lanes[i] - 1,
				(flags[i] & FLAG_TAIL) != 0)
		e.is_strong = (flags[i] & FLAG_STRONG) != 0
		events[i] = e
	return {"entry": parsed, "events": events}


static func _u32(v: int) -> PackedByteArray:
	var b := PackedByteArray()
	b.resize(4)
	b.encode_u32(0, v)
	return b


static func _md5(data: PackedByteArray) -> PackedByteArray:
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_MD5)
	ctx.update(data)
	return ctx.finish()

## Sostituisce dst con src (rinomina). Sul disco locale rename sovrascrive in modo atomico
## (verificato su Windows: Godot usa MoveFileEx con REPLACE_EXISTING); se fallisce si riprova
## togliendo prima il vecchio file.
static func _replace_file(src: String, dst: String) -> bool:
	if DirAccess.rename_absolute(src, dst) == OK:
		return true
	if FileAccess.file_exists(dst):
		DirAccess.remove_absolute(dst)
	return DirAccess.rename_absolute(src, dst) == OK


# ------------------------------------------------------------------ interni

## Prima parte di ogni riga dell'indice: _serialize() mette sempre osu_path come prima chiave.
const LINE_PREFIX := "{\"osu_path\":"


## Riga JSON di una voce, con osu_path per primo (serve a _key_of_line) e chiavi nell'ordine di inserimento.
static func _serialize(entry: Dictionary) -> String:
	var ordered: Dictionary = {"osu_path": String(entry.get("osu_path", ""))}
	ordered.merge(entry)
	return JSON.stringify(ordered, "", false)


## Chiave di un percorso: com'è scritto nel JSON (virgolette ed escape compresi).
static func _path_key(osu_path: String) -> String:
	return JSON.stringify(osu_path)


## Chiave del percorso letta dalla riga SENZA decodificare il JSON ("" se la riga è malformata).
## Dentro una stringa JSON ogni " è preceduto da \, quindi la sequenza "," compare per la prima
## volta proprio dove finisce il valore di osu_path e comincia la chiave successiva.
static func _key_of_line(line: String) -> String:
	if not line.begins_with(LINE_PREFIX) or not line.ends_with("}"):
		return ""
	var start: int = LINE_PREFIX.length()
	var end: int = line.find("\",\"", start)
	if end < start:
		return ""
	return line.substr(start, end - start + 1)


## Aggiunge una voce nuova (già decodificata) e la sua riga.
func _append_entry(entry: Dictionary, line: String) -> void:
	_cache[_lines.size()] = entry
	if _last_played_ready:
		_note_played(entry)
	_add_line(line, _path_key(String(entry.get("osu_path", ""))))


## Aggiunge una riga all'indice in memoria. key = chiave del percorso.
func _add_line(line: String, key: String) -> void:
	var pos: int = _lines.size()
	_lines.append(line)
	var list: PackedInt32Array = _by_path.get(key, PackedInt32Array())
	list.append(pos)
	_by_path[key] = list  # i Packed si copiano per valore: va rimesso nel dizionario


## Voce alla posizione pos, decodificata al primo uso ({} se la riga non è JSON valido).
func _entry_at(pos: int) -> Dictionary:
	var cached: Variant = _cache.get(pos)
	if cached != null:
		return cached
	var d: Variant = JSON.parse_string(_lines[pos])
	if not d is Dictionary:
		push_warning("ScoreStorage: riga %d dell'indice illeggibile, ignorata" % (pos + 1))
		d = {}
	_cache[pos] = d
	return d


## Legge l'indice. false se il file è rotto (intestazione sbagliata o righe illeggibili).
func _read_index() -> bool:
	var text: String = FileAccess.get_file_as_string(index_path())
	var lines: PackedStringArray = text.split("\n", false)
	if lines.is_empty():
		return false
	var json := JSON.new()
	if json.parse(lines[0]) != OK or not json.data is Dictionary:
		return false
	var header: Dictionary = json.data
	if header.get("format", "") != FORMAT_NAME or int(header.get("version", -1)) != INDEX_VERSION:
		return false
	# Le righe non si decodificano qui (vedi _cache): si controlla solo la forma e si legge il percorso.
	for i in range(1, lines.size()):
		var line: String = lines[i]
		var key: String = _key_of_line(line)
		if key == "":
			return false
		_add_line(line, key)
	return true


func _header_line() -> String:
	return JSON.stringify({"format": FORMAT_NAME, "version": INDEX_VERSION})


func _write_index() -> bool:
	return _write_index_lines(_lines)


## Riscrive l'indice in modo atomico (.tmp + rinomina). Le righe sono già pronte: nessun stringify.
func _write_index_lines(lines: PackedStringArray) -> bool:
	var tmp: String = index_path() + ".tmp"
	var f: FileAccess = FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		return false
	f.store_line(_header_line())
	if not lines.is_empty():
		f.store_string("\n".join(lines))
		f.store_string("\n")
	var ok: bool = f.get_error() == OK
	f.close()
	if not ok:
		DirAccess.remove_absolute(tmp)
		return false
	return _replace_file(tmp, index_path())


func _replay_files() -> PackedStringArray:
	var out: PackedStringArray = []
	if not DirAccess.dir_exists_absolute(replay_dir()):
		return out
	for f in DirAccess.get_files_at(replay_dir()):
		if f.ends_with(REPLAY_EXT):
			out.append(replay_dir().path_join(f))
	return out


## Ricostruisce l'indice leggendo la voce salvata dentro ogni replay (ordine: per timestamp).
func _rebuild_from_replays() -> void:
	var found: Array[Dictionary] = []
	for path in _replay_files():
		var data: Dictionary = read_replay(path, false)
		if data.is_empty():
			push_warning("ScoreStorage: replay illeggibile ignorato: " + path)
			continue
		var entry: Dictionary = data["entry"]
		entry["id"] = path.get_file().get_basename()
		found.append(entry)
	found.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a.get("timestamp", 0)) < int(b.get("timestamp", 0)))
	for entry in found:
		_append_entry(entry, _serialize(entry))
	_write_index()
	last_load_status = "rebuilt"


## Migrazione da scores.json (versione 0.2: un array JSON di PlayResult.to_dict() con gli eventi).
## Le partite migrate si aggiungono a quelle già nell'indice.
func _migrate_legacy() -> void:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(legacy_path()))
	if not parsed is Array:
		# Vecchio file illeggibile: non lo butto, lo metto da parte e continuo con quello che ho.
		push_warning("ScoreStorage: scores.json illeggibile, conservato come backup")
		_backup_legacy()
		_write_index()
		last_load_status = "legacy_corrupt"
		return
	DirAccess.make_dir_recursive_absolute(replay_dir())
	var before: int = _lines.size()
	var new_replays: PackedStringArray = []
	for d: Variant in parsed:
		if not d is Dictionary:
			continue
		var r: PlayResult = PlayResult.from_dict(d)
		var entry: Dictionary = entry_from_result(r)
		var id: String = _new_id(r.timestamp)
		entry["id"] = id
		if not write_replay(replay_path(id), entry, r.hit_events):
			push_error("ScoreStorage: migrazione interrotta, scores.json lasciato com'era")
			_abort_migration(before, new_replays)
			return
		new_replays.append(replay_path(id))
		_append_entry(entry, _serialize(entry))
	if not _write_index():
		push_error("ScoreStorage: indice della migrazione non scritto, scores.json lasciato com'era")
		_abort_migration(before, new_replays)
		return
	# Verifica PRIMA di toccare il vecchio file: rileggo l'indice appena scritto.
	var check := ScoreStorage.new(root)
	if not check._read_index() or check._lines.size() != _lines.size():
		push_error("ScoreStorage: verifica della migrazione fallita, scores.json lasciato com'era")
		_abort_migration(before, new_replays)
		return
	_backup_legacy()
	last_load_status = "migrated"


## Migrazione fallita: tolgo i replay appena scritti, torno all'indice di prima e lascio
## scores.json dov'è (al prossimo avvio si riprova).
func _abort_migration(keep: int, new_replays: PackedStringArray) -> void:
	for p in new_replays:
		DirAccess.remove_absolute(p)
	var kept: PackedStringArray = _lines.slice(0, keep)
	_clear_memory()
	for line in kept:
		_add_line(line, _key_of_line(line))
	_write_index()
	last_load_status = "migration_failed"


func _clear_memory() -> void:
	_cache.clear()
	_lines.clear()
	_by_path.clear()
	_last_played.clear()
	_last_played_ready = false


func _backup_legacy() -> void:
	var bak: String = root.path_join(LEGACY_BACKUP)
	if FileAccess.file_exists(bak):
		# c'è già un backup (migrazione precedente): non lo sovrascrivo, uso un nome nuovo
		bak = root.path_join("scores.%d.json.bak" % int(Time.get_unix_time_from_system()))
	DirAccess.rename_absolute(legacy_path(), bak)


## Id unico e ordinabile: timestamp in secondi + contatore/caso, controllando i file esistenti.
func _new_id(timestamp: int) -> String:
	var base: int = timestamp if timestamp > 0 else int(Time.get_unix_time_from_system())
	var id: String = ""
	for _attempt in 64:
		id = "%d_%04x" % [base, randi() & 0xFFFF]
		if not FileAccess.file_exists(replay_path(id)):
			return id
	# 64 collisioni di fila sono praticamente impossibili: aggiungo i microsecondi
	return "%s_%d" % [id, Time.get_ticks_usec()]
