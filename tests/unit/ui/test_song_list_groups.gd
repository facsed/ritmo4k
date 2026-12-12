## Test della lista brani v0.7: gruppi richiudibili (chiusi di default), pacchetti Etterna in
## un solo gruppo, euristica pacchetto/set per i .osz, auto-apertura in ricerca, nuovi
## ordinamenti e navigazione da tastiera sulle righe. Solo logica pura (SongListLogic).
extends TestCase


# ------------------------------------------------------------------ helper

## Mappa sintetica: `objects` note in `dur` ms → NPS = objects / (dur / 1000).
func _chart(title: String, folder: String, version: String, objects: int, dur: int = 10000,
		pack: String = "", audio: String = "audio.mp3", creator: String = "autore") -> BeatmapInfo:
	var i := BeatmapInfo.new()
	i.title = title
	i.artist = "Artista"
	i.creator = creator
	i.version = version
	i.folder_path = folder
	i.pack_name = pack
	i.source_format = "ssc" if pack != "" else "osu"
	i.audio_path = folder.path_join(audio)
	i.osu_path = folder.path_join("%s_%s.%s" % [title, version, "ssc" if pack != "" else "osu"])
	i.mode = BeatmapData.Mode.MANIA
	i.bpm_dominant = 150.0
	i.duration_ms = dur
	i.first_object_ms = 0
	i.object_count = objects
	return i


func _count(rows: Array[SongRow], header: bool) -> int:
	var n: int = 0
	for r in rows:
		if r.is_header() == header:
			n += 1
	return n


## 3 pacchetti da 10 mappe ciascuno (2 cartelle-canzone per pacchetto).
func _three_packs() -> Array[BeatmapInfo]:
	var out: Array[BeatmapInfo] = []
	for p in ["Alfa", "Beta", "Gamma"]:
		for k in 10:
			var song: String = "%s brano %d" % [p, k % 2]
			out.append(_chart(song, "user://songs/%s/%s" % [p, song], "Diff %d" % k, 50 + k * 10, 10000, p))
	return out


# ------------------------------------------------------------------ gruppi

func test_chiusi_di_default() -> void:
	var groups: Array[SongGroup] = SongListLogic.make_groups(_three_packs(), "title")
	assert_eq(groups.size(), 3, "un gruppo per pacchetto")
	var rows: Array[SongRow] = SongListLogic.flatten(groups, {}, false)
	assert_eq(_count(rows, true), 3, "3 intestazioni")
	assert_eq(_count(rows, false), 0, "nessuna mappa visibile finché non si apre un gruppo")
	var open: Dictionary = {groups[1].id: true}
	rows = SongListLogic.flatten(groups, open, false)
	assert_eq(rows.size(), 13, "aprendo un gruppo compaiono solo le sue 10 mappe")
	assert_true(rows[1].is_header() and rows[1].expanded)
	assert_eq(rows[2].info.pack_name, "Beta")


func test_pacchetto_etterna_un_solo_gruppo() -> void:
	var lib: Array[BeatmapInfo] = []
	lib.append(_chart("Uno", "user://songs/Grape Cola 2/Uno", "Hard", 100, 10000, "Grape Cola 2"))
	lib.append(_chart("Due", "user://songs/Grape Cola 2/Due", "Hard", 80, 10000, "Grape Cola 2"))
	lib.append(_chart("Uno", "user://songs/Grape Cola 2/Uno", "Easy", 40, 10000, "Grape Cola 2"))
	lib.append(_chart("Altro", "user://songs/123 Altro", "Normale", 60))
	var groups: Array[SongGroup] = SongListLogic.make_groups(lib, "title")
	assert_eq(groups.size(), 2, "le due cartelle-canzone dello stesso pacchetto stanno insieme")
	var pack: SongGroup = groups[1]
	assert_eq(pack.title, "Grape Cola 2")
	assert_eq(pack.kind, SongGroup.Kind.PACK)
	assert_eq(pack.infos.size(), 3)
	# Dentro un pacchetto ordinato per titolo i brani restano vicini, ognuno dal più facile.
	assert_eq(pack.infos[0].title, "Due")
	assert_eq(pack.infos[1].version, "Easy")
	assert_almost(pack.min_nps, 4.0)
	assert_almost(pack.max_nps, 10.0)
	assert_eq(SongListView.header_subtitle(pack), "3 mappe  ·  4,0–10,0 NPS")
	assert_eq(groups[0].kind, SongGroup.Kind.SET)
	assert_eq(SongListView.header_subtitle(groups[0]), "Artista  ·  1 difficoltà")


func test_euristica_jumpstream_2a() -> void:
	var folder: String = "user://songs/123456 Jumpstream 2A"
	var pack: Array[BeatmapInfo] = []
	for t in ["Primo", "Secondo", "Terzo", "Quarto"]:
		pack.append(_chart(t, folder, "2A", 100, 10000, "", t + ".mp3"))
	assert_eq(SongListLogic.classify_osu_group(pack), SongGroup.Kind.PACK, "4 brani diversi in un .osz")
	var groups: Array[SongGroup] = SongListLogic.make_groups(pack, "title")
	assert_eq(groups.size(), 1)
	assert_eq(groups[0].title, "Jumpstream 2A", "nome della cartella senza il numero di osu!")
	var rows: Array[SongRow] = SongListLogic.flatten(groups, {groups[0].id: true}, false)
	assert_eq(SongListView.chart_label(rows[1]), "Primo  [2A]", "nel pacchetto si vede anche il titolo")

	var set: Array[BeatmapInfo] = []
	var versions: Array[String] = ["Facile", "Normale", "Difficile", "Estrema"]
	for k in versions.size():
		set.append(_chart("Canzone", "user://songs/77 Canzone", versions[k], 50 + 40 * k))
	assert_eq(SongListLogic.classify_osu_group(set), SongGroup.Kind.SET, "4 difficoltà dello stesso brano")
	var sg: Array[SongGroup] = SongListLogic.make_groups(set, "title")
	assert_eq(sg[0].title, "Canzone")
	rows = SongListLogic.flatten(sg, {sg[0].id: true}, false)
	assert_eq(SongListView.chart_label(rows[1]), "Facile", "nel set basta la difficoltà")

	var cuts: Array[BeatmapInfo] = []
	cuts.append(_chart("Canzone (TV Size)", "user://songs/9 Canzone", "Corta", 100, 10000, "", "tv.mp3"))
	cuts.append(_chart("Canzone", "user://songs/9 Canzone", "Lunga", 100, 10000, "", "full.mp3"))
	cuts.append(_chart("Canzone (Full Ver.)", "user://songs/9 Canzone", "Lunga 2", 100, 10000, "", "full.mp3"))
	assert_eq(SongListLogic.classify_osu_group(cuts), SongGroup.Kind.SET, "TV Size + completa (2 audio) = stessa canzone")
	assert_eq(SongListLogic.normalize_base_title("Canzone [Cut Ver.]"), "canzone")
	assert_eq(SongListLogic.normalize_base_title("Canzone (feat. Qualcuno)"), "canzone (feat. qualcuno)",
			"le parentesi che non sono tagli restano")
	# Un solo titolo ma 3 audio diversi: è comunque una raccolta.
	var three: Array[BeatmapInfo] = []
	for a in ["a.mp3", "b.mp3", "c.mp3"]:
		three.append(_chart("Maratona", "user://songs/Maratona", a, 100, 10000, "", a))
	assert_eq(SongListLogic.classify_osu_group(three), SongGroup.Kind.PACK)
	assert_eq(SongListLogic.clean_folder_name("res://songs/Senza numero"), "Senza numero")


# ------------------------------------------------------------------ ricerca

func test_ricerca_apre_e_ripristina() -> void:
	var groups: Array[SongGroup] = SongListLogic.make_groups(_three_packs(), "title")
	var saved: Dictionary = {groups[0].id: true}
	var rows: Array[SongRow] = SongListLogic.flatten(groups, saved, true)
	assert_eq(_count(rows, false), 30, "con una ricerca attiva i gruppi con risultati si aprono")
	# Durante la ricerca l'utente chiude un gruppo: vale solo per questa ricerca.
	var overrides: Dictionary = {groups[2].id: false}
	rows = SongListLogic.flatten(groups, saved, true, overrides)
	assert_eq(_count(rows, false), 20)
	# Ricerca svuotata: torna lo stato salvato (solo il primo gruppo aperto).
	rows = SongListLogic.flatten(groups, saved, false, overrides)
	assert_eq(_count(rows, false), 10)
	assert_true(rows[0].expanded)
	assert_false(rows[11].expanded)


func test_ricerca_apre_al_massimo_50_gruppi() -> void:
	var lib: Array[BeatmapInfo] = []
	for k in 60:
		lib.append(_chart("Brano %02d" % k, "user://songs/%d Brano" % k, "X", 100))
	var groups: Array[SongGroup] = SongListLogic.make_groups(lib, "title")
	assert_eq(groups.size(), 60)
	var rows: Array[SongRow] = SongListLogic.flatten(groups, {}, true)
	assert_eq(_count(rows, false), SongListLogic.AUTO_EXPAND_MAX_GROUPS, "una sola lettera non apre tutto")
	assert_eq(_count(rows, true), 60)


# ------------------------------------------------------------------ ordinamenti

func test_ordine_recenti() -> void:
	var lib: Array[BeatmapInfo] = []
	lib.append(_chart("Media", "user://songs/1 Media", "X", 100))
	lib.append(_chart("Zorro", "user://songs/2 Zorro", "X", 100))
	lib.append(_chart("Recente", "user://songs/3 Recente", "X", 100))
	lib.append(_chart("Antico", "user://songs/4 Antico", "X", 100))
	var played: Dictionary = {lib[0].osu_path: 1000, lib[2].osu_path: 5000}
	var groups: Array[SongGroup] = SongListLogic.make_groups(lib, "recent", SongListLogic.GROUP_PACK, played)
	var titles: Array[String] = []
	var stamps: Array[int] = []
	for g in groups:
		titles.append(g.title)
		stamps.append(g.last_played)
	assert_eq(stamps, [5000, 1000, 0, 0] as Array[int])
	assert_eq(titles, ["Recente", "Media", "Antico", "Zorro"] as Array[String], "mai giocati in fondo, in ordine alfabetico")
	# Stesso risultato nella lista piatta.
	var flat: Array[BeatmapInfo] = SongListLogic.sorted(lib, "recent", played)
	assert_eq(flat[0].title, "Recente")
	assert_eq(flat[3].title, "Zorro")


func test_piatta_per_difficolta_mescola_osu_ed_etterna() -> void:
	var lib: Array[BeatmapInfo] = []
	lib.append(_chart("Osu B", "user://songs/1 Osu B", "Dura", 150))
	lib.append(_chart("Pack A", "user://songs/P/Pack A", "Hard", 120, 10000, "P"))
	lib.append(_chart("Osu A", "user://songs/2 Osu A", "Media", 120))
	lib.append(_chart("Pack A", "user://songs/P/Pack A", "Easy", 50, 10000, "P"))
	lib.append(_chart("Osu A", "user://songs/2 Osu A", "Bis", 120))
	var groups: Array[SongGroup] = SongListLogic.make_groups(lib, "nps", SongListLogic.GROUP_FLAT)
	assert_eq(groups.size(), 1)
	assert_eq(groups[0].kind, SongGroup.Kind.FLAT)
	var rows: Array[SongRow] = SongListLogic.flatten(groups, {}, false)
	assert_eq(_count(rows, true), 0, "la lista piatta non ha intestazioni")
	var got: Array[String] = []
	for r in rows:
		got.append(r.info.title + "/" + r.info.version)
	# 5 → 12 (tre a pari merito: titolo, poi versione) → 15 NPS.
	assert_eq(got, ["Pack A/Easy", "Osu A/Bis", "Osu A/Media", "Pack A/Hard", "Osu B/Dura"] as Array[String])
	assert_eq(SongListView.chart_label(rows[0]), "Pack A  [Easy]", "nella lista piatta si vede il titolo")
	# Ordine deterministico: rimescolando l'ingresso il risultato non cambia.
	var reversed: Array[BeatmapInfo] = lib.duplicate()
	reversed.reverse()
	var again: Array[BeatmapInfo] = SongListLogic.make_groups(reversed, "nps", SongListLogic.GROUP_FLAT)[0].infos
	for k in again.size():
		assert_eq(again[k].osu_path, rows[k].info.osu_path)
	assert_almost(SongListLogic.difficulty_rating(lib[0]), 15.0)


func test_ordine_gruppi_per_difficolta_e_autore() -> void:
	var lib: Array[BeatmapInfo] = []
	lib.append(_chart("Uno", "user://songs/1 Uno", "X", 200, 10000, "", "a.mp3", "zeta"))
	lib.append(_chart("Due", "user://songs/2 Due", "X", 30, 10000, "", "a.mp3", "alfa"))
	lib.append(_chart("Tre", "user://songs/M/Tre", "X", 90, 10000, "Misto", "a.mp3", "beta"))
	lib.append(_chart("Quattro", "user://songs/M/Quattro", "X", 100, 10000, "Misto", "a.mp3", "gamma"))
	var by_nps: Array[SongGroup] = SongListLogic.make_groups(lib, "nps")
	assert_eq(by_nps[0].title, "Due", "NPS minimo del gruppo, crescente")
	assert_eq(by_nps[1].title, "Misto")
	var by_creator: Array[SongGroup] = SongListLogic.make_groups(lib, "creator")
	assert_eq(by_creator[0].creator, "alfa")
	assert_eq(by_creator[1].creator, "zeta")
	assert_eq(by_creator[2].title, "Misto", "un pacchetto di autori diversi va in fondo")
	assert_eq(by_creator[2].creator, "")


func test_chiavi_di_ordinamento_vecchie_e_sconosciute() -> void:
	for k in ["title", "bpm", "duration", "nps"]:
		assert_eq(SongListLogic.normalize_sort_key(k), k, "le chiavi della v0.6 restano valide")
	assert_eq(SongListLogic.normalize_sort_key("popolarita"), SongListLogic.SORT_DEFAULT)
	assert_eq(SongListLogic.SORT_KEYS.size(), SongListLogic.SORT_LABELS.size())


# ------------------------------------------------------------------ tastiera

func test_navigazione_righe() -> void:
	var groups: Array[SongGroup] = SongListLogic.make_groups(_three_packs(), "title")
	var rows: Array[SongRow] = SongListLogic.flatten(groups, {groups[0].id: true}, false)
	# Righe: H0, 10 mappe, H1, H2.
	assert_eq(rows.size(), 13)
	assert_eq(SongListLogic.step_row(rows, -1, 1), 0, "senza focus si parte dalla prima riga")
	assert_eq(SongListLogic.step_row(rows, 10, 1), 11, "dall'ultima mappa si scende sull'intestazione seguente")
	assert_true(rows[11].is_header())
	assert_eq(SongListLogic.step_row(rows, 12, 1), 12, "in fondo ci si ferma")
	assert_eq(SongListLogic.step_row(rows, 0, -1), 0)
	assert_eq(SongListLogic.header_index_for(rows, 5), 0, "freccia sinistra: intestazione del gruppo")
	assert_eq(SongListLogic.header_index_for(rows, 12), 12)
	var flat: Array[SongRow] = SongListLogic.flatten(SongListLogic.make_groups(_three_packs(), "title", "flat"), {}, false)
	assert_eq(SongListLogic.header_index_for(flat, 3), -1, "nella lista piatta non c'è niente da chiudere")


## La vista (senza albero di scena: niente disegno) tiene lo stato aperto/chiuso e il focus.
func test_vista_apri_chiudi_e_tastiera() -> void:
	var view := SongListView.new()
	var lib: Array[BeatmapInfo] = _three_packs()
	view.set_groups(SongListLogic.make_groups(lib, "title"))
	assert_eq(view.rows().size(), 3, "chiusi di default")
	assert_eq(view.chart_count(), 30)
	assert_eq(view.visible_infos().size(), 0)
	# Selezionare una mappa (es. all'apertura della schermata) apre solo il suo gruppo.
	var target: BeatmapInfo = lib[25]
	assert_true(view.select_path(target.osu_path))
	assert_eq(view.visible_infos().size(), 10)
	assert_true(view.is_group_open("pack:Gamma"))
	# Sinistra: chiude il gruppo e il focus va sull'intestazione (che non seleziona nulla).
	assert_true(view.focus_left())
	assert_true(view.has_header_focus())
	assert_eq(view.visible_infos().size(), 0)
	assert_eq(view.selected_path(), target.osu_path, "la selezione resta")
	# Su: intestazione precedente, sempre senza selezionare.
	view.move_focus(-1)
	assert_true(view.has_header_focus())
	assert_eq(view.selected_path(), target.osu_path)
	# Invio su un'intestazione: apre e va sulla prima mappa (non avvia la partita).
	assert_true(view.activate_focused())
	assert_false(view.has_header_focus())
	assert_true(view.is_group_open("pack:Beta"))
	assert_eq(view.selected_path(), view.rows()[2].info.osu_path)
	assert_false(view.activate_focused(), "Invio su una mappa: ci pensa la schermata (GIOCA)")
	assert_false(view.focus_right())
	# Tocco sull'intestazione = apri/chiudi.
	view.toggle_group(0)
	assert_true(view.is_group_open("pack:Alfa"))
	view.toggle_group(0)
	assert_false(view.is_group_open("pack:Alfa"))
	# Ricerca: si apre tutto; svuotandola torna lo stato salvato (solo Beta aperto).
	view.set_groups(SongListLogic.make_groups(lib, "title"), "brano")
	assert_eq(view.visible_infos().size(), 30)
	view.set_groups(SongListLogic.make_groups(lib, "title"), "")
	assert_eq(view.visible_infos().size(), 10)
	assert_true(view.is_group_open("pack:Beta"))
	view.collapse_all()
	assert_eq(view.visible_infos().size(), 0)
	view.free()
