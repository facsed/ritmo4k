## Parser dei chart StepMania (.sm e .ssc) -> BeatmapData 4K, scritto da zero sul formato.
##
## - Solo "dance-single" (4 colonne), con qualunque numero di righe per misura.
## - Ogni chart ha percorso virtuale "<file>.ssc#<n>" (n = posizione tra i dance-single del file):
##   così la libreria tratta ogni difficoltà come una mappa a sé. parse_file() accetta entrambi.
## - Note: 1 tap; 2..3 hold; 4..3 roll (trattato come hold); M mina (salvata in BeatmapData.mines);
##   F e L ignorate; keysound "[..]" e modificatori "{..}" scartati.
## - Oggetti dentro #WARPS o #FAKES (o in un warp ricavato da BPM/stop negativi) non sono
##   giudicabili: si scartano. Oggetti prima dell'inizio dell'audio (tempo < 0) si scartano con avviso.
## - #SCROLLS e #SPEEDS diventano punti verdi (SV) con valori >= 0 (niente scorrimento inverso).
## - In .ssc ogni #NOTEDATA può avere il proprio timing (BPMS, STOPS, DELAYS, WARPS, SCROLLS, SPEEDS,
##   FAKES, OFFSET): ogni tag presente nel chart sostituisce quello del brano, gli altri restano.
class_name SmParser
extends RefCounted

const SUPPORTED_AUDIO: PackedStringArray = ["ogg", "mp3", "wav"]
const UNSUPPORTED_AUDIO: PackedStringArray = ["flac", "m4a", "aac", "wma", "opus", "mp4"]
const IMAGE_EXT: PackedStringArray = ["png", "jpg", "jpeg", "bmp", "webp"]
## I chart StepMania non hanno OD: si usa un valore medio (finestre simili a un "giudizio 4").
const DEFAULT_OD := 7.0

## Fornisce le impostazioni runtime senza che il core conosca gli autoload: una Callable senza
## argomenti che restituisce {"mines": bool, "compensation_ms": float, "pack_offsets": Dictionary}.
## La imposta la libreria all'avvio; se non è valida valgono i default (mine spente, 0 ms).
static var settings_provider: Callable = Callable()


# ------------------------------------------------------------------ percorsi

## File reale di un percorso chart ("a/b.ssc#2" -> "a/b.ssc").
static func file_of(chart_path: String) -> String:
	var h: int = chart_path.rfind("#")
	if h > 0 and chart_path.substr(h + 1).is_valid_int():
		return chart_path.substr(0, h)
	return chart_path


## Indice del chart dentro il file (-1 se il percorso non ha "#n").
static func chart_index_of(chart_path: String) -> int:
	var h: int = chart_path.rfind("#")
	if h > 0 and chart_path.substr(h + 1).is_valid_int():
		return chart_path.substr(h + 1).to_int()
	return -1


static func make_chart_path(file: String, index: int) -> String:
	return "%s#%d" % [file, index]


static func is_sm_file(path: String) -> bool:
	var ext: String = file_of(path).get_extension().to_lower()
	return ext == "sm" or ext == "ssc"


## Pack di un file dentro "…/songs/<Pack>/<Canzone>/<file>": "" se sta direttamente in
## "songs/<Canzone>/" (mappa singola) o fuori da una cartella "songs".
static func pack_from_path(path: String) -> String:
	var p: String = file_of(path).replace("\\", "/")
	var k: int = p.find("/songs/")
	if k < 0:
		return ""
	var rest: PackedStringArray = p.substr(k + 7).split("/", false)
	return rest[0] if rest.size() >= 3 else ""


# ------------------------------------------------------------------ ingressi

## Un chart (quello indicato da "#n", o il primo). null se il file manca o non ha dance-single.
static func parse_file(chart_path: String, headers_only: bool = false) -> BeatmapData:
	var file: String = file_of(chart_path)
	var idx: int = maxi(chart_index_of(chart_path), 0)
	var all: Array[BeatmapData] = parse_file_all(file, headers_only, idx)
	if all.is_empty():
		return null
	return all[0]


## Tutti i dance-single del file (o solo quello con indice only_index, se >= 0).
## Sicuro per i thread (nessuno stato scritto; legge solo settings_provider).
static func parse_file_all(file: String, headers_only: bool = false, only_index: int = -1) -> Array[BeatmapData]:
	var out: Array[BeatmapData] = []
	if not FileAccess.file_exists(file):
		return out
	var bytes: PackedByteArray = FileAccess.get_file_as_bytes(file)
	if bytes.is_empty():
		return out
	var cfg: Dictionary = _settings()
	var pack: String = pack_from_path(file)
	var extra: float = SmOffset.compensation_ms(float(cfg["compensation_ms"]), cfg["pack_offsets"], pack)
	out = parse_text_all(bytes.get_string_from_utf8(), file.get_extension().to_lower() == "ssc",
			file.get_base_dir(), headers_only, only_index, pack, extra, bool(cfg["mines"]), file)
	for b in out:
		_resolve_files(b)
	return out


## Il parser vero e proprio, da testo. extra_offset_ms = compensazione utente già risolta.
static func parse_text_all(text: String, is_ssc: bool, folder: String = "", headers_only: bool = false,
		only_index: int = -1, pack_name: String = "", extra_offset_ms: float = 0.0,
		mines_enabled: bool = false, file_path: String = "") -> Array[BeatmapData]:
	var out: Array[BeatmapData] = []
	var tags: Array = SmLexer.tokenize(text)
	var song: Dictionary = {}
	var charts: Array = []
	var cur: Dictionary = {}
	for entry: Array in tags:
		var name: String = entry[0]
		var params: PackedStringArray = entry[1]
		if is_ssc:
			if name == "NOTEDATA":
				cur = {"tags": {}, "notes": "", "type": "", "desc": "", "diff": "", "meter": "0"}
				charts.append(cur)
			elif cur.is_empty():
				song[name] = params[0] if params.size() > 0 else ""
			else:
				var v: String = params[0] if params.size() > 0 else ""
				match name:
					"STEPSTYPE": cur["type"] = v
					"DESCRIPTION": cur["desc"] = v
					"DIFFICULTY": cur["diff"] = v
					"METER": cur["meter"] = v
					"NOTES": cur["notes"] = v
					_: (cur["tags"] as Dictionary)[name] = v
		else:
			if name == "NOTES" and params.size() >= 6:
				charts.append({"tags": {}, "type": params[0], "desc": params[1], "diff": params[2],
						"meter": params[3], "notes": params[params.size() - 1]})
			else:
				song[name] = params[0] if params.size() > 0 else ""
	var dance_index: int = 0
	for c: Dictionary in charts:
		if String(c["type"]).strip_edges().to_lower() != "dance-single":
			continue
		var idx: int = dance_index
		dance_index += 1
		if only_index >= 0 and idx != only_index:
			continue
		var b: BeatmapData = _build_chart(song, c, folder, headers_only, pack_name, extra_offset_ms, mines_enabled,
				"ssc" if is_ssc else "sm")
		if file_path != "":
			b.osu_path = make_chart_path(file_path, idx)
		out.append(b)
	return out


# ------------------------------------------------------------------ costruzione di un chart

static func _tag(song: Dictionary, chart: Dictionary, key: String) -> String:
	var ct: Dictionary = chart["tags"]
	if ct.has(key):
		return String(ct[key])
	return String(song.get(key, ""))


static func _build_chart(song: Dictionary, chart: Dictionary, folder: String, headers_only: bool,
		pack_name: String, extra_offset_ms: float, mines_enabled: bool, format: String) -> BeatmapData:
	var b := BeatmapData.new()
	b.mode = BeatmapData.Mode.MANIA
	b.circle_size = 4.0
	b.overall_difficulty = DEFAULT_OD
	b.folder_path = folder
	b.pack_name = pack_name
	b.source_format = format
	b.mines_active = mines_enabled
	b.format_version = 14
	# titolo/artista: il testo originale va in *_unicode, la traslitterazione (se c'è) in title/artist
	var title: String = String(song.get("TITLE", "")).strip_edges()
	var translit: String = String(song.get("TITLETRANSLIT", "")).strip_edges()
	b.title = translit if translit != "" else title
	b.title_unicode = title if translit != "" else ""
	var artist: String = String(song.get("ARTIST", "")).strip_edges()
	var artist_tr: String = String(song.get("ARTISTTRANSLIT", "")).strip_edges()
	b.artist = artist_tr if artist_tr != "" else artist
	b.artist_unicode = artist if artist_tr != "" else ""
	b.creator = String(chart["tags"].get("CREDIT", song.get("CREDIT", ""))).strip_edges()
	var diff: String = String(chart["diff"]).strip_edges()
	var desc: String = String(chart["desc"]).strip_edges()
	if diff == "" or (diff.to_lower() == "edit" and desc != ""):
		diff = desc if desc != "" else diff
	var meter: int = int(String(chart["meter"]).strip_edges().to_float())
	b.version = ("%s %d" % [diff, meter]).strip_edges() if diff != "" else "Livello %d" % meter
	b.audio_filename = String(song.get("MUSIC", "")).strip_edges()
	var bg: String = String(song.get("BACKGROUND", "")).strip_edges()
	b.background_filename = bg if bg != "" else String(song.get("BANNER", "")).strip_edges()
	var sample: float = String(song.get("SAMPLESTART", "")).strip_edges().to_float()
	b.preview_time_ms = roundi(sample * 1000.0) if sample > 0.0 else -1

	var offset_s: float = _num(_tag(song, chart, "OFFSET"))
	var offset_ms: float = SmOffset.total_offset_ms(offset_s, 0.0, {}, "") + extra_offset_ms
	var bpms: Array = _pairs(_tag(song, chart, "BPMS"))
	var stops: Array = _pairs(_tag(song, chart, "STOPS"))
	stops.append_array(_pairs(_tag(song, chart, "FREEZES")))
	var delays: Array = _pairs(_tag(song, chart, "DELAYS"))
	var warps: Array = _pairs(_tag(song, chart, "WARPS"))
	var fakes: Array = _pairs(_tag(song, chart, "FAKES"))
	var timing: SmTiming = SmTiming.build(bpms, stops, delays, warps)
	_build_timing_points(b, timing, _pairs(_tag(song, chart, "SCROLLS")), _pairs(_tag(song, chart, "SPEEDS")), offset_ms)
	b.headers_only = headers_only
	if headers_only:
		return b
	_parse_notes(String(chart["notes"]), timing, fakes, offset_ms, b)
	b.sort_and_reindex()
	b.content_hash = _content_hash(b)
	return b


## Punti rossi (BPM normalizzati) e verdi (scroll x speed, mai negativi).
static func _build_timing_points(b: BeatmapData, timing: SmTiming, scrolls: Array, speeds: Array, offset_ms: float) -> void:
	var scr: Array = SmTiming._sorted(scrolls)
	var spd: Array = SmTiming._sorted(speeds)
	var beats: Dictionary = {}
	var red_beats: Dictionary = {}
	for p in timing.bpm_changes:
		beats[(p as PackedFloat64Array)[0]] = true
		red_beats[(p as PackedFloat64Array)[0]] = true
	var sv_beats: Dictionary = {}
	for s in scr:
		beats[(s as PackedFloat64Array)[0]] = true
		sv_beats[(s as PackedFloat64Array)[0]] = true
	for s in spd:
		beats[(s as PackedFloat64Array)[0]] = true
		sv_beats[(s as PackedFloat64Array)[0]] = true
	var keys: Array = beats.keys()
	keys.sort()
	for beat: float in keys:
		var t_ms: float = timing.beat_to_ms(beat) + offset_ms
		if red_beats.has(beat):
			var tp := TimingPointData.new()
			tp.time_ms = t_ms
			tp.uninherited = true
			tp.beat_length = 60000.0 / timing.bpm_at(beat)
			b.timing_points.append(tp)
		var sv: float = maxf(0.0, _value_at(scr, beat, 1.0)) * maxf(0.0, _value_at(spd, beat, 1.0))
		# dopo un punto rosso l'SV si azzera a 1: va riaffermato se diverso
		if sv_beats.has(beat) or not is_equal_approx(sv, 1.0):
			var g := TimingPointData.new()
			g.time_ms = t_ms
			g.uninherited = false
			g.sv = sv
			g.beat_length = -100.0 / sv if sv > 0.0 else -100000.0
			b.timing_points.append(g)


## Valore dell'ultimo elemento con battito <= beat (altrimenti il default).
static func _value_at(sorted_list: Array, beat: float, default_value: float) -> float:
	var v: float = default_value
	for e in sorted_list:
		if (e as PackedFloat64Array)[0] <= beat + SmTiming.EPS:
			v = (e as PackedFloat64Array)[1]
		else:
			break
	return v


static func _parse_notes(data: String, timing: SmTiming, fakes: Array, offset_ms: float, b: BeatmapData) -> void:
	var open_beat: PackedFloat64Array = PackedFloat64Array([-1.0, -1.0, -1.0, -1.0])
	var open_valid: Array[bool] = [false, false, false, false]
	var open_roll: Array[bool] = [false, false, false, false]
	var orphans: int = 0
	var negative: int = 0
	var bad_rows: int = 0
	var measures: PackedStringArray = data.split(",")
	for m in measures.size():
		var rows: PackedStringArray = PackedStringArray()
		for line in measures[m].split("\n"):
			var clean: String = _strip_extras(line.strip_edges())
			if clean == "":
				continue
			if clean.length() < 4:
				bad_rows += 1
				continue
			rows.append(clean.left(4))
		var n: int = rows.size()
		for i in n:
			var beat: float = 4.0 * (float(m) + float(i) / float(n))
			var row: String = rows[i]
			for col in 4:
				var ch: String = row[col]
				if ch == "0":
					continue
				var valid: bool = not timing.is_warped(beat) and not _in_ranges(fakes, beat)
				match ch:
					"1":
						if valid and not _add_object(b, timing, beat, -1.0, col, offset_ms):
							negative += 1
					"2", "4":
						if open_beat[col] >= 0.0:
							orphans += 1
							if open_valid[col] and not _add_object(b, timing, open_beat[col], -1.0, col, offset_ms):
								negative += 1
						open_beat[col] = beat
						open_valid[col] = valid
						open_roll[col] = ch == "4"
					"3":
						if open_beat[col] >= 0.0:
							if open_valid[col] and not _add_object(b, timing, open_beat[col], beat, col, offset_ms):
								negative += 1
							open_beat[col] = -1.0
					"M":
						if valid:
							var t_ms: int = roundi(timing.beat_to_ms(beat) + offset_ms)
							if t_ms >= 0:
								b.mines.append(Vector2i(t_ms, col))
					_:
						pass  # F (fake), L (lift) e simboli sconosciuti: ignorati
	for col in 4:
		if open_beat[col] >= 0.0:
			orphans += 1
			if open_valid[col] and not _add_object(b, timing, open_beat[col], -1.0, col, offset_ms):
				negative += 1
	if orphans > 0:
		b.warnings.append("%d hold senza fine trasformati in note singole" % orphans)
	if negative > 0:
		b.warnings.append("%d oggetti prima dell'inizio dell'audio scartati" % negative)
	if bad_rows > 0:
		b.warnings.append("%d righe di note malformate ignorate" % bad_rows)


## Aggiunge tap (end_beat < 0) o hold. false se l'oggetto cade prima dell'audio (scartato).
static func _add_object(b: BeatmapData, timing: SmTiming, beat: float, end_beat: float, col: int, offset_ms: float) -> bool:
	var t_ms: int = roundi(timing.beat_to_ms(beat) + offset_ms)
	if t_ms < 0:
		return false
	var o := HitObjectData.new()
	o.kind = HitObjectData.Kind.NOTE
	o.time_ms = t_ms
	o.column = col
	if end_beat >= 0.0:
		var e_ms: int = roundi(timing.beat_to_ms(end_beat) + offset_ms)
		if e_ms > t_ms:
			o.kind = HitObjectData.Kind.HOLD
			o.end_time_ms = e_ms
	b.hit_objects.append(o)
	return true


## Toglie keysound "[..]" e modificatori "{..}" da una riga di note.
static func _strip_extras(line: String) -> String:
	if not line.contains("[") and not line.contains("{"):
		return line
	var out: String = ""
	var depth_sq: int = 0
	var depth_br: int = 0
	for ch in line:
		if ch == "[":
			depth_sq += 1
		elif ch == "]":
			depth_sq = maxi(0, depth_sq - 1)
		elif ch == "{":
			depth_br += 1
		elif ch == "}":
			depth_br = maxi(0, depth_br - 1)
		elif depth_sq == 0 and depth_br == 0:
			out += ch
	return out


static func _in_ranges(ranges: Array, beat: float) -> bool:
	for r in ranges:
		var s: float = (r as PackedFloat64Array)[0]
		if beat >= s - SmTiming.EPS and beat < s + (r as PackedFloat64Array)[1] - SmTiming.EPS:
			return true
	return false


## SHA-256 su (colonna, distanza dall'oggetto precedente, durata) di ogni oggetto.
static func _content_hash(b: BeatmapData) -> String:
	var buf := PackedByteArray()
	buf.resize(b.hit_objects.size() * 12)
	var prev: int = 0
	var pos: int = 0
	for o in b.hit_objects:
		buf.encode_s32(pos, o.column)
		buf.encode_s32(pos + 4, o.time_ms - prev)
		buf.encode_s32(pos + 8, o.duration_ms())
		prev = o.time_ms
		pos += 12
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	if not buf.is_empty():
		ctx.update(buf)
	return ctx.finish().hex_encode()


# ------------------------------------------------------------------ valori dei tag

static func _num(s: String) -> float:
	var t: String = s.strip_edges()
	return t.to_float() if t.is_valid_float() else 0.0


## "b=v,b=v" -> [[b, v, (altri)], ...]; le voci non numeriche si saltano.
static func _pairs(s: String) -> Array:
	var out: Array = []
	for item in s.split(",", false):
		var parts: PackedStringArray = item.strip_edges().split("=")
		if parts.size() < 2:
			continue
		var nums: PackedFloat64Array = PackedFloat64Array()
		var ok: bool = true
		for p in parts:
			var t: String = p.strip_edges()
			if not t.is_valid_float():
				ok = false
				break
			nums.append(t.to_float())
		if ok:
			out.append(nums)
	return out


static func _settings() -> Dictionary:
	var cfg: Dictionary = {"mines": false, "compensation_ms": 0.0, "pack_offsets": {}}
	if settings_provider.is_valid():
		var got: Variant = settings_provider.call()
		if got is Dictionary:
			for k: String in cfg:
				if (got as Dictionary).has(k):
					cfg[k] = got[k]
	return cfg


# ------------------------------------------------------------------ file collegati

## Risolve audio e sfondo nella cartella ignorando maiuscole/minuscole (Android distingue), con
## ripiego: primo file audio supportato; sfondo = file "*bg*"/"*background*", poi "*bn*"/"*banner*".
## Aggiunge avvisi (non bloccanti) per audio mancante o in un formato non supportato.
static func _resolve_files(b: BeatmapData) -> void:
	var files: PackedStringArray = DirAccess.get_files_at(b.folder_path)
	var lower: Dictionary = {}
	for f in files:
		lower[f.to_lower()] = f
	if b.audio_filename != "" and lower.has(b.audio_filename.to_lower()):
		b.audio_filename = lower[b.audio_filename.to_lower()]
	elif b.audio_filename == "" or not FileAccess.file_exists(b.audio_path()):
		var fallback: String = ""
		for f in files:
			if f.get_extension().to_lower() in SUPPORTED_AUDIO:
				fallback = f
				break
		if fallback != "":
			b.audio_filename = fallback
	var ext: String = b.audio_filename.get_extension().to_lower()
	if b.audio_filename == "":
		b.warnings.append("nessun file audio trovato")
	elif ext in UNSUPPORTED_AUDIO:
		b.warnings.append("audio .%s non supportato: converti in .ogg o .mp3" % ext)
	# Nel gioco esportato l'audio incluso (res://) è già convertito: resta solo il suo .import.
	elif not FileAccess.file_exists(b.audio_path()) and not (b.audio_path().begins_with("res://") and FileAccess.file_exists(b.audio_path() + ".import")):
		b.warnings.append("file audio mancante: " + b.audio_filename)
	if b.background_filename != "" and lower.has(b.background_filename.to_lower()):
		b.background_filename = lower[b.background_filename.to_lower()]
	elif b.background_filename == "" or not FileAccess.file_exists(b.background_path()):
		b.background_filename = ""
		for words: Array in [["background", "bg"], ["banner", "bn"]]:
			for f in files:
				if f.get_extension().to_lower() not in IMAGE_EXT:
					continue
				var base: String = f.get_basename().to_lower()
				for w: String in words:
					if base.contains(w):
						b.background_filename = f
						break
				if b.background_filename != "":
					break
			if b.background_filename != "":
				break


## Avviso di audio non supportato del chart (testo vuoto se va tutto bene).
static func audio_warning(b: BeatmapData) -> String:
	return "; ".join(b.warnings)
