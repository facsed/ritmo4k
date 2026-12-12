## Fase 2 del wizard, variante "tocca a vista senza audio": macchina a stati PURA (v0.6).
##
## Perché esiste: la versione 0.5 confrontava i tocchi con un array FINITO di 24 battiti e
## chiudeva la prova solo a un tempo fisso. Con tocchi a raffica, con l'orologio fermo o
## con la traccia arrivata in fondo, la prova poteva restare appesa o lavorare su dati senza
## senso (crash segnalato nel wizard, fase 2 "a vista").
## Qui invece i battiti sono una GRIGLIA PERIODICA INFINITA: il battito k sta a
## first_beat_ms + k × period_ms, per qualunque k. A ogni tocco si cerca il battito più vicino
## (k = roundi((t − first) / period)), quindi non si può mai uscire da un array.
## Regole:
##  - un tocco vale solo se |scarto| ≤ period × MATCH_WINDOW_RATIO (finestra ±45%);
##  - ogni battito conta UNA volta (il primo tocco): i tocchi a raffica non gonfiano i campioni;
##  - i primi `discard_beats` battiti servono a entrare nel ritmo e non contano;
##  - al massimo MAX_SAMPLES campioni (tetto di memoria per sessioni lunghe);
##  - la prova è COMPLETA a TARGET_SAMPLES campioni, oppure finisce per TIMEOUT
##    (con meno di MIN_VALID_SAMPLES campioni si invita a riprovare).
## Tutti i tempi sono in ms nello stesso riferimento (tempo di giudizio del SongClock).
class_name VisualCalibrationSession
extends RefCounted

enum State { IDLE, RUNNING, COMPLETE, INSUFFICIENT }

const TARGET_SAMPLES := 16
const MIN_VALID_SAMPLES := 6
const MAX_SAMPLES := 64
const MATCH_WINDOW_RATIO := 0.45
## Timeout morbido: oltre questo tempo dall'inizio della prova si chiude comunque.
const TIMEOUT_MS := 45000.0

var state: State = State.IDLE
var period_ms: float = 500.0
var first_beat_ms: float = 0.0
var discard_beats: int = 4
var target_samples: int = TARGET_SAMPLES
var timeout_ms: float = TIMEOUT_MS
## Tempo del primo update/tocco (riferimento del timeout).
var _start_ms: float = NAN
var _deltas: PackedFloat64Array = PackedFloat64Array()
var _matched: Dictionary = {}   # indice del battito -> true
var _taps_total: int = 0


## Prepara una prova nuova. bpm ≤ 0 o non finito: si usa 120 BPM (difesa contro dati rotti).
func start(bpm: float, p_first_beat_ms: float = 0.0, p_discard_beats: int = 4,
		p_target: int = TARGET_SAMPLES, p_timeout_ms: float = TIMEOUT_MS) -> void:
	var safe_bpm: float = bpm if is_finite(bpm) and bpm > 0.0 else 120.0
	period_ms = 60000.0 / safe_bpm
	first_beat_ms = p_first_beat_ms if is_finite(p_first_beat_ms) else 0.0
	discard_beats = maxi(0, p_discard_beats)
	target_samples = clampi(p_target, 1, MAX_SAMPLES)
	timeout_ms = p_timeout_ms if is_finite(p_timeout_ms) and p_timeout_ms > 0.0 else TIMEOUT_MS
	_deltas.clear()
	_matched.clear()
	_taps_total = 0
	_start_ms = NAN
	state = State.RUNNING


## Battito più vicino al tempo t (indice sulla griglia infinita, può essere negativo).
func nearest_beat(t_ms: float) -> int:
	return roundi((t_ms - first_beat_ms) / period_ms)


## Registra un tocco. Restituisce true se è diventato un campione.
func add_tap(t_ms: float) -> bool:
	if state != State.RUNNING or not is_finite(t_ms):
		return false
	_taps_total += 1
	if is_nan(_start_ms):
		_start_ms = t_ms
	if _deltas.size() >= MAX_SAMPLES:
		return false
	var k: int = nearest_beat(t_ms)
	if k < discard_beats or _matched.has(k):
		return false
	var delta: float = t_ms - (first_beat_ms + float(k) * period_ms)
	if absf(delta) > period_ms * MATCH_WINDOW_RATIO:
		return false
	_matched[k] = true
	_deltas.append(delta)
	return true


## Da chiamare a ogni frame. Restituisce lo stato (RUNNING finché la prova continua).
func update(t_ms: float) -> State:
	if state != State.RUNNING:
		return state
	if not is_finite(t_ms):
		return state
	if is_nan(_start_ms):
		_start_ms = t_ms
	if _deltas.size() >= target_samples:
		state = State.COMPLETE
	elif t_ms - _start_ms >= timeout_ms:
		state = State.COMPLETE if _deltas.size() >= MIN_VALID_SAMPLES else State.INSUFFICIENT
	return state


## Chiude subito la prova (es. "Annulla" o fine dei battiti mostrati).
func finish() -> State:
	if state == State.RUNNING:
		state = State.COMPLETE if _deltas.size() >= MIN_VALID_SAMPLES else State.INSUFFICIENT
	return state


func cancel() -> void:
	state = State.IDLE
	_deltas.clear()
	_matched.clear()
	_taps_total = 0
	_start_ms = NAN


func is_running() -> bool:
	return state == State.RUNNING


func sample_count() -> int:
	return _deltas.size()


func taps_total() -> int:
	return _taps_total


## Scarti accettati (ms, positivo = tocco in ritardo), un valore per battito.
func deltas() -> PackedFloat64Array:
	return _deltas.duplicate()
