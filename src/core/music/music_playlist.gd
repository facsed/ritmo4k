## Playlist dell'hub (v0.7, logica pura): TUTTA la libreria (mappe osu e chart .sm/.ssc), una
## voce per file audio (5 difficoltà o 4 chart dello stesso .ssc = una canzone), le giocate di
## recente in testa e il resto mescolato con un seed (deterministico nei test).
## Le giocate vengono da ScoreStorage.last_played_map(): mai dalla semplice selezione.
class_name MusicPlaylist
extends RefCounted

## Quante "giocate di recente" vanno in testa.
const RECENT_MAX := 10

## Voci della playlist, nell'ordine di ascolto.
var items: Array[BeatmapInfo] = []
var index: int = 0


## items_in: voci della libreria (qualsiasi ordine). last_played: osu_path -> timestamp (s).
## Rappresentante di ogni audio: la difficoltà giocata più di recente, altrimenti la prima per
## percorso (così la scelta non dipende dall'ordine della libreria).
func rebuild(items_in: Array[BeatmapInfo], last_played: Dictionary, seed_value: int) -> void:
	var best: Dictionary = {}      # chiave audio -> BeatmapInfo
	var played_at: Dictionary = {} # chiave audio -> timestamp più recente
	for info in items_in:
		if info == null or info.audio_path == "":
			continue
		var k: String = MusicLoadState.key(info.audio_path)
		var t: int = int(last_played.get(info.osu_path, 0))
		if not best.has(k):
			best[k] = info
			played_at[k] = t
			continue
		var cur: BeatmapInfo = best[k]
		var cur_t: int = int(played_at[k])
		if t > cur_t or (t == cur_t and info.osu_path < cur.osu_path):
			best[k] = info
			played_at[k] = t
	var keys: Array = best.keys()
	keys.sort()  # ordine di partenza stabile, poi il seed decide
	var recent: Array = keys.filter(func(k: String) -> bool: return int(played_at[k]) > 0)
	recent.sort_custom(func(a: String, b: String) -> bool:
		if int(played_at[a]) != int(played_at[b]):
			return int(played_at[a]) > int(played_at[b])
		return a < b)
	var head: Array = recent.slice(0, RECENT_MAX)
	var rest: Array = keys.filter(func(k: String) -> bool: return not k in head)
	_shuffle(rest, seed_value)
	items.clear()
	for k in head + rest:
		items.append(best[k])
	index = 0


func is_empty() -> bool:
	return items.is_empty()


func current() -> BeatmapInfo:
	return null if items.is_empty() else items[index]


## Passo avanti (+1) o indietro (-1), circolare. Restituisce la nuova voce.
func step(dir: int) -> BeatmapInfo:
	if items.is_empty():
		return null
	index = posmod(index + dir, items.size())
	return items[index]


## Mette l'indice sulla voce con quell'audio (se c'è): "successivo" riparte da lì.
func seek_audio(audio_path: String) -> bool:
	var k: String = MusicLoadState.key(audio_path)
	for i in items.size():
		if MusicLoadState.key(items[i].audio_path) == k:
			index = i
			return true
	return false


## Fisher-Yates con seed fisso.
static func _shuffle(a: Array, seed_value: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	for i in range(a.size() - 1, 0, -1):
		var j: int = rng.randi_range(0, i)
		var tmp: Variant = a[i]
		a[i] = a[j]
		a[j] = tmp
