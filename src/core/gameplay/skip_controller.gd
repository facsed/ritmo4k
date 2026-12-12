## Pulsante "Salta" in partita: logica PURA (v0.6, piano 3.5).
##
## Si può saltare:
##  - l'INTRO, se la prima nota arriva abbastanza tardi;
##  - le PAUSE LUNGHE tra due note (opzionale).
## Il salto atterra sempre "lead_in" prima della nota successiva, così restano almeno 2 s REALI
## per prepararsi anche a velocità 1,5×: lead_in_map = max(2000, 2000 × rate, approach_ms).
## (Tempi in ms della MAPPA: a rate r, 2000 ms reali sono 2000 × r ms di mappa.)
##
## Lezione di un client di riferimento (bug noto: pulsante inutilizzabile dopo un "riprova"
## perché lo stato "disabilitato" restava agganciato): qui evaluate() è una FUNZIONE PURA del
## tempo corrente. Nessun flag permanente: dopo un retry o un seek all'indietro il pulsante torna.
class_name SkipController
extends RefCounted

## Margine reale prima della nota su cui si atterra.
const SKIP_LEAD_IN_REAL_MS := 2000.0
## L'intro si può saltare solo se la prima nota è ad almeno questo tempo (ms di mappa) e se il
## salto fa risparmiare almeno SKIP_MIN_SAVED_MS.
const SKIP_INTRO_MIN_FIRST_MS := 3000.0
const SKIP_MIN_SAVED_MS := 1000.0
## Pausa vuota minima tra due note per offrire il salto (ms di mappa) e attesa dopo la nota.
const SKIP_BREAK_MIN_GAP_MS := 8000.0
const SKIP_BREAK_COOLDOWN_MS := 1500.0

enum Kind { NONE, INTRO, BREAK }


## Stato del pulsante a un certo istante.
class SkipState:
	extends RefCounted
	var visible: bool = false
	var kind: int = Kind.NONE
	## Tempo (ms di mappa) su cui atterra il salto.
	var target_ms: float = 0.0
	## Inizio e fine della finestra in cui il pulsante è attivo (ms di mappa).
	var window_start_ms: float = 0.0
	var window_end_ms: float = 0.0
	## Ms di mappa che restano prima che il pulsante sparisca.
	var remaining_ms: float = 0.0
	## 0..1: quanta parte della finestra è già passata (barra di avanzamento).
	var progress: float = 0.0


var rate: float = 1.0
var lead_in_ms: float = SKIP_LEAD_IN_REAL_MS
var enabled: bool = true
## Finestre: ogni voce [inizio, fine, target, tipo].
var _windows: Array[PackedFloat64Array] = []


## Prepara le finestre di salto. objects in ordine di tempo (come BeatmapData.hit_objects).
## approach_ms: tempo (ms di mappa) in cui una nota è già visibile prima di arrivare.
func configure(objects: Array[HitObjectData], p_rate: float, approach_ms: float,
		practice_enabled: bool, allow_break_skip: bool = true) -> void:
	rate = p_rate if is_finite(p_rate) and p_rate > 0.0 else 1.0
	var appr: float = approach_ms if is_finite(approach_ms) else 0.0
	lead_in_ms = maxf(SKIP_LEAD_IN_REAL_MS, maxf(SKIP_LEAD_IN_REAL_MS * rate, appr))
	enabled = not practice_enabled  # in pratica A–B il salto non ha senso (loop corto)
	_windows.clear()
	if objects.is_empty():
		return
	# intro
	var first: float = float(objects[0].time_ms)
	var target: float = maxf(0.0, first - lead_in_ms)
	if first >= SKIP_INTRO_MIN_FIRST_MS and target - SKIP_MIN_SAVED_MS > 0.0:
		_windows.append(PackedFloat64Array([-INF, target - SKIP_MIN_SAVED_MS, target, Kind.INTRO]))
	if not allow_break_skip:
		return
	# pause lunghe: confronto con la FINE più tarda finora (le note lunghe si sovrappongono)
	var last_end: float = maxf(float(objects[0].time_ms), float(objects[0].end_time_ms))
	for i in range(1, objects.size()):
		var o: HitObjectData = objects[i]
		var start: float = float(o.time_ms)
		if start - last_end >= SKIP_BREAK_MIN_GAP_MS:
			var w0: float = last_end + SKIP_BREAK_COOLDOWN_MS
			var bt: float = start - lead_in_ms
			var w1: float = bt - SKIP_MIN_SAVED_MS
			if w1 > w0:
				_windows.append(PackedFloat64Array([w0, w1, bt, Kind.BREAK]))
		last_end = maxf(last_end, maxf(start, float(o.end_time_ms)))


## Stato al tempo t (ms di mappa). Funzione pura: nessun effetto collaterale.
func evaluate(current_map_ms: float) -> SkipState:
	var s := SkipState.new()
	if not enabled or not is_finite(current_map_ms):
		return s
	for w in _windows:
		if current_map_ms >= w[0] and current_map_ms < w[1]:
			s.visible = true
			s.kind = int(w[3])
			s.target_ms = w[2]
			s.window_start_ms = w[0] if is_finite(w[0]) else minf(0.0, current_map_ms)
			s.window_end_ms = w[1]
			s.remaining_ms = w[1] - current_map_ms
			var span: float = maxf(1.0, s.window_end_ms - s.window_start_ms)
			s.progress = clampf((current_map_ms - s.window_start_ms) / span, 0.0, 1.0)
			return s
	return s


## Numero di finestre (intro + pause), per test e diagnostica.
func window_count() -> int:
	return _windows.size()
