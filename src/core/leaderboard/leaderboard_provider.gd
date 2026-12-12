## Sorgente di punteggi per la classifica in partita. In v0.4 c'è solo quella locale
## (LocalLeaderboardProvider); una classifica online implementerà la stessa interfaccia
## senza toccare la UI.
class_name LeaderboardProvider
extends RefCounted

## Chiavi del filtro: "scope" ("all" | "same"), "mods" (Array[int]), "rate" (float),
## "limit" (int), "with_timelines" (bool).
## v0.7: "od" (float, OD base con cui si gioca ora; assente o < 0 = nessun controllo dell'OD) e
## "map_od" (float, OD originale della mappa: vale per i punteggi v0.6 senza od_used).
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


## "same": stesse mod (che contano), stessa velocità e (v0.7) stesso OD base.
## od / want_od / map_od sono facoltativi: senza want_od (< 0) l'OD non si controlla, come in v0.6.
## Un punteggio v0.6 (od < 0) conta come giocato all'OD della mappa (map_od): compare solo se il
## giocatore non sta usando un OD diverso. Così un record a OD 2,0 non scavalca uno a OD 9,0.
## L'HP invece non conta mai (cambia solo quanto si perde vita, non i giudizi).
static func matches_scope(scope: String, mods: Array[int], rate: float, want_mods: Array[int], want_rate: float,
		od: float = -1.0, want_od: float = -1.0, map_od: float = -1.0) -> bool:
	if scope != "same":
		return true
	if scoring_mods(mods) != scoring_mods(want_mods) or absf(rate - want_rate) >= 0.001:
		return false
	if want_od < 0.0:
		return true
	var entry_od: float = DifficultyResolver.comparable_od(od, map_od)
	if entry_od < 0.0:
		return true  # né il punteggio né la mappa sanno l'OD: non si può escludere
	return DifficultyResolver.same_value(entry_od, want_od)
