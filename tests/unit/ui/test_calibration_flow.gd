## Wizard dell'offset: macchina a stati CalibrationFlow con un SongClock finto (tempi sintetici).
## Il clock finto ridefinisce solo raw_time_ms(): judge_time_ms() e visual_time_ms() usano le
## formule vere di SongClock, quindi il test copre anche i segni degli offset.
extends TestCase


## SongClock che restituisce un tempo "grezzo" scelto dal test (nessun audio, nessun filtro).
class FakeClock extends SongClock:
	var now_raw: float = 0.0

	func raw_time_ms() -> float:
		return now_raw


## Piccolo tremolio deterministico a media zero (ms), come le dita vere.
const JITTER: Array[float] = [-2.0, 1.0, 0.0, 2.0, -1.0]


func _clock() -> FakeClock:
	return FakeClock.new()


func _free(c: FakeClock) -> void:
	c._player.free()  # fuori dall'albero il player non è figlio del clock
	c.free()


## Come fa la schermata: offset della fase corrente copiati nel clock.
func _sync(flow: CalibrationFlow, c: FakeClock) -> void:
	c.configure_offsets(flow.clock_device_offset(), flow.clock_visual_offset(), 0.0, 0.0)


## Fase 1 simulata: un tocco per battito, sempre `late_ms` dopo il click (più il tremolio).
## Il tempo arriva come lo darebbe il TouchInputRouter (giudizio) e la schermata lo riporta a grezzo.
func _listen(flow: CalibrationFlow, c: FakeClock, late_ms: float) -> CalibrationStats.Estimate:
	flow.start_listen()
	_sync(flow, c)
	var beats: PackedFloat64Array = CalibrationFlow.tap_beats()
	for i in beats.size():
		c.now_raw = beats[i] + late_ms + JITTER[i % JITTER.size()]
		var judge: float = c.time_ms()
		flow.add_listen_tap(judge + c.judge_offset_ms())
	c.now_raw = CalibrationFlow.tap_end_ms()
	assert_true(flow.listen_should_end(c.raw_time_ms()), "dopo l'ultimo battito la fase 1 finisce")
	return flow.finish_listen()


## Fase 3 simulata: l'utente tocca ogni nota `late_ms` dopo (in tempo grezzo, come in fase 1).
func _verify(flow: CalibrationFlow, c: FakeClock, late_ms: float) -> void:
	flow.start_verify()
	_sync(flow, c)
	for o in flow.verify_beatmap.hit_objects:
		c.now_raw = float(o.time_ms) + late_ms
		var lane: int = o.column
		flow.verify_press(lane, c.time_ms())
		flow.verify_release(lane, c.time_ms() + 40.0)
		flow.verify_update(c.time_ms())
	c.now_raw = float(flow.verify_beatmap.last_object_end_ms()) + 2000.0
	assert_true(flow.verify_update(c.time_ms()), "verifica conclusa")


func test_tocchi_in_ritardo_di_75_ms_danno_75() -> void:
	var c := _clock()
	var flow := CalibrationFlow.new(OffsetConfig.PROFILE_WIRED, 0.0, 0.0)
	assert_eq(flow.phase_number(), 0)
	var e: CalibrationStats.Estimate = _listen(flow, c, 75.0)
	assert_true(e.is_reliable, "stima affidabile: " + e.reason)
	assert_almost(e.offset_ms, 75.0, 0.5, "stima dell'offset audio")
	assert_eq(e.sample_count, CalibrationFlow.LISTEN_BEATS - CalibrationFlow.DISCARD_BEATS, "primi 4 battiti scartati")
	assert_almost(flow.audio_offset_ms, 75.0, 0.5, "diventa l'offset candidato")
	assert_eq(flow.step, CalibrationFlow.Step.LISTEN_RESULT)
	_free(c)


func test_verifica_live_dopo_la_stima_da_scarto_zero() -> void:
	var c := _clock()
	var flow := CalibrationFlow.new(OffsetConfig.PROFILE_WIRED, 0.0, 0.0)
	_listen(flow, c, 75.0)
	flow.start_align()
	assert_almost(flow.clock_device_offset(), 75.0, 0.5, "in fase 2 l'offset audio è applicato")
	_verify(flow, c, 75.0)
	assert_eq(flow.verify_count(), CalibrationFlow.VERIFY_NOTES, "16 note giudicate")
	assert_almost(flow.verify_mean_ms(), 0.0, 1.0, "lo stesso ritardo ora è 'in tempo'")
	for ev in flow.verify_events():
		assert_true(ev.judgement != Judgement.Type.MISS, "nessun MISS")
	# Ritocco fine: +1 ms di offset audio = tocchi 1 ms più "in anticipo".
	var before: float = flow.verify_mean_ms()
	flow.nudge_audio(1.0)
	assert_almost(flow.verify_mean_ms(), before - 1.0, 0.001)
	assert_eq(flow.step, CalibrationFlow.Step.VERIFY_RESULT)
	_free(c)


func test_senza_stima_affidabile_l_offset_non_cambia() -> void:
	var c := _clock()
	var flow := CalibrationFlow.new(OffsetConfig.PROFILE_BLUETOOTH, 120.0, 0.0)
	flow.start_listen()
	_sync(flow, c)
	# Solo 6 tocchi: troppo pochi.
	var beats: PackedFloat64Array = CalibrationFlow.tap_beats()
	for i in range(4, 10):
		flow.add_listen_tap(beats[i] + 30.0)
	var e: CalibrationStats.Estimate = flow.finish_listen()
	assert_false(e.is_reliable)
	assert_true(e.reason != "", "motivo in italiano")
	assert_almost(flow.audio_offset_ms, 120.0, 0.001, "resta il valore salvato del profilo")
	_free(c)


func test_offset_visivo_slider_e_diciture() -> void:
	var flow := CalibrationFlow.new()
	flow.start_align()
	flow.nudge_visual(10.0)
	flow.nudge_visual(1.0)
	assert_almost(flow.visual_offset_ms, 11.0, 0.001)
	flow.set_visual(400.0)
	assert_almost(flow.visual_offset_ms, CalibrationFlow.VISUAL_RANGE_MS, 0.001, "limite +300")
	flow.set_visual(-999.0)
	assert_almost(flow.visual_offset_ms, -CalibrationFlow.VISUAL_RANGE_MS, 0.001, "limite −300")
	assert_eq(CalibrationFlow.visual_direction_text(12.0), "Note dopo di 12 ms")
	assert_eq(CalibrationFlow.visual_direction_text(-7.0), "Note prima di 7 ms")
	assert_eq(CalibrationFlow.visual_direction_text(0.2), "Nessuno spostamento")
	assert_almost(flow.clock_visual_offset(), -CalibrationFlow.VISUAL_RANGE_MS, 0.001, "in fase 2 va al clock")


func test_stati_della_fase_2_spariscono_sulla_linea() -> void:
	var flow := CalibrationFlow.new()
	flow.start_align()
	var first: float = CalibrationChart.FIRST_BEAT_MS
	var st: PackedByteArray = flow.align_states(first - 1.0)
	assert_eq(int(st[0]), Ruleset.ObjectState.PENDING, "prima della linea si vede")
	st = flow.align_states(first)
	assert_eq(int(st[0]), Ruleset.ObjectState.HIT, "sulla linea sparisce")
	assert_eq(int(st[1]), Ruleset.ObjectState.PENDING)
	st = flow.align_states(0.0)
	assert_eq(int(st[0]), Ruleset.ObjectState.PENDING, "traccia ricominciata: stati da capo")


## Tocco a vista: con offset visivo 10 in uso e un ritardo visivo di 20 ms, scarto = 30 e il
## nuovo offset visivo è 10 − 30 = −20 (note 20 ms prima, così i tocchi a vista tornano in tempo).
func test_tocco_a_vista_per_differenza() -> void:
	var c := _clock()
	var flow := CalibrationFlow.new(OffsetConfig.PROFILE_WIRED, 50.0, 10.0)
	flow.start_align()
	flow.start_align_tap()
	assert_false(flow.audio_audible(), "musica muta")
	_sync(flow, c)
	var beats: PackedFloat64Array = CalibrationFlow.tap_beats()
	for i in beats.size():
		# La nota tocca la linea quando visual == beat, cioè judge = beat + V.
		var judge_target: float = beats[i] + flow.clock_visual_offset() + 20.0 + JITTER[i % JITTER.size()]
		c.now_raw = judge_target + c.judge_offset_ms()
		assert_almost(c.visual_time_ms(), beats[i] + 20.0 + JITTER[i % JITTER.size()], 0.001, "formula visiva")
		flow.add_align_tap(c.time_ms())
	var e: CalibrationStats.Estimate = flow.finish_align_tap()
	assert_true(e.is_reliable, e.reason)
	assert_almost(flow.visual_offset_ms, -20.0, 0.5)
	assert_eq(flow.step, CalibrationFlow.Step.ALIGN)
	_free(c)


func test_fasi_e_offset_per_il_clock() -> void:
	var flow := CalibrationFlow.new(OffsetConfig.PROFILE_SPEAKERS, 30.0, 5.0)
	assert_false(flow.playfield_visible())
	flow.choose_profile(OffsetConfig.PROFILE_BLUETOOTH, 180.0)
	assert_eq(flow.profile, OffsetConfig.PROFILE_BLUETOOTH)
	assert_almost(flow.audio_offset_ms, 180.0, 0.001, "offset salvato del profilo scelto")
	flow.choose_profile("inesistente", 0.0)
	assert_eq(flow.profile, OffsetConfig.PROFILE_BLUETOOTH, "profilo sconosciuto ignorato")
	flow.start_listen()
	assert_eq(flow.phase_number(), 1)
	assert_almost(flow.clock_device_offset(), 0.0, 0.001, "fase 1 in tempo grezzo")
	assert_almost(flow.clock_visual_offset(), 0.0, 0.001)
	assert_false(flow.playfield_visible(), "ascolto cieco: playfield oscurato")
	flow.start_align()
	assert_eq(flow.phase_number(), 2)
	assert_true(flow.playfield_visible())
	flow.start_verify()
	assert_eq(flow.phase_number(), 3)
	assert_eq(flow.verify_beatmap.hit_objects.size(), CalibrationFlow.VERIFY_NOTES)
	var first: float = float(flow.verify_beatmap.hit_objects[0].time_ms)
	assert_almost(first, CalibrationChart.FIRST_BEAT_MS + 4 * CalibrationChart.BEAT_INTERVAL_MS, 0.5,
			"4 click di conteggio prima della prima nota")


## Codex: un offset visivo salvato oltre l'escursione dello slider (±150, le Impostazioni arrivano
## a ±300) veniva ridotto all'apertura e risalvato anche senza toccarlo.
func test_offset_visivo_fuori_scala_resta_se_non_lo_si_tocca() -> void:
	for start: float in [420.0, -420.0]:
		var f := CalibrationFlow.new(OffsetConfig.DEFAULT_PROFILE, 0.0, start)
		assert_eq(f.visual_offset_ms, start, "valore iniziale conservato")
		f.set_visual(10.0)
		assert_eq(f.visual_offset_ms, 10.0, "una modifica esplicita usa la scala dello slider")


## Codex: da un valore oltre la scala (vecchio o importato) un «+1» saltava al bordo.
func test_ritocco_da_offset_visivo_fuori_scala() -> void:
	var f := CalibrationFlow.new(OffsetConfig.DEFAULT_PROFILE, 0.0, 420.0)
	f.nudge_visual(1.0)
	assert_eq(f.visual_offset_ms, 420.0, "non oltre il valore di partenza")
	f.nudge_visual(-1.0)
	assert_eq(f.visual_offset_ms, 419.0)


## Tocchi irregolari: la stima resta "non affidabile", ma chi gioca può scegliere di usarla.
func test_stima_incerta_utilizzabile_a_scelta() -> void:
	var f := CalibrationFlow.new("speakers", 5.0, 0.0)
	f.start_listen()
	var i: int = 0
	for b in CalibrationFlow.tap_beats():
		f.add_listen_tap(b + 80.0 + (30.0 if i % 2 == 0 else -30.0))
		i += 1
	assert_false(f.finish_listen().is_reliable, "dispersione alta")
	assert_almost(f.audio_offset_ms, 5.0, 0.001, "da sola non cambia l'offset")
	assert_true(f.can_use_estimate(), "abbastanza tocchi")
	f.use_estimate()
	assert_almost(f.audio_offset_ms, 80.0, 1.0, "offset scelto")


func test_pochi_tocchi_non_utilizzabili() -> void:
	var f := CalibrationFlow.new("speakers", 5.0, 0.0)
	f.start_listen()
	f.add_listen_tap(CalibrationFlow.tap_beats()[6] + 80.0)
	f.finish_listen()
	f.use_estimate()
	assert_false(f.can_use_estimate(), "un tocco solo")
	assert_almost(f.audio_offset_ms, 5.0, 0.001, "offset invariato")
