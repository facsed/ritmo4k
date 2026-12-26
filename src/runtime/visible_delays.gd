## Stima dei ritardi che arrivano davvero sullo schermo, distinti dagli avvii irregolari.
##
## Un fotogramma partito tardi non si vede se i successivi recuperano. Qui si segue la linea degli
## avvii puntuali: conta come ritardo solo uno scarto che resta per HOLD fotogrammi di fila.
## È una stima: la misura esatta la dà solo SurfaceFlinger, via adb.
class_name VisibleDelays
extends RefCounted

const HOLD := 3
const THRESHOLD := 0.75
## Per quanti fotogrammi dopo un ritardo contato un recupero lo cancella: la coda l'aveva assorbito.
const RECOVERY := 30

var count: int = 0
var _line: float = -1.0
var _held: int = 0
var _least: float = 0.0
var _since: int = RECOVERY
var _last_added: int = 0
var _recovered: float = 0.0


func reset() -> void:
	count = 0
	pause()


## Interrompe la misura senza perdere il conto.
func pause() -> void:
	_line = -1.0
	_held = 0
	_since = RECOVERY


func push(now_usec: int, period_usec: float) -> void:
	var now: float = float(now_usec)
	if _line < 0.0 or period_usec <= 0.0:
		_line = now
		return
	_line += period_usec
	var late: float = now - _line
	_since += 1
	if late <= 0.0:
		# Gli avvii tornano indietro sulla linea di prima: nessun fotogramma era andato perso.
		if _since <= RECOVERY and _last_added > 0:
			_recovered -= late
			if _recovered >= period_usec * THRESHOLD * _last_added:
				count -= _last_added
				_last_added = 0
		_line = now
		late = 0.0
	# Il periodo dichiarato non è mai esatto: la linea segue piano gli avvii.
	_line += minf(late, period_usec * 0.5) * 0.02
	if late < period_usec * THRESHOLD:
		_held = 0
		return
	_least = late if _held == 0 else minf(_least, late)
	_held += 1
	if _held >= HOLD:
		_last_added = maxi(1, roundi(_least / period_usec))
		count += _last_added
		_since = 0
		_recovered = 0.0
		_line += _least
		_held = 0
