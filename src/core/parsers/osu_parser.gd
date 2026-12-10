## Parser dei file .osu (formato v14, tollerante con versioni precedenti e con l'export lazer v128).
## Proprietario: Agent A. Versione base scritta dall'Orchestrator: 4K completo, Tamburo essenziale.
##
## Uso:
##   var b := OsuParser.parse_file("user://songs/x/mappa.osu")
##   if b == null: print(OsuParser.last_error)
class_name OsuParser
extends RefCounted

const TYPE_CIRCLE := 1
const TYPE_SLIDER := 2
const TYPE_NEW_COMBO := 4
const TYPE_SPINNER := 8
const TYPE_HOLD := 128

const HITSOUND_WHISTLE := 2
const HITSOUND_FINISH := 4
const HITSOUND_CLAP := 8

## Ultimo errore (vuoto se l'ultima lettura è andata bene).
static var last_error: String = ""
## Righe di [HitObjects] scartate nell'ultima lettura.
static var last_skipped_lines: int = 0


## Legge un file .osu. headers_only = true legge solo General/Metadata/Difficulty/Events
## (veloce, per la libreria). Restituisce null se il file non è valido o non è 4K/Tamburo.
static func parse_file(path: String, headers_only: bool = false) -> BeatmapData:
	last_error = ""
	if not FileAccess.file_exists(path):
		last_error = "File non trovato: " + path
		return null
	var text: String = FileAccess.get_file_as_string(path)
	if text.is_empty():
		last_error = "File vuoto o illeggibile: " + path
		return null
	var b: BeatmapData = parse_text(text, path.get_base_dir(), headers_only)
	if b != null:
		b.osu_path = path
	return b


## Come parse_file ma da testo (utile nei test).
static func parse_text(text: String, folder: String = "", headers_only: bool = false) -> BeatmapData:
	last_error = ""
	last_skipped_lines = 0
	if text.begins_with("﻿"):
		text = text.substr(1)
	var b := BeatmapData.new()
	b.folder_path = folder
	b.headers_only = headers_only

	var section: String = ""
	var hit_lines: PackedStringArray = []
	var first_line: bool = true
	for raw_line: String in text.split("\n"):
		var line: String = raw_line.strip_edges()
		if first_line and line != "":
			first_line = false
			if line.begins_with("osu file format v"):
				b.format_version = line.trim_prefix("osu file format v").to_int()
				continue
		if line.is_empty() or line.begins_with("//"):
			continue
		if line.begins_with("[") and line.ends_with("]"):
			section = line.substr(1, line.length() - 2)
			if headers_only and section in ["TimingPoints", "HitObjects"]:
				section = "_skip"
			continue
		match section:
			"General", "Metadata", "Difficulty":
				_parse_key_value(b, line)
			"Events":
				_parse_event(b, line)
			"TimingPoints":
				var tp: TimingPointData = _parse_timing_point(line)
				if tp != null:
					b.timing_points.append(tp)
			"HitObjects":
				hit_lines.append(line)

	if b.mode != BeatmapData.Mode.MANIA and b.mode != BeatmapData.Mode.TAIKO:
		last_error = "Modalità non supportata (Mode=%d)" % b.mode
		return null
	if b.mode == BeatmapData.Mode.MANIA and b.key_count() != 4:
		last_error = "Mappa a %d tasti: sono supportate solo quelle a 4" % b.key_count()
		return null
	if headers_only:
		return b

	b.timing_points.sort_custom(func(x: TimingPointData, y: TimingPointData) -> bool:
		if x.time_ms != y.time_ms:
			return x.time_ms < y.time_ms
		return x.uninherited and not y.uninherited)  # a parità di tempo, il rosso prima del verde

	for line in hit_lines:
		var o: HitObjectData = _parse_hit_object(b, line)
		if o == null:
			last_skipped_lines += 1
		else:
			b.hit_objects.append(o)
	if last_skipped_lines > 0:
		push_warning("[OsuParser] %d righe di [HitObjects] saltate" % last_skipped_lines)
	b.sort_and_reindex()
	if b.hit_objects.is_empty():
		last_error = "Nessun oggetto valido nella mappa"
		return null
	return b


static func _parse_key_value(b: BeatmapData, line: String) -> void:
	var pos: int = line.find(":")
	if pos <= 0:
		return
	var k: String = line.substr(0, pos).strip_edges()
	var v: String = line.substr(pos + 1).strip_edges()
	match k:
		"AudioFilename": b.audio_filename = v
		"PreviewTime": b.preview_time_ms = v.to_int()
		"AudioLeadIn": b.audio_lead_in_ms = v.to_int()
		"Mode": b.mode = v.to_int() as BeatmapData.Mode
		"Title": b.title = v
		"TitleUnicode": b.title_unicode = v
		"Artist": b.artist = v
		"ArtistUnicode": b.artist_unicode = v
		"Creator": b.creator = v
		"Version": b.version = v
		"Source": b.source = v
		"Tags": b.tags = v
		"BeatmapID": b.beatmap_id = v.to_int()
		"BeatmapSetID": b.beatmap_set_id = v.to_int()
		"HPDrainRate": b.hp_drain = v.to_float()
		"CircleSize": b.circle_size = v.to_float()
		"OverallDifficulty": b.overall_difficulty = v.to_float()
		"ApproachRate": b.approach_rate = v.to_float()
		"SliderMultiplier": b.slider_multiplier = v.to_float()
		"SliderTickRate": b.slider_tick_rate = v.to_float()


static func _parse_event(b: BeatmapData, line: String) -> void:
	var f: PackedStringArray = line.split(",")
	if f.size() < 3:
		return
	if (f[0] == "0" or f[0] == "Background") and b.background_filename == "":
		b.background_filename = f[2].strip_edges().trim_prefix("\"").trim_suffix("\"")
	elif f[0] == "2" or f[0] == "Break":
		b.breaks.append(Vector2i(f[1].to_int(), f[2].to_int()))


static func _parse_timing_point(line: String) -> TimingPointData:
	var f: PackedStringArray = line.split(",")
	if f.size() < 2 or not f[0].is_valid_float() or not f[1].is_valid_float():
		return null
	var tp := TimingPointData.new()
	tp.time_ms = f[0].to_float()
	tp.beat_length = f[1].to_float()
	if f.size() > 2: tp.meter = maxi(1, f[2].to_int())
	if f.size() > 3: tp.sample_set = f[3].to_int()
	if f.size() > 5: tp.volume = f[5].to_int()
	tp.uninherited = f.size() < 7 or f[6].to_int() == 1
	if f.size() > 7: tp.kiai = (f[7].to_int() & 1) != 0
	if tp.uninherited:
		if tp.beat_length <= 0.0:
			return null
		tp.sv = 1.0
	else:
		tp.sv = -100.0 / tp.beat_length if tp.beat_length < 0.0 else 1.0
	return tp


static func _parse_hit_object(b: BeatmapData, line: String) -> HitObjectData:
	var f: PackedStringArray = line.split(",")
	if f.size() < 5 or not f[0].is_valid_float() or not f[2].is_valid_float() or not f[3].is_valid_int():
		return null
	var o := HitObjectData.new()
	var x: float = f[0].to_float()
	o.time_ms = roundi(f[2].to_float())
	var type: int = f[3].to_int()
	o.hitsound = f[4].to_int()

	if b.mode == BeatmapData.Mode.MANIA:
		var keys: int = b.key_count()
		o.column = clampi(floori(x * keys / 512.0), 0, keys - 1)
		if type & TYPE_HOLD:
			if f.size() < 6:
				return null
			var end_text: String = f[5].split(":")[0]
			if not end_text.is_valid_int():
				return null
			o.end_time_ms = end_text.to_int()
			if o.end_time_ms <= o.time_ms:
				return null
			o.kind = HitObjectData.Kind.HOLD
		elif type & TYPE_CIRCLE:
			o.kind = HitObjectData.Kind.NOTE
		else:
			return null
		return o

	# --- Tamburo ---
	o.is_big = (o.hitsound & HITSOUND_FINISH) != 0
	o.is_kat = (o.hitsound & (HITSOUND_WHISTLE | HITSOUND_CLAP)) != 0
	if type & TYPE_SPINNER:
		if f.size() < 6 or not f[5].is_valid_int():
			return null
		o.kind = HitObjectData.Kind.SWELL
		o.end_time_ms = f[5].to_int()
		# TODO Agent A: numero di colpi in funzione di durata e OD (verificare su ppy/osu Swell.cs).
		o.required_hits = maxi(1, roundi(o.duration_ms() / 1000.0 * (5.0 + b.overall_difficulty * 0.5)))
	elif type & TYPE_SLIDER:
		if f.size() < 8 or not f[6].is_valid_int() or not f[7].is_valid_float():
			return null
		o.kind = HitObjectData.Kind.DRUMROLL
		var slides: int = maxi(1, f[6].to_int())
		var length: float = f[7].to_float()
		var red: TimingPointData = b.red_point_at(o.time_ms)
		var beat_len: float = red.beat_length if red != null else 500.0
		var sv: float = b.sv_at(o.time_ms)
		var dur: float = length / (b.slider_multiplier * 100.0 * sv) * beat_len * slides
		o.end_time_ms = o.time_ms + roundi(dur)
		# TODO Agent A: tick esatti (SliderTickRate, ppy/osu DrumRoll.cs).
		var tick_step: float = beat_len / maxf(0.25, b.slider_tick_rate * 4.0)
		var t: float = o.time_ms
		while t <= o.end_time_ms + 1:
			o.ticks_ms.append(roundi(t))
			t += tick_step
	elif type & TYPE_CIRCLE:
		o.kind = HitObjectData.Kind.TAIKO_HIT
	else:
		return null
	return o
