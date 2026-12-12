## Una riga della classifica: un punteggio salvato (rivale) o la partita in corso (giocatore).
## Il punteggio "al tempo t" viene dalla ScoreTimeline del replay; se il replay manca si usa
## un'approssimazione proporzionale (final × avanzamento del brano).
class_name LeaderboardEntry
extends RefCounted

var id: String = ""
## Etichetta breve: "TU" per il giocatore, altrimenti la data (gg/mm).
var label: String = ""
var score: int = 0
var accuracy: float = 0.0
var mods: Array[int] = []
var rate: float = 1.0
## v0.7: OD base della partita (-1 = sconosciuto, punteggi v0.6) e se era scelto a mano.
var od_used: float = -1.0
var od_custom: bool = false
var timestamp: int = 0
var is_player: bool = false
## null = replay non disponibile (fallback proporzionale).
var timeline: ScoreTimeline = null


static func from_result(r: PlayResult, p_id: String = "") -> LeaderboardEntry:
	var e := LeaderboardEntry.new()
	e.id = p_id
	e.score = r.score
	e.accuracy = r.accuracy
	e.mods = r.mods.duplicate()
	e.rate = r.rate
	e.od_used = r.od_used
	e.od_custom = r.od_custom
	e.timestamp = r.timestamp
	e.label = short_date(r.timestamp)
	return e


## "12/03" dal timestamp unix (vuoto se manca).
static func short_date(unix: int) -> String:
	if unix <= 0:
		return ""
	var d: Dictionary = Time.get_datetime_dict_from_unix_time(unix)
	return "%02d/%02d" % [int(d["day"]), int(d["month"])]


func has_timeline() -> bool:
	return timeline != null and not timeline.is_empty()


## Punteggio al tempo t (ms di mappa). progress = avanzamento 0..1 del brano, per il fallback.
func score_at(t_ms: float, progress: float) -> int:
	if has_timeline():
		return timeline.score_at(t_ms)
	return int(round(score * clampf(progress, 0.0, 1.0)))


func accuracy_at(t_ms: float) -> float:
	if has_timeline():
		return timeline.accuracy_at(t_ms)
	return accuracy


## Badge compatti di mod, rate e OD per la riga ("VE NA · 1,20× OD 8,5"). Vuoto senza mod né rate.
## acronyms: id mod → sigla italiana (da ModSystem.definitions(), passate dalla UI).
func badge_text(acronyms: Dictionary) -> String:
	var parts: PackedStringArray = []
	for m in mods:
		if m == ModId.Id.AUTOPLAY:
			continue
		parts.append(String(acronyms.get(m, "?")))
	if not is_equal_approx(rate, 1.0):
		parts.append(("%.2f×" % rate).replace(".", ","))
	# v0.7: dopo il rate, il tag dell'OD scelto a mano (l'HP non ha tag).
	var od_tag: String = DifficultyResolver.format_od_badge(od_used, od_custom)
	if od_tag != "":
		parts.append(od_tag)
	return " ".join(parts)
