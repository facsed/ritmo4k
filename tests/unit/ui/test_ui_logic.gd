## Test della logica pura dell'interfaccia (Agent C): formattazione, LRU, lista brani,
## grafico di densità, calibrazione, gradi. Niente autoload: solo classi RefCounted.
extends TestCase


# ------------------------------------------------------------------ helper

func _info(title: String, folder: String, mode: BeatmapData.Mode, bpm: float, dur: int, objects: int,
		version: String = "Normale", artist: String = "Artista") -> BeatmapInfo:
	var i := BeatmapInfo.new()
	i.title = title
	i.artist = artist
	i.creator = "mapper_" + title.to_lower()
	i.version = version
	i.folder_path = folder
	i.osu_path = folder.path_join(title + "_" + version + ".osu")
	i.mode = mode
	i.bpm_dominant = bpm
	i.duration_ms = dur
	i.first_object_ms = 0
	i.object_count = objects
	return i


func _library() -> Array[BeatmapInfo]:
	var out: Array[BeatmapInfo] = []
	out.append(_info("Zeta", "res://s/z", BeatmapData.Mode.MANIA, 180.0, 90000, 900, "Difficile"))
	out.append(_info("Alba", "res://s/a", BeatmapData.Mode.TAIKO, 140.0, 120000, 600, "Oni"))
	out.append(_info("Zeta", "res://s/z", BeatmapData.Mode.MANIA, 180.0, 90000, 300, "Facile"))
	out.append(_info("Mare", "res://s/m", BeatmapData.Mode.MANIA, 100.0, 60000, 120, "Normale", "Onde"))
	out.append(_info("Vecchia", "res://s/v", BeatmapData.Mode.STANDARD, 120.0, 60000, 100))
	out[1].tags = "festival tamburi"
	return out


# ------------------------------------------------------------------ formattazione

func test_mm_ss() -> void:
	assert_eq(UiFormat.mm_ss(0.0), "00:00")
	assert_eq(UiFormat.mm_ss(83500.0), "01:23", "tronca i decimi")
	assert_eq(UiFormat.mm_ss(599999.0), "09:59")
	assert_eq(UiFormat.mm_ss(3600000.0), "60:00", "oltre l'ora restano i minuti")
	assert_eq(UiFormat.mm_ss(-1500.0), "-00:01")


func test_decimali_e_rate() -> void:
	assert_eq(UiFormat.decimal(3.14159, 2), "3,14")
	assert_eq(UiFormat.rate(1.05), "1,05×")
	assert_eq(UiFormat.signed_ms(4.25), "+4,3 ms")
	assert_eq(UiFormat.signed_ms(-12.0), "-12,0 ms")
	assert_eq(UiFormat.percent(0.98765), "98,77%")
	assert_eq(UiFormat.score(1234567), "1.234.567")
	assert_eq(UiFormat.score(999), "999")


func test_passi_rate() -> void:
	assert_almost(UiFormat.step_rate(1.0, 1), 1.05)
	assert_almost(UiFormat.step_rate(1.0, -10), 0.5)
	assert_almost(UiFormat.step_rate(0.5, -1), 0.5, 0.0001, "non scende sotto 0,50")
	assert_almost(UiFormat.step_rate(1.95, 3), 2.0, 0.0001, "non supera 2,00")
	assert_almost(UiFormat.step_rate(1.0333, 0), 1.05, 0.0001, "si riallinea al passo 0,05")
	# Venti passi avanti e indietro tornano esattamente a 1,00 (niente errori accumulati).
	var r: float = 1.0
	for i in 20:
		r = UiFormat.step_rate(r, 1)
	for i in 20:
		r = UiFormat.step_rate(r, -1)
	assert_eq(r, 1.0)


# ------------------------------------------------------------------ LRU

func test_lru_scarta_il_meno_recente() -> void:
	var c := LruCache.new(3)
	c.put("a", 1)
	c.put("b", 2)
	c.put("c", 3)
	assert_eq(c.get_value("a"), 1, "leggere 'a' la rende recente")
	var evicted: Array = c.put("d", 4)
	assert_eq(evicted, ["b"], "esce 'b', la meno usata")
	assert_false(c.has("b"))
	assert_eq(c.keys(), ["c", "a", "d"])
	assert_eq(c.size(), 3)


func test_lru_aggiornamento_e_capacita_15() -> void:
	var c := LruCache.new(15)
	for i in 40:
		c.put(i, i * 10)
	assert_eq(c.size(), 15, "mai più di 15 mappe in memoria")
	assert_eq(c.get_value(39), 390)
	assert_null(c.get_value(0), "le vecchie sono state liberate")
	assert_eq(c.get_value(0, -1), -1, "valore di ripiego")
	c.put(30, 7)
	assert_eq(c.get_value(30), 7, "put su chiave esistente aggiorna senza duplicare")
	assert_eq(c.size(), 15)
	c.erase(30)
	assert_eq(c.size(), 14)
	c.clear()
	assert_eq(c.size(), 0)


# ------------------------------------------------------------------ lista brani

func test_filtro_testo_e_modalita() -> void:
	var lib: Array[BeatmapInfo] = _library()
	assert_eq(SongListLogic.filter(lib, "", SongListLogic.FILTER_ALL).size(), 4, "la modalità standard non è giocabile")
	assert_eq(SongListLogic.filter(lib, "", BeatmapData.Mode.TAIKO).size(), 1)
	assert_eq(SongListLogic.filter(lib, "", BeatmapData.Mode.MANIA).size(), 3)
	assert_eq(SongListLogic.filter(lib, "zeta", -1).size(), 2, "per titolo, maiuscole indifferenti")
	assert_eq(SongListLogic.filter(lib, "onde", -1).size(), 1, "per artista")
	assert_eq(SongListLogic.filter(lib, "mapper_mare", -1).size(), 1, "per mapper")
	assert_eq(SongListLogic.filter(lib, "tamburi", -1).size(), 1, "per tag")
	assert_eq(SongListLogic.filter(lib, "zeta facile", -1).size(), 1, "tutte le parole devono comparire")
	assert_eq(SongListLogic.filter(lib, "   ", -1).size(), 4, "solo spazi = nessun filtro")
	assert_eq(SongListLogic.filter(lib, "qqqqxxxxwwww", -1).size(), 0, "nessuna somiglianza: lista vuota")


## Ricerca tollerante ai refusi (BeatmapLibrary.search tramite SongListLogic): se le parole esatte non trovano nulla
## entra la ricerca sfocata; i filtri di modalità restano applicati dopo.
func test_ricerca_con_refusi() -> void:
	var lib: Array[BeatmapInfo] = _library()
	var typo: Array[BeatmapInfo] = SongListLogic.filter(lib, "tamburri", -1)
	assert_true(typo.size() >= 1, "un refuso trova lo stesso la mappa")
	assert_eq(typo[0].title, "Alba")
	assert_eq(SongListLogic.filter(lib, "tamburri", BeatmapData.Mode.MANIA).size(), 0, "filtro modalità dopo la ricerca")
	var searched: Array[BeatmapInfo] = SongListLogic.LibrarySearch.search(lib, "zeta", true)
	var groups: Array[Dictionary] = SongListLogic.build_from_search(searched, -1, "title")
	assert_eq(groups.size(), 1, "lista già cercata: un solo set")
	assert_eq((groups[0]["infos"] as Array[BeatmapInfo]).size(), 2)
	assert_eq(SongListLogic.build_from_search(lib, -1, "title").size(), 3, "la modalità standard resta esclusa")


func test_ordinamento() -> void:
	var lib: Array[BeatmapInfo] = SongListLogic.filter(_library(), "", -1)
	var by_title: Array[BeatmapInfo] = SongListLogic.sorted(lib, "title")
	assert_eq(by_title[0].title, "Alba")
	assert_eq(by_title[3].title, "Zeta")
	assert_eq(by_title[2].version, "Facile", "a parità di titolo prima la più facile (NPS)")
	var by_bpm: Array[BeatmapInfo] = SongListLogic.sorted(lib, "bpm")
	assert_eq(by_bpm[0].title, "Mare")
	var by_dur: Array[BeatmapInfo] = SongListLogic.sorted(lib, "duration")
	assert_eq(by_dur[3].title, "Alba")
	var by_nps: Array[BeatmapInfo] = SongListLogic.sorted(lib, "nps")
	assert_eq(by_nps[0].title, "Mare", "2 NPS")
	assert_eq(by_nps[3].version, "Difficile", "10 NPS")
	assert_eq(lib[0].title, "Zeta", "l'originale non viene riordinato")


func test_nps_usa_la_densita_se_presente() -> void:
	var i: BeatmapInfo = _info("X", "f", BeatmapData.Mode.MANIA, 120.0, 10000, 50)
	assert_almost(SongListLogic.nps_of(i), 5.0)
	i.density = ChartDensityData.new()
	i.density.bucket_count = 10
	i.density.average_nps = 7.5
	assert_almost(SongListLogic.nps_of(i), 7.5)


func test_raggruppamento_per_set() -> void:
	var groups: Array[Dictionary] = SongListLogic.build(_library(), "", -1, "title")
	assert_eq(groups.size(), 3)
	assert_eq(groups[0]["title"], "Alba")
	var zeta: Array[BeatmapInfo] = groups[2]["infos"]
	assert_eq(zeta.size(), 2, "le due difficoltà di Zeta stanno nello stesso gruppo")
	assert_eq(zeta[0].version, "Facile", "dentro il gruppo dalla più facile")
	var by_bpm: Array[Dictionary] = SongListLogic.build(_library(), "", -1, "bpm")
	assert_eq(by_bpm[0]["title"], "Mare", "l'ordine dei gruppi segue l'ordinamento scelto")


# ------------------------------------------------------------------ grafico di densità

func test_mappatura_x_tempo() -> void:
	assert_almost(DensityGraphMath.x_to_time(0.0, 200.0, 1000.0, 5000.0), 1000.0)
	assert_almost(DensityGraphMath.x_to_time(100.0, 200.0, 1000.0, 5000.0), 3000.0)
	assert_almost(DensityGraphMath.x_to_time(500.0, 200.0, 1000.0, 5000.0), 5000.0, 0.001, "clamp a destra")
	assert_almost(DensityGraphMath.x_to_time(-30.0, 200.0, 1000.0, 5000.0), 1000.0, 0.001, "clamp a sinistra")
	assert_almost(DensityGraphMath.x_to_time(50.0, 0.0, 1000.0, 5000.0), 1000.0, 0.001, "larghezza nulla")
	assert_almost(DensityGraphMath.time_to_x(3000.0, 200.0, 1000.0, 5000.0), 100.0)
	# Andata e ritorno.
	for x in [0.0, 37.5, 120.0, 199.0]:
		var t: float = DensityGraphMath.x_to_time(x, 200.0, 1000.0, 5000.0)
		assert_almost(DensityGraphMath.time_to_x(t, 200.0, 1000.0, 5000.0), x, 0.001)


func test_nps_locale_scalato_dal_rate() -> void:
	var d := ChartDensityData.new()
	d.start_ms = 0
	d.end_ms = 4000
	d.bucket_count = 4
	for k in 4:
		var l := PackedFloat32Array([0, 0, 0, 0])
		d.layers.append(l)
	d.layers[0][1] = 4.0
	d.layers[1][1] = 2.0
	assert_almost(DensityGraphMath.nps_at(d, 1500.0, 1.0, false), 6.0, 0.001, "4K: somma degli strati")
	assert_almost(DensityGraphMath.nps_at(d, 1500.0, 1.5, false), 9.0, 0.001, "NPS × rate")
	assert_almost(DensityGraphMath.nps_at(d, 1500.0, 1.0, true), 4.0, 0.001, "Tamburo: solo lo strato 0")
	assert_almost(DensityGraphMath.nps_at(null, 0.0, 1.0, false), 0.0)
	assert_almost(DensityGraphMath.real_time(60000.0, 1.5), 40000.0, 0.01, "a 1,5× un minuto dura 40 s")


# ------------------------------------------------------------------ calibrazione

func test_errore_rispetto_al_battito_piu_vicino() -> void:
	var beats := PackedFloat64Array([0.0, 500.0, 1000.0])
	assert_almost(CalibrationMath.nearest_error(530.0, beats), 30.0)
	assert_almost(CalibrationMath.nearest_error(980.0, beats), -20.0)
	assert_almost(CalibrationMath.nearest_error(260.0, beats), -240.0, 0.001, "metà strada: vince il successivo")
	assert_true(is_nan(CalibrationMath.nearest_error(10.0, PackedFloat64Array())))


func test_mediana_scarta_i_primi_quattro() -> void:
	# I primi 4 tocchi sono di assestamento (molto in ritardo): non devono pesare.
	var errs := PackedFloat64Array([200.0, 150.0, 120.0, 90.0, 20.0, 25.0, 30.0, 35.0, 40.0, 22.0, 28.0, 31.0, 500.0, 26.0, 29.0, 33.0])
	var a: Dictionary = CalibrationMath.analyze(errs)
	assert_eq(a["count"], 11, "16 - 4 scartati - 1 fuori soglia")
	assert_true(a["valid"])
	# Ordinati: 20 22 25 26 28 [29] 30 31 33 35 40 → mediana 29.
	assert_almost(a["median"], 29.0, 0.001)
	assert_almost(CalibrationMath.audio_offset_from(a), 29.0, 0.001, "tocchi in ritardo → offset positivo")
	assert_almost(CalibrationMath.visual_offset_from(a), -29.0, 0.001, "impulsi visti in ritardo → note mostrate prima")
	assert_true(a["stdev"] > 0.0 and a["stdev"] < 10.0)


func test_mediana_pari_dispari_e_pochi_dati() -> void:
	assert_almost(CalibrationMath.median(PackedFloat64Array([3.0, 1.0, 2.0])), 2.0)
	assert_almost(CalibrationMath.median(PackedFloat64Array([4.0, 1.0, 3.0, 2.0])), 2.5)
	assert_almost(CalibrationMath.median(PackedFloat64Array()), 0.0)
	var a: Dictionary = CalibrationMath.analyze(PackedFloat64Array([1.0, 2.0, 3.0, 4.0, 5.0]))
	assert_false(a["valid"], "un solo tocco dopo lo scarto non basta")
	assert_almost(CalibrationMath.stdev(PackedFloat64Array([2.0, 4.0, 4.0, 4.0, 5.0, 5.0, 7.0, 9.0])), 2.0)


# ------------------------------------------------------------------ gradi

func test_grado_argento_con_mod_che_nascondono() -> void:
	var none: Array[int] = []
	var hidden: Array[int] = [ModId.Id.HIDDEN]
	var fl: Array[int] = [ModId.Id.DOUBLE_TIME, ModId.Id.FLASHLIGHT]
	assert_false(GradeStyle.is_silver("SS", none))
	assert_true(GradeStyle.is_silver("SS", hidden))
	assert_true(GradeStyle.is_silver("S", fl))
	assert_false(GradeStyle.is_silver("A", hidden), "solo SS e S hanno la variante argento")
	assert_eq(GradeStyle.color("SS", hidden), GradeStyle.SILVER)
	assert_eq(GradeStyle.mods_text(fl), "VE TO")


## La barra di scorrimento verticale non deve toccare valori e pulsanti «+» delle colonne:
## il tema lascia uno spazio fisso tra contenuto e barra.
func test_tema_separa_contenuto_e_barra_di_scorrimento() -> void:
	var theme: Theme = UiTheme.get_theme()
	assert_true(theme.has_constant("scrollbar_h_separation", "ScrollContainer"), "spazio verso la barra verticale")
	assert_true(theme.get_constant("scrollbar_h_separation", "ScrollContainer") >= 10)
	assert_true(theme.get_constant("scrollbar_v_separation", "ScrollContainer") >= 10)


## AGENTS.md: niente nomi di altri giochi nei testi dell'interfaccia (il mini player mostrava
## «osu!» ed «Etterna» come provenienza del brano). Si guardano solo le stringhe, non i commenti.
func test_nessun_nome_di_altri_giochi_nei_testi() -> void:
	var regex := RegEx.create_from_string("\"[^\"]*(osu!|Etterna|Quaver|StepMania 5)[^\"]*\"")
	var stack: Array[String] = ["res://src/ui", "res://src/gameplay"]
	var found: PackedStringArray = []
	while not stack.is_empty():
		var dir: String = stack.pop_back()
		for sub in DirAccess.get_directories_at(dir):
			stack.append(dir.path_join(sub))
		for file in DirAccess.get_files_at(dir):
			if file.get_extension() != "gd":
				continue
			var path: String = dir.path_join(file)
			var lines: PackedStringArray = FileAccess.get_file_as_string(path).split("\n")
			for n in lines.size():
				var code: String = lines[n].strip_edges()
				if code.begins_with("#"):
					continue
				if regex.search(code) != null:
					found.append("%s:%d" % [path, n + 1])
	assert_eq(found, PackedStringArray(), "testi con nomi di altri giochi")


## Decisione del Director: i BPM mostrati seguono il rate, come durata e NPS.
func test_bpm_riscalati_dal_rate() -> void:
	var info := BeatmapInfo.new()
	info.bpm_min = 120.0
	info.bpm_max = 120.0
	info.bpm_dominant = 120.0
	assert_eq(SongListLogic.bpm_text(info), "120")
	assert_eq(SongListLogic.bpm_text(info, 1.5), "180")
	info.bpm_min = 90.0
	info.bpm_max = 180.0
	assert_eq(SongListLogic.bpm_text(info, 0.5), "45–90 (60)")
