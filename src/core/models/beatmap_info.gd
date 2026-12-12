## Voce leggera della libreria brani: quello che serve al Song Select senza
## riparsare tutto il .osu. La crea BeatmapLibrary e finisce in user://library_cache.json.
## CONTRATTO CONGELATO.
class_name BeatmapInfo
extends RefCounted

var osu_path: String = ""
var folder_path: String = ""
## Ultima modifica del file .osu (per invalidare la cache).
var modified_time: int = 0
var mode: BeatmapData.Mode = BeatmapData.Mode.MANIA
var key_count: int = 4

var title: String = ""
var title_unicode: String = ""
var artist: String = ""
var artist_unicode: String = ""
var creator: String = ""
var version: String = ""
var tags: String = ""
var beatmap_id: int = -1
var beatmap_set_id: int = -1

var audio_path: String = ""
var background_path: String = ""
var preview_time_ms: int = -1

var overall_difficulty: float = 5.0
var hp_drain: float = 5.0
var duration_ms: int = 0
var first_object_ms: int = 0
var bpm_min: float = 120.0
var bpm_max: float = 120.0
var bpm_dominant: float = 120.0
var object_count: int = 0
var hold_count: int = 0
var density: ChartDensityData = null
## Aggiunte v0.4: pack ("" = mappa singola), formato di origine ("osu"/"sm"/"ssc") e avviso
## non bloccante (es. audio .flac non supportato; "" = nessuno).
var pack_name: String = ""
var source_format: String = "osu"
var warning: String = ""


func display_title() -> String:
	return title_unicode if title_unicode != "" else title


func display_artist() -> String:
	return artist_unicode if artist_unicode != "" else artist


## Punto da cui far partire l'anteprima audio. Se PreviewTime manca o è fuori dalla
## mappa, usa il 40% della durata (regola della specifica).
func safe_preview_time_ms() -> int:
	if preview_time_ms < 0 or preview_time_ms > duration_ms:
		return roundi(duration_ms * 0.4)
	return preview_time_ms


## Testo su cui fa la ricerca il Song Select (minuscolo).
func search_text() -> String:
	return " ".join([title, title_unicode, artist, artist_unicode, creator, version, tags]).to_lower()


func to_dict() -> Dictionary:
	var d: Dictionary = {}
	for p in get_property_list():
		if p["usage"] & PROPERTY_USAGE_SCRIPT_VARIABLE and p["name"] != "density":
			d[p["name"]] = get(p["name"])
	d["density"] = density.to_dict() if density != null else null
	return d


static func from_dict(d: Dictionary) -> BeatmapInfo:
	var b := BeatmapInfo.new()
	for p in b.get_property_list():
		var n: String = p["name"]
		if p["usage"] & PROPERTY_USAGE_SCRIPT_VARIABLE and n != "density" and d.has(n):
			var v: Variant = d[n]
			if p["type"] == TYPE_INT:
				v = int(v)
			elif p["type"] == TYPE_FLOAT:
				v = float(v)
			b.set(n, v)
	if d.get("density") is Dictionary:
		b.density = ChartDensityData.from_dict(d["density"])
	return b
