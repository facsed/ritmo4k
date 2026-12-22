## Filtro, ordinamento e raggruppamento della lista brani (logica pura, testata).
## Lavora solo su BeatmapInfo: nessun autoload, così gira anche nel runner dei test.
class_name SongListLogic
extends RefCounted

## Filtro modalità: -1 = tutte (solo le modalità giocabili: 4K e Tamburo).
const FILTER_ALL := -1

const SORT_KEYS: Array[String] = ["title", "bpm", "duration", "nps"]
const SORT_LABELS: Array[String] = ["Titolo", "BPM", "Durata", "NPS"]

## Script della libreria (autoload "Library", senza class_name): qui serve solo la sua ricerca
## statica, che funziona anche senza autoload (test).
const LibrarySearch := preload("res://src/runtime/beatmap_library.gd")


## True se la modalità della mappa si può giocare in Ritmo4K.
static func is_playable(info: BeatmapInfo) -> bool:
	return info.mode == BeatmapData.Mode.MANIA or info.mode == BeatmapData.Mode.TAIKO


## BPM come si sentono al rate scelto (come durata e NPS): «120» o «90–180 (120)».
static func bpm_text(info: BeatmapInfo, rate: float = 1.0) -> String:
	var dominant: int = roundi(info.bpm_dominant * rate)
	if absf(info.bpm_max - info.bpm_min) > 0.5:
		return "%d–%d (%d)" % [roundi(info.bpm_min * rate), roundi(info.bpm_max * rate), dominant]
	return str(dominant)


## NPS medio della mappa (dal grafico di densità se c'è, altrimenti note / durata).
static func nps_of(info: BeatmapInfo) -> float:
	if info.density != null and info.density.bucket_count > 0:
		return info.density.average_nps
	var secs: float = maxf(0.001, (info.duration_ms - info.first_object_ms) / 1000.0)
	return info.object_count / secs


## Ricerca istantanea: ogni parola della query deve comparire in titolo, artista,
## mapper, difficoltà o tag (maiuscole indifferenti). Query vuota = tutto.
static func matches(info: BeatmapInfo, query: String) -> bool:
	var q: String = query.strip_edges().to_lower()
	if q == "":
		return true
	var hay: String = info.search_text()
	for word in q.split(" ", false):
		if not word in hay:
			return false
	return true


## Filtra per testo e modalità (FILTER_ALL oppure un valore di BeatmapData.Mode).
## Il testo passa da LibrarySearch.search (BeatmapLibrary): prima parole esatte, poi, se non trova nulla,
## ricerca sfocata che tollera i refusi ("tamburri" trova "tamburi").
static func filter(infos: Array[BeatmapInfo], query: String, mode_filter: int) -> Array[BeatmapInfo]:
	return filter_mode(LibrarySearch.search(infos, query, true), mode_filter)


## Solo il filtro di modalità (e giocabilità), per liste già cercate (Library.search_all).
static func filter_mode(infos: Array[BeatmapInfo], mode_filter: int) -> Array[BeatmapInfo]:
	var out: Array[BeatmapInfo] = []
	for info in infos:
		if not is_playable(info):
			continue
		if mode_filter != FILTER_ALL and int(info.mode) != mode_filter:
			continue
		out.append(info)
	return out


## Copia ordinata secondo la chiave ("title", "bpm", "duration", "nps").
## A parità si ordina per titolo e poi per NPS, così l'ordine è sempre stabile.
static func sorted(infos: Array[BeatmapInfo], key: String) -> Array[BeatmapInfo]:
	var out: Array[BeatmapInfo] = infos.duplicate()
	# Il catalogo confronta ogni titolo molte volte. Conserva le chiavi solo
	# per questa chiamata e usa lo stesso spareggio NPS/versione.
	if key == "title" and out.size() > 1:
		var titles: Dictionary[BeatmapInfo, String] = {}
		for info in out:
			titles[info] = info.display_title().to_lower()
		out.sort_custom(func(a: BeatmapInfo, b: BeatmapInfo) -> bool:
			var ta: String = titles[a]
			var tb: String = titles[b]
			return ta < tb if ta != tb else _less_difficulty(a, b))
	else:
		out.sort_custom(func(a: BeatmapInfo, b: BeatmapInfo) -> bool: return _less(a, b, key))
	return out


static func _less(a: BeatmapInfo, b: BeatmapInfo, key: String) -> bool:
	var va: float = 0.0
	var vb: float = 0.0
	match key:
		"bpm":
			va = a.bpm_dominant
			vb = b.bpm_dominant
		"duration":
			va = a.duration_ms
			vb = b.duration_ms
		"nps":
			va = nps_of(a)
			vb = nps_of(b)
	if not is_equal_approx(va, vb):
		return va < vb
	var ta: String = a.display_title().to_lower()
	var tb: String = b.display_title().to_lower()
	if ta != tb:
		return ta < tb
	return _less_difficulty(a, b)


static func _less_difficulty(a: BeatmapInfo, b: BeatmapInfo) -> bool:
	var na: float = nps_of(a)
	var nb: float = nps_of(b)
	if not is_equal_approx(na, nb):
		return na < nb
	return a.version.to_lower() < b.version.to_lower()


static func is_etterna(info: BeatmapInfo) -> bool:
	if info.source_format in ["sm", "ssc"]:
		return true
	if info.osu_path.ends_with(".osu"):
		return false
	return info.osu_path.rsplit("#", true, 1)[0].get_extension().to_lower() in ["sm", "ssc"]


static func set_key(info: BeatmapInfo) -> String:
	if not is_etterna(info):
		var folder: String = info.folder_path if info.folder_path != "" else info.osu_path.get_base_dir()
		if folder in ["", "user://songs", "res://songs"]:
			folder = info.osu_path
		var scope: String = folder.get_base_dir() if info.pack_name != "" else info.osu_path.get_slice("://", 0)
		var identity: String = scope + "#" + str(info.beatmap_set_id) if info.beatmap_set_id > 0 and info.beatmap_set_id <= 2147483647 else folder
		return "osu|%d|%d|%s" % [info.mode, info.key_count, identity]
	if info.folder_path != "" and info.audio_path != "":
		return info.folder_path + "\u001f" + info.audio_path
	var file := info.osu_path.rsplit("#", true, 1)[0]
	var folder := info.folder_path if info.folder_path != "" else file.get_base_dir()
	return folder + "\u001f" + (info.audio_path if info.audio_path != "" else file)


## Raggruppa per set mantenendo l'ordine del primo elemento di
## ogni gruppo. Dentro il gruppo le difficoltà vanno dalla più facile (NPS) alla più difficile.
## Ogni gruppo: { "key": String, "title": String, "artist": String, "infos": Array[BeatmapInfo] }.
static func group_by_set(infos: Array[BeatmapInfo]) -> Array[Dictionary]:
	var groups: Array[Dictionary] = []
	var index_of: Dictionary = {}
	for info in infos:
		var key := set_key(info)
		if not index_of.has(key):
			index_of[key] = groups.size()
			var list: Array[BeatmapInfo] = []
			groups.append({"key": key, "title": info.display_title(), "artist": info.display_artist(), "infos": list, "etterna": is_etterna(info)})
		(groups[index_of[key]]["infos"] as Array[BeatmapInfo]).append(info)
	for g in groups:
		var list: Array[BeatmapInfo] = g["infos"]
		list.sort_custom(func(a: BeatmapInfo, b: BeatmapInfo) -> bool:
			var na: float = nps_of(a)
			var nb: float = nps_of(b)
			if not is_equal_approx(na, nb):
				return na < nb
			var va := a.version.to_lower()
			var vb := b.version.to_lower()
			return va < vb if va != vb else a.osu_path < b.osu_path)
	return groups


## Tutto il percorso in un colpo: filtro → ordinamento → gruppi.
static func build(infos: Array[BeatmapInfo], query: String, mode_filter: int, sort_key: String) -> Array[Dictionary]:
	return group_by_set(sorted(filter(infos, query, mode_filter), sort_key))


## Come build, ma da una lista già cercata (Library.search_all, che tiene in memoria i testi di
## ricerca e non li ricostruisce a ogni tasto). Filtri e ordinamenti restano gli stessi.
static func build_from_search(searched: Array[BeatmapInfo], mode_filter: int, sort_key: String) -> Array[Dictionary]:
	return group_by_set(sorted(filter_mode(searched, mode_filter), sort_key))
