## Filtro, ordinamento e raggruppamento della lista brani (logica pura, testata).
## Lavora solo su BeatmapInfo: nessun autoload, così gira anche nel runner dei test.
class_name SongListLogic
extends RefCounted

## Filtro modalità: -1 = tutte (solo le modalità giocabili: 4K e Tamburo).
const FILTER_ALL := -1

## Ordinamenti disponibili (chiave salvata in Settings.song_sort → etichetta nel menu).
## "nps" è la vecchia chiave della v0.6 e resta valida: oggi si chiama "Difficoltà".
const SORT_KEYS: Array[String] = ["recent", "nps", "creator", "title", "bpm", "duration"]
const SORT_LABELS: Array[String] = ["Giocate di recente", "Difficoltà", "Autore", "Titolo", "BPM", "Durata"]
const SORT_DEFAULT := "title"

## Vista della lista (Settings.song_group_mode).
const GROUP_PACK := "pack"   ## per pacchetto/set (predefinita)
const GROUP_FLAT := "flat"   ## lista piatta, senza intestazioni

## Con una ricerca attiva si aprono da soli al massimo questi gruppi: una sola lettera
## nella ricerca non deve "esplodere" migliaia di righe.
const AUTO_EXPAND_MAX_GROUPS := 50

## Un set osu! diventa "pacchetto" con almeno 2 titoli base diversi o almeno 3 audio diversi.
## 3 e non 2: un set con versione TV Size + versione completa ha 2 audio ma è la stessa canzone.
const PACK_MIN_TITLES := 2
const PACK_MIN_AUDIOS := 3

## Riconosce i "tagli" della stessa canzone tra parentesi: (TV Size), (Cut Ver.), [Short Version],
## (Full ver.), (Game Edit)... Così "Canzone (TV Size)" e "Canzone" contano come un solo titolo.
const CUT_PATTERN := "\\s*[\\(\\[][^\\)\\]]*\\b(size|ver\\.?|version|cut|edit|length)\\b[^\\)\\]]*[\\)\\]]"

## Espressioni regolari compilate una sola volta (la prima volta che servono).
static var _cut_re: RegEx = null
static var _id_prefix_re: RegEx = null

## Script della libreria (autoload "Library", senza class_name): qui serve solo la sua ricerca
## statica, che funziona anche senza autoload (test).
const LibrarySearch := preload("res://src/runtime/beatmap_library.gd")


## True se la modalità della mappa si può giocare in Ritmo4K.
static func is_playable(info: BeatmapInfo) -> bool:
	return info.mode == BeatmapData.Mode.MANIA or info.mode == BeatmapData.Mode.TAIKO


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




# ------------------------------------------------------------------ difficoltà e chiavi

## Valutazione della difficoltà usata dall'ordinamento "Difficoltà". Oggi è l'NPS medio; in futuro
## potrà leggere un indice basato sui pattern senza toccare la UI: tutti passano da qui.
static func difficulty_rating(info: BeatmapInfo) -> float:
	return nps_of(info)


## Chiave di ordinamento valida: le chiavi sconosciute (salvataggi vecchi o rovinati) tornano al titolo.
static func normalize_sort_key(key: String) -> String:
	return key if key in SORT_KEYS else SORT_DEFAULT


## Valori di confronto di una mappa calcolati una volta sola per ordinamento: durante il sort
## ogni mappa viene confrontata molte volte e rifare to_lower()/NPS a ogni confronto costa.
class SortKey extends RefCounted:
	var title: String = ""
	var version: String = ""
	var creator: String = ""
	var path: String = ""
	var nps: float = 0.0
	var played: int = 0


static func _make_keys(infos: Array[BeatmapInfo], last_played: Dictionary) -> Dictionary:
	var keys: Dictionary = {}
	for info in infos:
		var k := SortKey.new()
		k.title = info.display_title().to_lower()
		k.version = info.version.to_lower()
		k.creator = info.creator.strip_edges().to_lower()
		k.path = info.osu_path
		k.nps = difficulty_rating(info)
		k.played = int(last_played.get(info.osu_path, 0))
		keys[info] = k
	return keys


## Spareggio comune: titolo → difficoltà → versione → percorso. Il percorso è unico, quindi
## due mappe diverse non risultano mai "uguali" e l'ordine non cambia da un aggiornamento all'altro.
static func _tie_less(a: SortKey, b: SortKey) -> bool:
	if a.title != b.title:
		return a.title < b.title
	if not is_equal_approx(a.nps, b.nps):
		return a.nps < b.nps
	if a.version != b.version:
		return a.version < b.version
	return a.path < b.path


# ------------------------------------------------------------------ lista piatta

## Copia ordinata secondo la chiave (vedi SORT_KEYS). `last_played` serve solo a "recent"
## (osu_path → secondi unix dell'ultima partita salvata; chi non c'è = mai giocato, va in fondo).
static func sorted(infos: Array[BeatmapInfo], key: String, last_played: Dictionary = {}) -> Array[BeatmapInfo]:
	var sort_key: String = normalize_sort_key(key)
	var keys: Dictionary = _make_keys(infos, last_played)
	var out: Array[BeatmapInfo] = infos.duplicate()
	out.sort_custom(func(a: BeatmapInfo, b: BeatmapInfo) -> bool:
		return _chart_less(a, b, keys[a], keys[b], sort_key))
	return out


static func _chart_less(a: BeatmapInfo, b: BeatmapInfo, ka: SortKey, kb: SortKey, key: String) -> bool:
	match key:
		"recent":
			if ka.played != kb.played:
				return ka.played > kb.played  # la più recente in cima
		"nps":
			if not is_equal_approx(ka.nps, kb.nps):
				return ka.nps < kb.nps
		"creator":
			if ka.creator != kb.creator:
				return ka.creator < kb.creator
		"bpm":
			if not is_equal_approx(a.bpm_dominant, b.bpm_dominant):
				return a.bpm_dominant < b.bpm_dominant
		"duration":
			if a.duration_ms != b.duration_ms:
				return a.duration_ms < b.duration_ms
	return _tie_less(ka, kb)


## Dentro un gruppo: con "recent" prima l'ultima giocata, con "Difficoltà" per NPS; altrimenti in
## un pacchetto per titolo (i brani restano vicini) e in un set dalla difficoltà più facile.
static func _inner_less(ka: SortKey, kb: SortKey, key: String, kind: SongGroup.Kind) -> bool:
	if key == "recent" and ka.played != kb.played:
		return ka.played > kb.played
	if kind == SongGroup.Kind.PACK and key != "nps" and key != "recent" and ka.title != kb.title:
		return ka.title < kb.title
	if not is_equal_approx(ka.nps, kb.nps):
		return ka.nps < kb.nps
	return _tie_less(ka, kb)


# ------------------------------------------------------------------ pacchetto o set?

## Titolo "base" per capire se due mappe sono la stessa canzone: minuscolo e senza i tagli
## tra parentesi ("Canzone (TV Size)" → "canzone").
static func normalize_base_title(raw_title: String) -> String:
	if _cut_re == null:
		_cut_re = RegEx.create_from_string(CUT_PATTERN)
	var s: String = raw_title.strip_edges().to_lower()
	s = _cut_re.sub(s, "", true)
	return s.strip_edges()


## Euristica deterministica per un set osu! (una sola cartella): PACK se contiene brani diversi
## (es. "Jumpstream 2A", una raccolta di canzoni dentro un unico .osz), altrimenti SET.
static func classify_osu_group(infos: Array[BeatmapInfo]) -> SongGroup.Kind:
	if infos.size() < 2:
		return SongGroup.Kind.SET
	var titles: Dictionary = {}
	var audios: Dictionary = {}
	for info in infos:
		titles[normalize_base_title(info.title if info.title != "" else info.display_title())] = true
		if info.audio_path != "":
			audios[info.audio_path.simplify_path().to_lower()] = true
	if titles.size() >= PACK_MIN_TITLES or audios.size() >= PACK_MIN_AUDIOS:
		return SongGroup.Kind.PACK
	return SongGroup.Kind.SET


## Nome della cartella senza il numero iniziale che osu! mette ai set scaricati
## ("123456 Jumpstream 2A" → "Jumpstream 2A").
static func clean_folder_name(folder_path: String) -> String:
	if _id_prefix_re == null:
		_id_prefix_re = RegEx.create_from_string("^\\d+\\s+")
	var name: String = folder_path.trim_suffix("/").get_file()
	var cleaned: String = _id_prefix_re.sub(name, "").strip_edges()
	return cleaned if cleaned != "" else name


# ------------------------------------------------------------------ gruppi

## Chiave del gruppo di una mappa: i pacchetti (.sm/.ssc) per nome di pacchetto, così tutte le
## cartelle-canzone di "Grape Cola 2" finiscono insieme; i set osu! per cartella.
static func group_id_of(info: BeatmapInfo) -> String:
	if info.pack_name != "":
		return "pack:" + info.pack_name
	return "set:" + (info.folder_path if info.folder_path != "" else info.osu_path)


## Raggruppa e ordina. `group_mode` = GROUP_PACK o GROUP_FLAT (un solo gruppo FLAT con tutte le mappe).
static func make_groups(infos: Array[BeatmapInfo], sort_key: String, group_mode: String = GROUP_PACK,
		last_played: Dictionary = {}) -> Array[SongGroup]:
	var key: String = normalize_sort_key(sort_key)
	var out: Array[SongGroup] = []
	if group_mode == GROUP_FLAT:
		var flat := SongGroup.new()
		flat.id = "flat"
		flat.kind = SongGroup.Kind.FLAT
		flat.title = "Tutte le mappe"
		flat.infos = sorted(infos, key, last_played)
		_compute_stats(flat, last_played)
		out.append(flat)
		return out
	var keys: Dictionary = _make_keys(infos, last_played)
	var index_of: Dictionary = {}
	for info in infos:
		var gid: String = group_id_of(info)
		if not index_of.has(gid):
			index_of[gid] = out.size()
			var g := SongGroup.new()
			g.id = gid
			out.append(g)
		out[int(index_of[gid])].infos.append(info)
	for g in out:
		var first: BeatmapInfo = g.infos[0]
		if first.pack_name != "":
			g.kind = SongGroup.Kind.PACK
			g.title = first.pack_name
		else:
			g.kind = classify_osu_group(g.infos)
			g.title = clean_folder_name(first.folder_path) if g.kind == SongGroup.Kind.PACK and first.folder_path != "" \
					else first.display_title()
			g.artist = first.display_artist() if g.kind == SongGroup.Kind.SET else ""
		var kind: SongGroup.Kind = g.kind
		g.infos.sort_custom(func(a: BeatmapInfo, b: BeatmapInfo) -> bool:
			return _inner_less(keys[a], keys[b], key, kind))
		_compute_stats(g, last_played)
	_sort_groups(out, key)
	return out


static func _compute_stats(g: SongGroup, last_played: Dictionary) -> void:
	var creators: Dictionary = {}
	for i in g.infos.size():
		var info: BeatmapInfo = g.infos[i]
		var nps: float = difficulty_rating(info)
		if i == 0:
			g.min_nps = nps
			g.max_nps = nps
			g.min_bpm = info.bpm_dominant
			g.min_duration_ms = info.duration_ms
		g.min_nps = minf(g.min_nps, nps)
		g.max_nps = maxf(g.max_nps, nps)
		g.min_bpm = minf(g.min_bpm, info.bpm_dominant)
		g.min_duration_ms = mini(g.min_duration_ms, info.duration_ms)
		g.last_played = maxi(g.last_played, int(last_played.get(info.osu_path, 0)))
		creators[info.creator.strip_edges()] = true
	# Autore del gruppo solo se è uno solo: un pacchetto di autori misti è "vari".
	g.creator = String(creators.keys()[0]) if creators.size() == 1 else ""


## Ordine dei gruppi (vedi la tabella della ricerca v0.7). A parità: titolo del gruppo, poi id.
static func _sort_groups(groups: Array[SongGroup], key: String) -> void:
	groups.sort_custom(func(a: SongGroup, b: SongGroup) -> bool:
		match key:
			"recent":
				if a.last_played != b.last_played:
					return a.last_played > b.last_played
			"nps":
				if not is_equal_approx(a.min_nps, b.min_nps):
					return a.min_nps < b.min_nps
			"creator":
				var ca: String = a.creator.to_lower()
				var cb: String = b.creator.to_lower()
				# "vari" (autori misti) in fondo.
				if (ca == "") != (cb == ""):
					return cb == ""
				if ca != cb:
					return ca < cb
			"bpm":
				if not is_equal_approx(a.min_bpm, b.min_bpm):
					return a.min_bpm < b.min_bpm
			"duration":
				if a.min_duration_ms != b.min_duration_ms:
					return a.min_duration_ms < b.min_duration_ms
		var ta: String = a.title.to_lower()
		var tb: String = b.title.to_lower()
		if ta != tb:
			return ta < tb
		return a.id < b.id)


## Tutto il percorso in un colpo: ricerca → filtro modalità → gruppi ordinati.
static func build(infos: Array[BeatmapInfo], query: String, mode_filter: int, sort_key: String,
		group_mode: String = GROUP_PACK, last_played: Dictionary = {}) -> Array[SongGroup]:
	return make_groups(filter(infos, query, mode_filter), sort_key, group_mode, last_played)


## Come build, ma da una lista già cercata (Library.search_all, che tiene in memoria i testi di
## ricerca e non li ricostruisce a ogni tasto). Filtri e ordinamenti restano gli stessi.
static func build_from_search(searched: Array[BeatmapInfo], mode_filter: int, sort_key: String,
		group_mode: String = GROUP_PACK, last_played: Dictionary = {}) -> Array[SongGroup]:
	return make_groups(filter_mode(searched, mode_filter), sort_key, group_mode, last_played)


# ------------------------------------------------------------------ righe (apri/chiudi)

## Il gruppo `g` (in posizione `index`) è aperto? Ordine delle regole:
## 1) una scelta fatta durante la ricerca attuale (`search_overrides`) vince su tutto;
## 2) i gruppi aperti dall'utente (`expanded`, group_id → true);
## 3) con una ricerca attiva si aprono da soli i primi AUTO_EXPAND_MAX_GROUPS gruppi.
## Svuotando la ricerca le regole 1 e 3 spariscono: torna esattamente lo stato salvato.
static func is_group_open(g: SongGroup, index: int, expanded: Dictionary, search_active: bool,
		search_overrides: Dictionary = {}) -> bool:
	if not g.has_header():
		return true
	if search_active and search_overrides.has(g.id):
		return bool(search_overrides[g.id])
	if expanded.has(g.id):
		return true
	return search_active and index < AUTO_EXPAND_MAX_GROUPS


## Righe piatte per la vista: un'intestazione per gruppo e le mappe solo dei gruppi aperti.
## La lista piatta (gruppo FLAT) non ha intestazione e mostra sempre tutto.
static func flatten(groups: Array[SongGroup], expanded: Dictionary, search_active: bool,
		search_overrides: Dictionary = {}) -> Array[SongRow]:
	var rows: Array[SongRow] = []
	for gi in groups.size():
		var g: SongGroup = groups[gi]
		var open: bool = is_group_open(g, gi, expanded, search_active, search_overrides)
		if g.has_header():
			var h := SongRow.new()
			h.kind = SongRow.Kind.HEADER
			h.group = g
			h.group_index = gi
			h.expanded = open
			rows.append(h)
		if not open:
			continue
		for info in g.infos:
			var r := SongRow.new()
			r.kind = SongRow.Kind.CHART
			r.group = g
			r.group_index = gi
			r.info = info
			rows.append(r)
	return rows


## Indice dell'intestazione del gruppo della riga `row_index` (-1 se non c'è, es. lista piatta).
static func header_index_for(rows: Array[SongRow], row_index: int) -> int:
	if row_index < 0 or row_index >= rows.size():
		return -1
	var gi: int = rows[row_index].group_index
	var i: int = row_index
	while i >= 0 and rows[i].group_index == gi:
		if rows[i].is_header():
			return i
		i -= 1
	return -1


## Riga di arrivo spostandosi di `delta` righe visibili (frecce su/giù, intestazioni comprese).
## Senza una riga di partenza (-1) si va alla prima.
static func step_row(rows: Array[SongRow], from_index: int, delta: int) -> int:
	if rows.is_empty():
		return -1
	if from_index < 0:
		return 0
	return clampi(from_index + delta, 0, rows.size() - 1)
