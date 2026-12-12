## Sorgente di punteggi per la classifica in partita. In v0.4 c'è solo quella locale
## (LocalLeaderboardProvider); una classifica online implementerà la stessa interfaccia
## senza toccare la UI.
class_name LeaderboardProvider
extends RefCounted

## Chiavi del filtro: "scope" ("all" | "same"), "mods" (Array[int]), "rate" (float),
## "limit" (int), "with_timelines" (bool).
func fetch_entries(_map_key: String, _filter: Dictionary) -> Array[LeaderboardEntry]:
	return []


## Mod che contano per l'equità del confronto, ordinate. Anche quelle "solo visive" contano
## (Nascosto e Torcia cambiano la difficoltà e, nel Tamburo, il moltiplicatore); l'automatico no.
static func scoring_mods(mods: Array[int]) -> Array[int]:
	var out: Array[int] = []
	for m in mods:
		if m == ModId.Id.AUTOPLAY:
			continue
		if not out.has(m):
			out.append(m)
	out.sort()
	return out


## "same": stesse mod (che contano) e stessa velocità.
static func matches_scope(scope: String, mods: Array[int], rate: float, want_mods: Array[int], want_rate: float) -> bool:
	if scope != "same":
		return true
	return scoring_mods(mods) == scoring_mods(want_mods) and absf(rate - want_rate) < 0.001
