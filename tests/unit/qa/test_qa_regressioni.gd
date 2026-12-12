## Test di regressione dei bug trovati nella revisione incrociata (Agent D, QA).
extends TestCase

const LibraryScript := preload("res://src/runtime/beatmap_library.gd")
const LibraryBench := preload("res://tests/unit/perf/test_perf_library.gd")


## L'offset audio è in ms reali: a rate 1,5 sposta il tempo della mappa di offset × 1,5.
func test_offset_audio_scala_col_rate() -> void:
	var c := SongClock.new()
	c.set_rate(1.5)
	c.audio_offset_ms = 20.0
	c.start(1000.0, false)
	c.pause()  # orologio congelato: il valore non cambia più
	assert_almost(c.time_ms(), 1000.0 - 30.0, 2.0, "offset 20 ms reali = 30 ms di mappa a 1,5×")
	c.set_rate(1.0)
	c.start(1000.0, false)
	c.pause()
	assert_almost(c.time_ms(), 1000.0 - 20.0, 2.0, "a 1,0× l'offset resta 20 ms")
	_free_clock(c)


## Offset visivo: negativo = note mostrate prima (tempo di disegno più avanti), scalato col rate.
func test_offset_visivo_segno_e_rate() -> void:
	assert_almost(ScrollMapper.visual_time(1000.0, -20.0, 1.0), 1020.0, 0.001, "note 20 ms prima")
	assert_almost(ScrollMapper.visual_time(1000.0, -20.0, 1.5), 1030.0, 0.001, "a 1,5× vale 30 ms di mappa")
	assert_almost(ScrollMapper.visual_time(1000.0, 0.0, 2.0), 1000.0, 0.001)


## Calibrazione: reazione visiva in ritardo di 20 ms -> offset visivo -20 -> note disegnate
## 20 ms prima, così il tocco "in ritardo" cade sulla nota.
func test_segni_calibrazione_coerenti() -> void:
	var errs := PackedFloat64Array()
	for i in 12:
		errs.append(20.0)
	var a: Dictionary = CalibrationMath.analyze(errs)
	var vis: float = CalibrationMath.visual_offset_from(a)
	assert_almost(vis, -20.0, 0.001)
	# la nota a t=1000 arriva sulla linea quando il tempo di disegno vale 1000, cioè a t=980:
	# il giocatore la vede e tocca 20 ms dopo, a t=1000 = in perfetto orario.
	assert_almost(ScrollMapper.visual_time(980.0, vis, 1.0), 1000.0, 0.001)
	# audio: tocchi 30 ms in ritardo -> offset audio +30 -> il tempo del gioco "arretra" di 30
	var aerr := PackedFloat64Array()
	for i in 12:
		aerr.append(30.0)
	var audio: float = CalibrationMath.audio_offset_from(CalibrationMath.analyze(aerr))
	var c := SongClock.new()
	c.audio_offset_ms = audio
	c.start(1030.0, false)  # il tocco arriva quando l'audio è a 1030 (30 ms dopo la nota a 1000)
	c.pause()
	assert_almost(c.time_ms(), 1000.0, 2.0, "il tocco tardivo viene giudicato in orario")
	_free_clock(c)


## Tamburo: con più effetti vivi la scritta del giudizio è solo quella del più recente.
func test_tamburo_una_sola_scritta_giudizio() -> void:
	var fx := PackedInt64Array([0, 0, 0, 0, 0, 0])
	var now: int = 10_000_000
	assert_eq(TaikoPlayfield.label_effect_index(fx, now), -1, "nessun effetto")
	fx[0] = now - 200_000
	fx[1] = now - 50_000
	assert_eq(TaikoPlayfield.label_effect_index(fx, now), 1, "solo il più recente")
	fx[2] = now - TaikoPlayfield.EFFECT_USEC - 1
	assert_eq(TaikoPlayfield.label_effect_index(fx, now), 1, "gli effetti scaduti non contano")


## Finestra su un secondo monitor (fuori dall'area di lavoro dello schermo principale):
## su PC nessun margine extra; su mobile i margini restano (notch, barre).
func test_safe_area_pc_senza_margini_extra() -> void:
	var work := Rect2i(0, 0, 1920, 1040)
	var v: Vector4 = UiSafeArea.insets_for(Vector2(1280, 720), work, Vector2i(2100, 100), Vector2i(1280, 720), false)
	assert_eq(v, Vector4.ZERO, "PC su secondo monitor")
	v = UiSafeArea.insets_for(Vector2(1280, 720), work, Vector2i(0, 0), Vector2i(1920, 1080), false)
	assert_eq(v, Vector4.ZERO, "PC a schermo intero sopra la barra delle applicazioni")
	var notch := Rect2i(80, 0, 2240, 1080)
	v = UiSafeArea.insets_for(Vector2(1280, 576), notch, Vector2i(0, 0), Vector2i(2400, 1080), true)
	assert_true(v.x > 0.0, "mobile: margine a sinistra per il notch")

## Note lunghe: le code (rilasci) non entrano nella barra degli errori né nello scarto medio
## suggerito nei Risultati; MISS e tick senza scarto (NAN) non producono NaN.
func test_scarto_medio_solo_tocchi() -> void:
	var events: Array[HitEvent] = []
	events.append(HitEvent.make(0, Judgement.Type.PERFECT, 10.0, 1000.0, 0))
	events.append(HitEvent.make(1, Judgement.Type.GREAT, 20.0, 1500.0, 1))
	events.append(HitEvent.make(1, Judgement.Type.GOOD, 90.0, 2500.0, 1, true))  # coda: rilascio tardivo
	events.append(HitEvent.make(2, Judgement.Type.MISS, NAN, 3000.0, 2))
	events.append(HitEvent.make(3, Judgement.Type.TICK_MISS, NAN, 3200.0, 3))
	var st: Dictionary = CalibrationMath.press_offset_stats(events)
	assert_eq(int(st["count"]), 2)
	assert_almost(float(st["mean"]), 15.0, 0.001, "la coda a +90 non sposta la media")
	assert_almost(float(st["ur"]), 50.0, 0.001, "deviazione 5 ms -> UR 50")
	assert_true(HitErrorModel.accepts(events[0]))
	assert_false(HitErrorModel.accepts(events[2]), "coda esclusa dalla barra")
	assert_false(HitErrorModel.accepts(events[3]), "MISS senza scarto escluso")
	assert_false(HitErrorModel.accepts(events[4]), "tick escluso")
	var empty: Array[HitEvent] = []
	var none: Dictionary = CalibrationMath.press_offset_stats(empty)
	assert_false(is_nan(float(none["mean"])) or is_nan(float(none["ur"])), "nessun NaN senza tocchi")

## Impostazioni › Offset: «1 mappe hanno» era sbagliato, e una mappa riportata a 0 in pausa
## contava come personalizzata.
func test_frase_offset_mappe() -> void:
	assert_eq(UiFormat.map_offsets_count({}), 0)
	assert_eq(UiFormat.map_offsets_count({"a.osu": 8.0, "b.osu": 0.0, "c.osu": -5.0}), 2, "lo 0 non conta")
	assert_eq(UiFormat.map_offsets_phrase(0), "Nessuna mappa ha")
	assert_eq(UiFormat.map_offsets_phrase(1), "1 mappa ha")
	assert_eq(UiFormat.map_offsets_phrase(3), "3 mappe hanno")


## Libreria: con la cache all'avvio la lista non è mai vuota, quindi la vecchia condizione
## "scansiona solo se vuota" non verificava mai la cache (mappe cancellate che restavano in
## lista, mappe nuove invisibili, vecchia library_cache.json letta a ogni avvio).
func test_libreria_verifica_la_cache_una_volta() -> void:
	var root: String = PerfHelpers.temp_dir("qa_verifica_libreria")
	var songs: String = root.path_join("songs")
	LibraryBench.write_maps(songs, 0, 1)
	var real: Array[BeatmapInfo] = LibraryScript.scan_folders([songs], {})
	var ghost: BeatmapInfo = BeatmapInfo.from_dict(real[0].to_dict())
	ghost.osu_path = root.path_join("cancellata/mappa.osu")
	var cached: Array[BeatmapInfo] = [real[0], ghost]
	var cache: String = root.path_join("cache.bin")
	LibraryScript.save_cache_file(cache, cached)
	var lib: Node = LibraryScript.new()
	lib.cache_path = cache
	lib.song_roots = [songs] as Array[String]
	lib._ready()
	assert_eq(lib.get_all().size(), 2, "avvio a caldo: anche la mappa cancellata, dalla cache")
	assert_true(lib.needs_verification(), "nessuna scansione ancora")
	lib.scan_now()
	assert_eq(lib.get_all().size(), 1, "la scansione toglie la mappa cancellata")
	assert_false(lib.needs_verification())
	lib.verify_once()  # già verificata: non riparte
	assert_false(lib.is_scanning())
	lib.free()


## SongClock fuori dall'albero: il player interno non è ancora suo figlio, va liberato a mano.
func _free_clock(c: SongClock) -> void:
	c._player.free()
	c.free()
