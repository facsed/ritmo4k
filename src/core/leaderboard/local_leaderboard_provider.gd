## Classifica dai punteggi salvati sul dispositivo. Logica pura: i risultati (già letti
## dall'indice) e il lettore degli eventi dei replay arrivano dal gameplay, così questa classe
## non tocca autoload né file. Pensata per girare su un thread (WorkerThreadPool): non modifica
## nulla di condiviso, crea solo oggetti nuovi.
class_name LocalLeaderboardProvider
extends LeaderboardProvider

## Quanti replay al massimo si ricostruiscono (gli altri usano il fallback proporzionale).
const MAX_TIMELINES := 10

var _results: Array[PlayResult] = []
## func(r: PlayResult) -> Array[HitEvent]; vuoto = replay mancante o rotto.
var _events_loader: Callable
var _beatmap: BeatmapData
var _judgeable: int = 0


## results: punteggi della mappa (qualsiasi ordine). beatmap/judgeable: la mappa giocata, per
## ricostruire i punteggi dagli eventi.
func _init(results: Array[PlayResult], events_loader: Callable = Callable(), beatmap: BeatmapData = null,
		judgeable: int = 0) -> void:
	_results = results
	_events_loader = events_loader
	_beatmap = beatmap
	_judgeable = judgeable


func fetch_entries(_map_key: String, filter: Dictionary) -> Array[LeaderboardEntry]:
	var scope: String = String(filter.get("scope", "all"))
	var want_mods: Array[int] = []
	want_mods.assign(filter.get("mods", []))
	var want_rate: float = float(filter.get("rate", 1.0))
	var want_od: float = float(filter.get("od", -1.0))
	var map_od: float = float(filter.get("map_od", -1.0))
	var limit: int = int(filter.get("limit", MAX_TIMELINES))
	var with_tl: bool = bool(filter.get("with_timelines", true))
	var picked: Array[PlayResult] = []
	for r in _results:
		if r != null and matches_scope(scope, r.mods, r.rate, want_mods, want_rate, r.od_used, want_od, map_od):
			picked.append(r)
	picked.sort_custom(func(a: PlayResult, b: PlayResult) -> bool:
		if a.score != b.score:
			return a.score > b.score
		return a.timestamp < b.timestamp)
	var out: Array[LeaderboardEntry] = []
	for i in mini(limit, picked.size()):
		var r: PlayResult = picked[i]
		var e: LeaderboardEntry = LeaderboardEntry.from_result(r, String(r.get_meta("score_id", str(i))))
		if with_tl and i < MAX_TIMELINES and _events_loader.is_valid() and _beatmap != null:
			var events: Array[HitEvent] = []
			events.assign(_events_loader.call(r))
			if not events.is_empty():
				e.timeline = ScoreTimeline.from_events(events, _beatmap, settings_for(r), _judgeable, r.score)
		out.append(e)
	return out


## Impostazioni con cui era stata fatta la partita (mod, rate, modalità di punteggio).
static func settings_for(r: PlayResult) -> PlaySettings:
	var s := PlaySettings.new()
	s.mods = r.mods.duplicate()
	s.scoring_mode = r.scoring_mode
	return s
