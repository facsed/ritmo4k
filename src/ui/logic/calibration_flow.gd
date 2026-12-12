## Macchina a stati del wizard dell'offset (logica pura, testata con tempi sintetici).
##
## La schermata (calibration_wizard.gd) fa solo da "adattatore": legge i tempi dal SongClock,
## passa qui i tocchi e disegna quello che questa classe decide. Qui invece si decide:
##  - in che fase siamo e cosa viene dopo;
##  - quali offset dare al SongClock in ogni fase (clock_device_offset / clock_visual_offset);
##  - come trasformare i tocchi in una stima (CalibrationStats, robusta ai tocchi sbagliati).
##
## FASI
##  0 PROFILE        scelta del profilo audio (altoparlanti, cuffie con filo, Bluetooth, personalizzato).
##  1 LISTEN         ascolto cieco: si tocca a tempo con il click, 24 battiti (i primi 4 scartati).
##                   I tocchi sono in tempo GREZZO (SongClock.raw_time_ms: audio senza offset),
##                   quindi lo scarto medio È l'offset audio del dispositivo (tocchi in ritardo =
##                   offset positivo, vedi docs/CONTRATTI.md "Wave 1 – Audio").
##    LISTEN_RESULT  stima + affidabilità; se non è affidabile si propone di ripetere.
##  2 ALIGN          allineamento visivo SENZA toccare: le note arrivano sui click con l'offset
##                   audio già applicato; lo slider sposta l'offset visivo (−150..+150 ms).
##    ALIGN_TAP      alternativa "tocca a vista senza audio": musica muta, si tocca quando la nota
##                   arriva sulla linea. Vedi finish_align_tap() per il conto "per differenza".
##  3 VERIFY         verifica live: 16 note vere giudicate da un Ruleset vero, scarto medio dal vivo,
##                   ritocco fine ±1 ms dell'offset audio.
##    VERIFY_RESULT  "Salva sul profilo" oppure "Ripeti".
##
## SEGNI (uguali in tutto il progetto): offset positivo = giudizi/note PIÙ TARDI.
##  judge  = audio_grezzo − offset_audio            (rate sempre 1 nel wizard)
##  visual = judge − offset_visivo
class_name CalibrationFlow
extends RefCounted

enum Step { PROFILE, LISTEN, LISTEN_RESULT, ALIGN, ALIGN_TAP, VERIFY, VERIFY_RESULT }

## Fase 1: battiti ascoltati e battiti iniziali ignorati (servono per entrare nel ritmo).
const LISTEN_BEATS := 24
const DISCARD_BEATS := 4
## Fase 3: note giudicate e battiti di "attacco" prima della prima nota (4 click di conteggio).
const VERIFY_NOTES := 16
const VERIFY_COUNT_IN := 4
## Fase 2: escursione dello slider dell'offset visivo (ms).
const VISUAL_RANGE_MS := 150.0
## Margine dopo l'ultimo battito prima di chiudere una fase a tocchi (copre i tocchi in ritardo).
const END_MARGIN_MS := 600.0
## Ritocco fine della verifica: limite dell'offset audio (stessa escursione delle Impostazioni).
const AUDIO_RANGE_MS := 300.0

var step: Step = Step.PROFILE
## Modalità del playfield: BeatmapData.Mode.MANIA (4K) o TAIKO (Tamburo).
var mode: int = BeatmapData.Mode.MANIA
## Profilo audio scelto in fase 0 (OffsetConfig.PROFILE_*).
var profile: String = OffsetConfig.DEFAULT_PROFILE
## Offset candidati (ms reali). Partono dai valori salvati e vengono sostituiti dalle stime.
var audio_offset_ms: float = 0.0
var visual_offset_ms: float = 0.0

## Fase 1
var listen_taps: PackedFloat64Array = PackedFloat64Array()
var listen_estimate: CalibrationStats.Estimate = null
## Scarti della fase 1 (tutti, anche gli outlier): per il grafico della dispersione.
var listen_deltas: PackedFloat64Array = PackedFloat64Array()
## Fase 2, variante a tocchi
var align_taps: PackedFloat64Array = PackedFloat64Array()
var align_estimate: CalibrationStats.Estimate = null
## v0.6: la prova a vista usa una griglia di battiti infinita (niente indici fuori limite).
var align_session := VisualCalibrationSession.new()
## Offset visivo in uso mentre si toccava a vista (serve al conto per differenza).
var _align_tap_visual_used: float = 0.0
## Fase 3
var verify_beatmap: BeatmapData = null
var verify_ruleset: Ruleset = null
## Scarti dei tocchi della verifica riportati a "offset audio zero": scarto + offset audio in uso
## in quel momento. Così il ritocco fine aggiorna subito anche lo scarto medio mostrato.
var _verify_raw_offsets: PackedFloat64Array = PackedFloat64Array()
var _verify_events: Array[HitEvent] = []
## Fase 2 (allineamento): stati finti per il playfield, la nota "sparisce" quando tocca la linea.
var _align_states: PackedByteArray = PackedByteArray()
var _align_cursor: int = 0
var _align_last_ms: float = -INF
var _align_beatmap: BeatmapData = null


func _init(start_mode: int = BeatmapData.Mode.MANIA, start_profile: String = OffsetConfig.DEFAULT_PROFILE,
		start_audio_ms: float = 0.0, start_visual_ms: float = 0.0) -> void:
	mode = BeatmapData.Mode.TAIKO if start_mode == BeatmapData.Mode.TAIKO else BeatmapData.Mode.MANIA
	profile = start_profile if OffsetConfig.is_valid_profile(start_profile) else OffsetConfig.DEFAULT_PROFILE
	audio_offset_ms = start_audio_ms
	visual_offset_ms = clampf(start_visual_ms, -VISUAL_RANGE_MS, VISUAL_RANGE_MS)


# ------------------------------------------------------------------ informazioni per la schermata

## Numero della fase mostrato all'utente (0..3).
func phase_number() -> int:
	match step:
		Step.PROFILE: return 0
		Step.LISTEN, Step.LISTEN_RESULT: return 1
		Step.ALIGN, Step.ALIGN_TAP: return 2
	return 3


## Offset audio da dare al SongClock in questa fase. Nella fase 1 è 0: i tocchi si confrontano
## con l'audio grezzo (e così judge_time coincide con raw_time, niente conversioni).
func clock_device_offset() -> float:
	return 0.0 if step == Step.LISTEN or step == Step.LISTEN_RESULT or step == Step.PROFILE else audio_offset_ms


## Offset visivo da dare al SongClock in questa fase. Durante "tocca a vista" resta fermo il valore
## con cui è cominciata la prova (lo slider è nascosto, ma meglio non dipendere dalla UI).
func clock_visual_offset() -> float:
	if step == Step.ALIGN_TAP:
		return _align_tap_visual_used
	return visual_offset_ms if step >= Step.ALIGN else 0.0


## true se in questa fase il metronomo si deve sentire (ALIGN_TAP: musica muta).
func audio_audible() -> bool:
	return step != Step.ALIGN_TAP


## true se il playfield va mostrato (fase 1: oscurato, si ascolta e basta).
func playfield_visible() -> bool:
	return step == Step.ALIGN or step == Step.ALIGN_TAP or step == Step.VERIFY or step == Step.VERIFY_RESULT


## Mappa da dare al playfield in questa fase.
func beatmap_for_step() -> BeatmapData:
	if step == Step.VERIFY or step == Step.VERIFY_RESULT:
		return verify_beatmap
	if _align_beatmap == null:
		_align_beatmap = CalibrationChart.make_beatmap(mode)
		_align_states.resize(_align_beatmap.hit_objects.size())
	return _align_beatmap


## Battiti (ms di brano) delle fasi a tocchi: i primi LISTEN_BEATS della traccia.
static func tap_beats() -> PackedFloat64Array:
	var all: PackedFloat64Array = CalibrationChart.beat_times_ms()
	return all.slice(0, mini(LISTEN_BEATS, all.size()))


## Tempo (ms di brano) oltre il quale la fase a tocchi è finita.
static func tap_end_ms() -> float:
	var b: PackedFloat64Array = tap_beats()
	return b[b.size() - 1] + END_MARGIN_MS


# ------------------------------------------------------------------ fase 0: profilo

## Sceglie il profilo; offset_for_profile = offset audio già salvato per quel profilo.
func choose_profile(id: String, offset_for_profile: float) -> void:
	if not OffsetConfig.is_valid_profile(id):
		return
	profile = id
	audio_offset_ms = offset_for_profile


func set_mode(m: int) -> void:
	mode = BeatmapData.Mode.TAIKO if m == BeatmapData.Mode.TAIKO else BeatmapData.Mode.MANIA
	_align_beatmap = null
	verify_beatmap = null
	verify_ruleset = null


# ------------------------------------------------------------------ fase 1: ascolto cieco

func start_listen() -> void:
	step = Step.LISTEN
	listen_taps.clear()
	listen_estimate = null


## Tocco della fase 1 in tempo GREZZO (raw_time_ms). Restituisce il numero di tocchi contati.
func add_listen_tap(raw_ms: float) -> int:
	if step != Step.LISTEN:
		return listen_taps.size()
	listen_taps.append(raw_ms)
	return listen_taps.size()


## Chiude la fase 1. Se la stima è affidabile diventa l'offset audio candidato (arrotondato al ms:
## è la risoluzione degli slider). Se non lo è, l'offset resta quello di prima.
func finish_listen() -> CalibrationStats.Estimate:
	listen_deltas = CalibrationStats.taps_to_deltas(listen_taps, tap_beats(), DISCARD_BEATS)
	listen_estimate = CalibrationStats.compute(listen_deltas)
	if listen_estimate.is_reliable:
		audio_offset_ms = clampf(roundf(listen_estimate.offset_ms), -AUDIO_RANGE_MS, AUDIO_RANGE_MS)
	step = Step.LISTEN_RESULT
	return listen_estimate


## true se la fase 1 va chiusa al tempo grezzo t (dopo l'ultimo battito + margine).
func listen_should_end(raw_ms: float) -> bool:
	return step == Step.LISTEN and raw_ms >= tap_end_ms()


# ------------------------------------------------------------------ fase 2: allineamento visivo

func start_align() -> void:
	step = Step.ALIGN
	beatmap_for_step()
	reset_align_states()


func set_visual(ms: float) -> void:
	visual_offset_ms = clampf(roundf(ms), -VISUAL_RANGE_MS, VISUAL_RANGE_MS)


func nudge_visual(delta_ms: float) -> void:
	set_visual(visual_offset_ms + delta_ms)


## Didascalia direzionale dell'offset visivo (italiano). Positivo = note disegnate più tardi.
static func visual_direction_text(ms: float) -> String:
	if absf(ms) < 0.5:
		return "Nessuno spostamento"
	return ("Note dopo di %d ms" if ms > 0.0 else "Note prima di %d ms") % roundi(absf(ms))


## Stati per il playfield nella fase 2: una nota diventa HIT (e il playfield non la disegna più)
## quando il tempo VISIVO arriva al suo istante, cioè quando la nota tocca la linea. Se l'offset
## è giusto sparisce esattamente sul click. Cursore in avanti: costo O(1) per frame.
func align_states(visual_ms: float) -> PackedByteArray:
	var objs: Array[HitObjectData] = beatmap_for_step().hit_objects
	if step != Step.ALIGN and step != Step.ALIGN_TAP:
		return _align_states
	# Tempo tornato indietro (la traccia ricomincia): stati da capo.
	if visual_ms < _align_last_ms - 250.0:
		reset_align_states()
	_align_last_ms = visual_ms
	while _align_cursor < objs.size() and float(objs[_align_cursor].time_ms) <= visual_ms:
		_align_states[_align_cursor] = Ruleset.ObjectState.HIT
		_align_cursor += 1
	return _align_states


func reset_align_states() -> void:
	_align_states.fill(Ruleset.ObjectState.PENDING)
	_align_cursor = 0
	_align_last_ms = -INF


## Variante "tocca a vista senza audio": musica muta, si tocca quando la nota arriva sulla linea.
func start_align_tap() -> void:
	step = Step.ALIGN_TAP
	_align_tap_visual_used = visual_offset_ms
	align_taps.clear()
	align_estimate = null
	align_session.start(CalibrationChart.BPM, CalibrationChart.FIRST_BEAT_MS, DISCARD_BEATS)
	reset_align_states()


## Tocco a vista, in tempo di GIUDIZIO (judge_time_ms: offset audio già applicato).
## Restituisce i campioni validi (un tocco per battito): è il numero mostrato al giocatore.
func add_align_tap(judge_ms: float) -> int:
	if step != Step.ALIGN_TAP:
		return align_session.sample_count()
	if align_taps.size() < VisualCalibrationSession.MAX_SAMPLES * 4:
		align_taps.append(judge_ms)  # solo per diagnostica: il conto vero lo fa la sessione
	align_session.add_tap(judge_ms)
	return align_session.sample_count()


## true quando la prova a vista è finita: campioni sufficienti, timeout, oppure la traccia
## del metronomo sta per finire (oltre non ci sono più note da guardare).
func align_tap_should_end(judge_ms: float) -> bool:
	if step != Step.ALIGN_TAP:
		return false
	if judge_ms >= CalibrationChart.DURATION_MS - END_MARGIN_MS:
		align_session.finish()
		return true
	return align_session.update(judge_ms) != VisualCalibrationSession.State.RUNNING


## "Annulla" durante la prova a vista: si torna all'allineamento senza toccare l'offset.
func cancel_align_tap() -> void:
	align_session.cancel()
	if step == Step.ALIGN_TAP:
		step = Step.ALIGN
	reset_align_states()


## Offset visivo "per differenza". Con l'offset visivo V in uso la nota tocca la linea quando
## judge = nota + V; chi tocca a vista ha in più un suo ritardo visivo e: scarto d = V + e.
## (Il ritardo audio è già tolto dal tempo di giudizio: d è la DIFFERENZA tra il tocco a vista e
## quello che faresti a orecchio.) Perché i tocchi a vista diventino "in tempo" serve V' = −e,
## cioè V' = V − d. Se la stima non è affidabile l'offset visivo non cambia.
func finish_align_tap() -> CalibrationStats.Estimate:
	align_session.finish()
	align_estimate = CalibrationStats.compute(align_session.deltas())
	if align_estimate.sample_count < VisualCalibrationSession.MIN_VALID_SAMPLES:
		align_estimate.is_reliable = false
		align_estimate.reason = "Pochi tocchi validi (%d, ne servono almeno %d): riprova toccando a ogni nota." % [
				align_estimate.sample_count, VisualCalibrationSession.MIN_VALID_SAMPLES]
	if align_estimate.is_reliable and is_finite(align_estimate.offset_ms):
		set_visual(_align_tap_visual_used - align_estimate.offset_ms)
	step = Step.ALIGN
	reset_align_states()
	return align_estimate


# ------------------------------------------------------------------ fase 3: verifica live

## Prepara 16 note vere (dopo 4 click di conteggio) e un Ruleset vero che le giudica.
func start_verify() -> void:
	step = Step.VERIFY
	var first: float = CalibrationChart.FIRST_BEAT_MS + VERIFY_COUNT_IN * CalibrationChart.BEAT_INTERVAL_MS
	var end: float = first + VERIFY_NOTES * CalibrationChart.BEAT_INTERVAL_MS
	verify_beatmap = CalibrationChart.make_beatmap(mode, end, CalibrationChart.BEAT_INTERVAL_MS, first)
	var s := PlaySettings.new()
	s.audio_offset_ms = audio_offset_ms
	s.visual_offset_ms = visual_offset_ms
	verify_ruleset = Ruleset.create(verify_beatmap, s)
	verify_ruleset.judged.connect(_on_verify_judged)
	_verify_raw_offsets.clear()
	_verify_events.clear()


## Pressione della verifica, in tempo di giudizio (dal TouchInputRouter).
func verify_press(lane: int, judge_ms: float) -> void:
	if step == Step.VERIFY and verify_ruleset != null:
		verify_ruleset.press(lane, judge_ms)


func verify_release(lane: int, judge_ms: float) -> void:
	if step == Step.VERIFY and verify_ruleset != null:
		verify_ruleset.release(lane, judge_ms)


## Da chiamare a ogni frame col tempo di giudizio. Restituisce true quando la verifica è finita.
func verify_update(judge_ms: float) -> bool:
	if step != Step.VERIFY or verify_ruleset == null:
		return step == Step.VERIFY_RESULT
	verify_ruleset.update(judge_ms)
	var last: float = float(verify_beatmap.last_object_end_ms())
	if verify_ruleset.is_finished() and judge_ms > last + END_MARGIN_MS:
		step = Step.VERIFY_RESULT
		return true
	return false


## Ritocco fine (±1 ms) dell'offset audio durante o dopo la verifica.
func nudge_audio(delta_ms: float) -> void:
	audio_offset_ms = clampf(roundf(audio_offset_ms + delta_ms), -AUDIO_RANGE_MS, AUDIO_RANGE_MS)


## Scarto medio (ms reali, positivo = tocchi in ritardo) come sarebbe con l'offset audio ATTUALE.
## Alzare l'offset audio di δ sposta il tempo di giudizio indietro di δ, quindi ogni scarto
## misurato con l'offset A_i vale scarto + A_i − A_attuale.
func verify_mean_ms() -> float:
	if _verify_raw_offsets.is_empty():
		return 0.0
	var s: float = 0.0
	for v in _verify_raw_offsets:
		s += v
	return s / _verify_raw_offsets.size() - audio_offset_ms


func verify_count() -> int:
	return _verify_raw_offsets.size()


## Giudizi ricevuti (anche MISS), per la barra degli errori e il conteggio.
func verify_events() -> Array[HitEvent]:
	return _verify_events


func verify_states() -> PackedByteArray:
	return verify_ruleset.states if verify_ruleset != null else PackedByteArray()


func repeat_verify() -> void:
	start_verify()


func _on_verify_judged(e: HitEvent) -> void:
	_verify_events.append(e)
	if e.has_offset() and Judgement.is_basic(e.judgement) and not e.is_tail:
		_verify_raw_offsets.append(e.offset_ms + audio_offset_ms)
