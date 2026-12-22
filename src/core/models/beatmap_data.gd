## Una mappa completa letta da un file .osu (v14 e precedenti).
## Classe dati pura: niente Node, niente audio. CONTRATTO CONGELATO (docs/CONTRATTI.md).
class_name BeatmapData
extends RefCounted

## Valori del campo Mode dei file .osu. Si gioca solo MANIA: gli altri servono a riconoscere
## e rifiutare le mappe di altre modalità.
enum Mode { STANDARD = 0, TAIKO = 1, CATCH = 2, MANIA = 3 }

# --- File ---
## Percorso del file .osu.
var osu_path: String = ""
## Cartella che contiene .osu, audio e sfondo.
var folder_path: String = ""
var format_version: int = 14

# --- [General] ---
var audio_filename: String = ""
## -1 se assente.
var preview_time_ms: int = -1
var audio_lead_in_ms: int = 0
var mode: Mode = Mode.MANIA

# --- [Metadata] ---
var title: String = ""
var title_unicode: String = ""
var artist: String = ""
var artist_unicode: String = ""
var creator: String = ""
## Nome della difficoltà ("Version" nel file).
var version: String = ""
var source: String = ""
var tags: String = ""
var beatmap_id: int = -1
var beatmap_set_id: int = -1

# --- [Difficulty] ---
var hp_drain: float = 5.0
## In 4K è il numero di colonne.
var circle_size: float = 4.0
var overall_difficulty: float = 5.0
var approach_rate: float = 5.0
var slider_multiplier: float = 1.4
var slider_tick_rate: float = 1.0

# --- [Events] ---
## Nome del file di sfondo ("" se assente).
var background_filename: String = ""
## Pause: ogni elemento è Vector2i(inizio_ms, fine_ms).
var breaks: Array[Vector2i] = []

# --- [TimingPoints] e [HitObjects] ---
var timing_points: Array[TimingPointData] = []
## Ordinati per time_ms, poi per colonna. HitObjectData.index = posizione qui.
var hit_objects: Array[HitObjectData] = []

## True se il parser ha letto solo le intestazioni (General/Metadata/Difficulty/Events).
var headers_only: bool = false

# --- Aggiunte v0.4 (import StepMania; tutte con valori di default: i .osu non le usano) ---
## Pack di appartenenza ("" per le mappe singole).
var pack_name: String = ""
## Formato di origine: "osu", "sm" o "ssc".
var source_format: String = "osu"
## SHA-256 (esadecimale) di colonne e distanze temporali degli oggetti: identifica il chart
## a prescindere da metadati e posizione assoluta. "" se non calcolato.
var content_hash: String = ""
## Mine (.sm/.ssc): Vector2i(time_ms, colonna). Sempre salvate; sono giocabili solo se mines_active.
var mines: Array[Vector2i] = []
## True se le mine erano abilitate (Settings.mines_enabled) quando il chart è stato letto.
var mines_active: bool = false
## Avvisi non bloccanti dell'import (audio non supportato, hold orfani, ...).
var warnings: PackedStringArray = PackedStringArray()


# ------------------------------------------------------------------ helper

func key_count() -> int:
	return roundi(circle_size)


func audio_path() -> String:
	return folder_path.path_join(audio_filename) if audio_filename != "" else ""


func background_path() -> String:
	return folder_path.path_join(background_filename) if background_filename != "" else ""


func display_title() -> String:
	return title_unicode if title_unicode != "" else title


func display_artist() -> String:
	return artist_unicode if artist_unicode != "" else artist


func first_object_time_ms() -> int:
	return hit_objects[0].time_ms if not hit_objects.is_empty() else 0


func last_object_end_ms() -> int:
	var fine: int = 0
	for o in hit_objects:
		fine = maxi(fine, maxi(o.time_ms, o.end_time_ms))
	return fine


func duration_ms() -> int:
	return last_object_end_ms()


## Timing point rosso attivo al tempo t (o il primo se t è prima di tutti).
func red_point_at(t_ms: float) -> TimingPointData:
	var trovato: TimingPointData = null
	for tp in timing_points:
		if not tp.uninherited:
			continue
		if trovato == null or tp.time_ms <= t_ms:
			trovato = tp
		if tp.time_ms > t_ms:
			break
	return trovato


func bpm_at(t_ms: float) -> float:
	var tp: TimingPointData = red_point_at(t_ms)
	return tp.bpm() if tp != null else 120.0


## SV attivo al tempo t: il verde più recente dopo l'ultimo rosso, altrimenti 1.0.
func sv_at(t_ms: float) -> float:
	var sv: float = 1.0
	for tp in timing_points:
		if tp.time_ms > t_ms:
			break
		sv = tp.sv if not tp.uninherited else 1.0
	return sv


func is_kiai_at(t_ms: float) -> bool:
	var kiai: bool = false
	for tp in timing_points:
		if tp.time_ms > t_ms:
			break
		kiai = tp.kiai
	return kiai


## BPM che copre più tempo nella mappa.
func dominant_bpm() -> float:
	var rossi: Array[TimingPointData] = []
	for tp in timing_points:
		if tp.uninherited:
			rossi.append(tp)
	if rossi.is_empty():
		return 120.0
	var durate: Dictionary = {}  # bpm arrotondato -> ms
	var fine: float = float(maxi(last_object_end_ms(), int(rossi[-1].time_ms) + 1))
	for i in rossi.size():
		var fine_tratto: float = rossi[i + 1].time_ms if i + 1 < rossi.size() else fine
		var b: float = snappedf(rossi[i].bpm(), 0.01)
		durate[b] = durate.get(b, 0.0) + maxf(0.0, fine_tratto - rossi[i].time_ms)
	var migliore: float = rossi[0].bpm()
	var max_durata: float = -1.0
	for b in durate:
		if durate[b] > max_durata:
			max_durata = durate[b]
			migliore = b
	return migliore


func count_kind(k: HitObjectData.Kind) -> int:
	var n: int = 0
	for o in hit_objects:
		if o.kind == k:
			n += 1
	return n


## Copia profonda (le mod la usano per non toccare l'originale).
func duplicate_beatmap() -> BeatmapData:
	var b := BeatmapData.new()
	for p in get_property_list():
		if p["usage"] & PROPERTY_USAGE_SCRIPT_VARIABLE and p["name"] not in ["timing_points", "hit_objects", "breaks"]:
			b.set(p["name"], get(p["name"]))
	b.breaks = breaks.duplicate()
	for tp in timing_points:
		b.timing_points.append(tp)  # i timing point non vengono modificati dalle mod
	for o in hit_objects:
		b.hit_objects.append(o.duplicate_object())
	return b


## Riassegna HitObjectData.index e riordina (da chiamare dopo aver cambiato gli oggetti).
func sort_and_reindex() -> void:
	hit_objects.sort_custom(func(a: HitObjectData, c: HitObjectData) -> bool:
		if a.time_ms != c.time_ms:
			return a.time_ms < c.time_ms
		return a.column < c.column)
	for i in hit_objects.size():
		hit_objects[i].index = i
