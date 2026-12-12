## Risultato di una partita, per la schermata Risultati e lo storico.
## Lo costruisce ScoreProcessor.build_result(). CONTRATTO CONGELATO.
class_name PlayResult
extends RefCounted

var osu_path: String = ""
var title: String = ""
var artist: String = ""
var version: String = ""
var mode: BeatmapData.Mode = BeatmapData.Mode.MANIA
var mods: Array[int] = []
var rate: float = 1.0
var scoring_mode: PlaySettings.ScoringMode = PlaySettings.ScoringMode.MODERN

var score: int = 0
## 0.0 .. 1.0
var accuracy: float = 0.0
var max_combo: int = 0
## Numero di oggetti giudicabili della mappa (per "combo massima / totale").
var max_possible_combo: int = 0
## Judgement.Type (int) -> conteggio
var counts: Dictionary = {}
## Tutti i giudizi in ordine di tempo (per il grafico degli scarti).
var hit_events: Array[HitEvent] = []
## Deviazione standard degli scarti × 10.
var unstable_rate: float = 0.0
## Media degli scarti in ms (positivo = in ritardo).
var mean_offset_ms: float = 0.0
## "SS", "S", "A", "B", "C", "D" (le varianti argento si mostrano con HIDDEN/FADE_IN/FLASHLIGHT).
var grade: String = "D"
var passed: bool = true
## Salute finale 0..1 (Tamburo: deve essere >= 0.5 per passare).
var final_hp: float = 1.0
var practice: bool = false
var autoplay: bool = false
## Unix time in secondi.
var timestamp: int = 0
## v0.7: OD base usato nella partita (quello della mappa o quello scelto dal giocatore,
## PRIMA di FACILE/DURO), arrotondato a 0,1. -1 = sconosciuto (punteggi della v0.6).
var od_used: float = -1.0
## true se od_used è stato scelto dal giocatore (diverso da quello della mappa): mostra il tag "OD 8,5".
var od_custom: bool = false
## HP base usato (stesse regole di od_used). Salvato per completezza, ma NON genera tag e
## NON entra nel filtro della classifica.
var hp_used: float = -1.0


func count(t: Judgement.Type) -> int:
	return int(counts.get(int(t), 0))


## Calcola unstable_rate e mean_offset_ms da hit_events.
func compute_offset_stats() -> void:
	var valori: PackedFloat32Array = []
	for e in hit_events:
		# Solo i tocchi: i rilasci delle note lunghe hanno finestre diverse e falserebbero lo scarto medio.
		if e.has_offset() and not e.is_tail:
			valori.append(e.offset_ms)
	if valori.is_empty():
		unstable_rate = 0.0
		mean_offset_ms = 0.0
		return
	var somma: float = 0.0
	for v in valori:
		somma += v
	mean_offset_ms = somma / valori.size()
	var varianza: float = 0.0
	for v in valori:
		varianza += (v - mean_offset_ms) * (v - mean_offset_ms)
	varianza /= valori.size()
	unstable_rate = sqrt(varianza) * 10.0


func to_dict() -> Dictionary:
	var ev: Array = []
	for e in hit_events:
		ev.append(e.to_dict())
	return {
		"osu_path": osu_path, "title": title, "artist": artist, "version": version,
		"mode": mode, "mods": mods, "rate": rate, "scoring_mode": scoring_mode,
		"score": score, "accuracy": accuracy, "max_combo": max_combo,
		"max_possible_combo": max_possible_combo, "counts": counts,
		"unstable_rate": unstable_rate, "mean_offset_ms": mean_offset_ms, "grade": grade,
		"passed": passed, "final_hp": final_hp, "practice": practice, "autoplay": autoplay,
		"timestamp": timestamp, "od_used": od_used, "od_custom": od_custom, "hp_used": hp_used,
		"hit_events": ev,
	}


static func from_dict(d: Dictionary) -> PlayResult:
	var r := PlayResult.new()
	for k in ["osu_path", "title", "artist", "version", "rate", "score", "accuracy", "max_combo",
			"max_possible_combo", "unstable_rate", "mean_offset_ms", "grade", "passed",
			"final_hp", "practice", "autoplay", "timestamp"]:
		if d.has(k):
			r.set(k, d[k])
	r.score = int(r.score)
	r.max_combo = int(r.max_combo)
	r.max_possible_combo = int(r.max_possible_combo)
	r.timestamp = int(r.timestamp)
	# v0.7 (assenti nei punteggi della v0.6: restano -1 / false)
	r.od_used = float(d.get("od_used", -1.0))
	r.od_custom = bool(d.get("od_custom", false))
	r.hp_used = float(d.get("hp_used", -1.0))
	r.mode = int(d.get("mode", BeatmapData.Mode.MANIA)) as BeatmapData.Mode
	r.scoring_mode = int(d.get("scoring_mode", 1)) as PlaySettings.ScoringMode
	for m in d.get("mods", []):
		r.mods.append(int(m))
	var c: Dictionary = d.get("counts", {})
	for k in c:
		r.counts[int(k)] = int(c[k])
	for e in d.get("hit_events", []):
		r.hit_events.append(HitEvent.from_dict(e))
	return r
