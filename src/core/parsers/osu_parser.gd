## Parser dei file .osu (formato v14, tollerante con versioni precedenti e con l'export lazer v128).
## Proprietario: Agent A. Supporta solo il 4K (Mode 3, CircleSize 4).
##
## Uso:
##   var b := OsuParser.parse_file("user://songs/x/mappa.osu")
##   if b == null: print(OsuParser.last_error)
##
## Tolleranza: BOM UTF-8, fine riga Windows (\r\n), righe rotte (contate in last_skipped_lines
## e saltate), intestazione mancante (si assume v14), versioni < 5 (+24 ms a tutti i tempi,
## come LegacyBeatmapDecoder.EARLY_VERSION_TIMING_OFFSET), valori di difficoltà fuori scala (limitati).
##
## Maschere verificate su ppy/osu (osu.Game/Beatmaps/Legacy/LegacyHitObjectType.cs e
## LegacyHitSoundType.cs):
##   type:     1 cerchio, 2 slider, 4 nuovo combo, 8 spinner, 16|32|64 salto colori combo, 128 nota lunga 4K.
##             Precedenza come nel decoder: cerchio > slider > spinner > nota lunga.
##   hitSound: 1 normale, 2 whistle, 4 finish, 8 clap.
class_name OsuParser
extends RefCounted

const TYPE_CIRCLE := 1
const TYPE_SLIDER := 2
const TYPE_NEW_COMBO := 4
const TYPE_SPINNER := 8
const TYPE_COMBO_OFFSET := 112
const TYPE_HOLD := 128

const HITSOUND_NORMAL := 1
const HITSOUND_WHISTLE := 2
const HITSOUND_FINISH := 4
const HITSOUND_CLAP := 8

## Le mappe v4 e precedenti hanno tutti i tempi spostati di 24 ms (correzione storica del client).
const EARLY_VERSION_TIMING_OFFSET := 24

## Ultimo errore (vuoto se l'ultima lettura è andata bene).
static var last_error: String = ""
## Righe di [HitObjects] e [TimingPoints] scartate nell'ultima lettura.
static var last_skipped_lines: int = 0


## Legge un file .osu. headers_only = true legge solo General/Metadata/Difficulty/Events
## (veloce, per la libreria). Restituisce null se il file non è valido o non è 4K.
static func parse_file(path: String, headers_only: bool = false) -> BeatmapData:
	var report: Dictionary = {}
	var b: BeatmapData = parse_file_report(path, headers_only, report)
	last_error = report.get("error", "")
	last_skipped_lines = report.get("skipped", 0)
	return b


## Come parse_text ma da testo (utile nei test).
static func parse_text(text: String, folder: String = "", headers_only: bool = false) -> BeatmapData:
	var report: Dictionary = {}
	var b: BeatmapData = parse_text_report(text, folder, headers_only, report)
	last_error = report.get("error", "")
	last_skipped_lines = report.get("skipped", 0)
	return b


## Versione "sicura per i thread" di parse_file: non tocca le variabili statiche,
## scrive errore e righe saltate in report ({"error": String, "skipped": int}).
## La usa la libreria durante la scansione in background.
static func parse_file_report(path: String, headers_only: bool, report: Dictionary) -> BeatmapData:
	report["error"] = ""
	report["skipped"] = 0
	# I chart StepMania (.sm/.ssc, anche "file.ssc#n") li legge SmParser: così ogni chiamante
	# (anteprima, risultati...) funziona senza sapere da che formato arriva la mappa.
	if SmParser.is_sm_file(path):
		var sm: BeatmapData = SmParser.parse_file(path, headers_only)
		if sm == null:
			report["error"] = "Chart StepMania non leggibile: " + path
		return sm
	if not FileAccess.file_exists(path):
		report["error"] = "File non trovato: " + path
		return null
	var bytes: PackedByteArray = FileAccess.get_file_as_bytes(path)
	if bytes.is_empty():
		report["error"] = "File vuoto o illeggibile: " + path
		return null
	var b: BeatmapData = parse_text_report(bytes.get_string_from_utf8(), path.get_base_dir(), headers_only, report)
	if b != null:
		b.osu_path = path
	return b


## Il parser vero e proprio (thread-safe: nessuno stato statico).
static func parse_text_report(text: String, folder: String, headers_only: bool, report: Dictionary) -> BeatmapData:
	report["error"] = ""
	report["skipped"] = 0
	# BOM UTF-8 (U+FEFF) all'inizio: va tolto, altrimenti la prima riga non viene riconosciuta.
	if text.begins_with(char(0xFEFF)):
		text = text.substr(1)
	var b := BeatmapData.new()
	b.folder_path = folder
	b.headers_only = headers_only
	# Senza riga "Mode:" la mappa è della modalità standard (rifiutata più sotto).
	b.mode = BeatmapData.Mode.STANDARD

	var section: String = ""
	var timing_lines: PackedStringArray = []
	var hit_lines: PackedStringArray = []
	var header_seen: bool = false
	var has_approach_rate: bool = false
	# Con headers_only si taglia il testo all'inizio di [HitObjects] (la sezione più lunga, l'ultima
	# nei file reali) PRIMA di spezzarlo in righe: niente stringhe allocate per gli oggetti.
	# Misurato su mappe da 1.200 note: solo intestazioni da ~0,8 ms a ~0,05 ms
	# (tests/unit/perf/test_perf_parser.gd). Un file con sezioni dopo gli oggetti perderebbe solo quelle.
	if headers_only:
		var objects_at: int = text.find("\n[HitObjects]")
		if objects_at >= 0:
			text = text.substr(0, objects_at)
	for raw_line: String in text.split("\n"):
		var line: String = raw_line.strip_edges()
		if line.is_empty() or line.begins_with("//"):
			continue
		if not header_seen:
			header_seen = true
			var pos: int = line.find("osu file format v")
			if pos >= 0:
				var v: String = line.substr(pos + "osu file format v".length()).strip_edges()
				b.format_version = v.to_int() if v.is_valid_int() else 14
				continue
			# intestazione mancante: si prova comunque, come v14
			b.format_version = 14
		if line.begins_with("[") and line.ends_with("]"):
			section = line.substr(1, line.length() - 2).strip_edges()
			continue
		match section:
			"General", "Metadata", "Difficulty":
				if _parse_key_value(b, line):
					has_approach_rate = true
			"Events":
				_parse_event(b, line)
			"TimingPoints":
				if not headers_only:
					timing_lines.append(line)
			"HitObjects":
				if not headers_only:
					hit_lines.append(line)

	if b.mode != BeatmapData.Mode.MANIA:
		report["error"] = "Modalità non supportata (Mode=%d): serve una mappa 4K (Mode=3)" % b.mode
		return null
	_clamp_difficulty(b, has_approach_rate)
	if b.key_count() != 4:
		report["error"] = "Mappa a %d tasti: sono supportate solo quelle a 4" % b.key_count()
		return null

	var offset: int = EARLY_VERSION_TIMING_OFFSET if b.format_version < 5 else 0
	if offset != 0:
		if b.preview_time_ms != -1:
			b.preview_time_ms += offset
		for i in b.breaks.size():
			b.breaks[i] = b.breaks[i] + Vector2i(offset, offset)
	if headers_only:
		return b

	var skipped: int = 0
	# --- timing point: ordinati per tempo; a parità il rosso prima del verde, poi ordine del file
	var points: Array[TimingPointData] = []
	for line in timing_lines:
		var tp: TimingPointData = _parse_timing_point(line, offset)
		if tp == null:
			skipped += 1
		else:
			points.append(tp)
	var order: Array[int] = []
	for i in points.size():
		order.append(i)
	order.sort_custom(func(x: int, y: int) -> bool:
		var a: TimingPointData = points[x]
		var c: TimingPointData = points[y]
		if a.time_ms != c.time_ms:
			return a.time_ms < c.time_ms
		if a.uninherited != c.uninherited:
			return a.uninherited
		return x < y)
	for i in order:
		b.timing_points.append(points[i])

	# --- oggetti
	for line in hit_lines:
		var o: HitObjectData = _parse_hit_object(b, line, offset)
		if o == null:
			skipped += 1
		else:
			b.hit_objects.append(o)
	report["skipped"] = skipped
	b.sort_and_reindex()
	if b.hit_objects.is_empty():
		report["error"] = "Nessun oggetto valido nella mappa"
		return null
	return b


## Restituisce true se ha letto ApproachRate (serve per il default AR = OD delle mappe vecchie).
static func _parse_key_value(b: BeatmapData, line: String) -> bool:
	var pos: int = line.find(":")
	if pos <= 0:
		return false
	var k: String = line.substr(0, pos).strip_edges()
	var v: String = line.substr(pos + 1).strip_edges()
	match k:
		"AudioFilename": b.audio_filename = v
		"PreviewTime": b.preview_time_ms = _to_int(v, -1)
		"AudioLeadIn": b.audio_lead_in_ms = _to_int(v, 0)
		"Mode":
			var m: int = _to_int(v, -1)
			b.mode = (m if m >= 0 and m <= 3 else 0) as BeatmapData.Mode
		"Title": b.title = v
		"TitleUnicode": b.title_unicode = v
		"Artist": b.artist = v
		"ArtistUnicode": b.artist_unicode = v
		"Creator": b.creator = v
		"Version": b.version = v
		"Source": b.source = v
		"Tags": b.tags = v
		"BeatmapID": b.beatmap_id = _to_int(v, -1)
		"BeatmapSetID": b.beatmap_set_id = _to_int(v, -1)
		"HPDrainRate": b.hp_drain = _to_float(v, b.hp_drain)
		"CircleSize": b.circle_size = _to_float(v, b.circle_size)
		"OverallDifficulty": b.overall_difficulty = _to_float(v, b.overall_difficulty)
		"ApproachRate":
			b.approach_rate = _to_float(v, b.approach_rate)
			return true
		"SliderMultiplier": b.slider_multiplier = _to_float(v, b.slider_multiplier)
		"SliderTickRate": b.slider_tick_rate = _to_float(v, b.slider_tick_rate)
	return false


## Limiti come in LegacyBeatmapDecoder: HP/OD/AR 0..10, CS 1..18 (numero di tasti),
## SliderMultiplier 0,4..3,6, SliderTickRate 0,5..8. Senza ApproachRate, AR = OD.
static func _clamp_difficulty(b: BeatmapData, has_approach_rate: bool) -> void:
	b.hp_drain = clampf(b.hp_drain, 0.0, 10.0)
	b.circle_size = clampf(b.circle_size, 1.0, 18.0)
	b.overall_difficulty = clampf(b.overall_difficulty, 0.0, 10.0)
	if not has_approach_rate:
		b.approach_rate = b.overall_difficulty
	b.approach_rate = clampf(b.approach_rate, 0.0, 10.0)
	b.slider_multiplier = clampf(b.slider_multiplier, 0.4, 3.6)
	b.slider_tick_rate = clampf(b.slider_tick_rate, 0.5, 8.0)


static func _parse_event(b: BeatmapData, line: String) -> void:
	var f: PackedStringArray = line.split(",")
	if f.size() < 3:
		return
	var kind: String = f[0].strip_edges()
	if (kind == "0" or kind == "Background") and b.background_filename == "":
		b.background_filename = _clean_filename(f[2])
	elif kind == "2" or kind == "Break":
		if f[1].strip_edges().is_valid_float() and f[2].strip_edges().is_valid_float():
			var start: int = roundi(f[1].to_float())
			var fine: int = maxi(start, roundi(f[2].to_float()))
			b.breaks.append(Vector2i(start, fine))


static func _clean_filename(s: String) -> String:
	return s.strip_edges().trim_prefix("\"").trim_suffix("\"").replace("\\", "/")


static func _parse_timing_point(line: String, offset: int) -> TimingPointData:
	var f: PackedStringArray = line.split(",")
	if f.size() < 2:
		return null
	var t_text: String = f[0].strip_edges()
	var bl_text: String = f[1].strip_edges()
	if not t_text.is_valid_float():
		return null
	var tp := TimingPointData.new()
	tp.time_ms = t_text.to_float() + offset
	# "NaN" è ammesso nei punti verdi (alcune mappe lo usano per disattivare i tick).
	var is_nan_bl: bool = bl_text.to_lower() == "nan"
	if not is_nan_bl and not bl_text.is_valid_float():
		return null
	tp.beat_length = NAN if is_nan_bl else bl_text.to_float()
	if f.size() > 2:
		var m: String = f[2].strip_edges()
		tp.meter = 4 if (m.is_empty() or m[0] == "0" or not m.is_valid_int()) else maxi(1, m.to_int())
	if f.size() > 3: tp.sample_set = _to_int(f[3], 0)
	if f.size() > 5: tp.volume = _to_int(f[5], 100)
	# come il decoder: è rosso se il campo manca o se inizia con "1"
	tp.uninherited = f.size() < 7 or f[6].strip_edges().begins_with("1")
	if f.size() > 7: tp.kiai = (_to_int(f[7], 0) & 1) != 0
	if tp.uninherited:
		if is_nan_bl or tp.beat_length <= 0.0:
			return null
		# limiti di TimingControlPoint.BeatLength
		tp.beat_length = clampf(tp.beat_length, 6.0, 60000.0)
		tp.sv = 1.0
	else:
		# SV = -100 / beatLength, senza limite alto (le mappe SV estreme usano -10000 ecc.)
		tp.sv = -100.0 / tp.beat_length if (not is_nan_bl and tp.beat_length < 0.0) else 1.0
	return tp


static func _parse_hit_object(b: BeatmapData, line: String, offset: int) -> HitObjectData:
	var f: PackedStringArray = line.split(",")
	if f.size() < 4:
		return null
	for i in 4:
		f[i] = f[i].strip_edges()
	if not f[0].is_valid_float() or not f[2].is_valid_float() or not f[3].is_valid_int():
		return null
	var o := HitObjectData.new()
	var x: float = f[0].to_float()
	var start: float = f[2].to_float() + offset
	o.time_ms = roundi(start)
	var type: int = f[3].to_int() & ~(TYPE_COMBO_OFFSET | TYPE_NEW_COMBO)
	o.hitsound = _to_int(f[4], 0) if f.size() > 4 else 0

	var keys: int = b.key_count()
	o.column = clampi(floori(x * keys / 512.0), 0, keys - 1)
	if type & TYPE_CIRCLE:
		o.kind = HitObjectData.Kind.NOTE
	elif type & (TYPE_SLIDER | TYPE_SPINNER):
		return null  # non esistono nelle mappe 4K native (sarebbero conversioni)
	elif type & TYPE_HOLD:
		if f.size() < 6:
			return null
		var end_text: String = f[5].split(":")[0].strip_edges()
		if not end_text.is_valid_float():
			return null
		var fine: int = roundi(maxf(start, end_text.to_float() + offset))
		if fine <= o.time_ms:
			o.kind = HitObjectData.Kind.NOTE  # nota lunga di durata zero: nota singola
		else:
			o.kind = HitObjectData.Kind.HOLD
			o.end_time_ms = fine
	else:
		return null
	return o


static func _to_int(s: String, default_value: int) -> int:
	s = s.strip_edges()
	if s.is_valid_int():
		return s.to_int()
	if s.is_valid_float():
		return int(s.to_float())
	return default_value


static func _to_float(s: String, default_value: float) -> float:
	s = s.strip_edges()
	return s.to_float() if s.is_valid_float() else default_value
