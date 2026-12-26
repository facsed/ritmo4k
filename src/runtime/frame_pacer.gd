## Istante regolare di ogni fotogramma, per disegnare le note senza scatti.
##
## Lo schermo mostra i fotogrammi a distanza fissa, ma _process parte un po' prima o un po' dopo.
## Un fotogramma partito tardi ha quasi sempre il successivo che parte subito dietro: la coda assorbe
## il ritardo e lo schermo resta regolare. Le note devono quindi avanzare di un passo per fotogramma,
## non di due e poi di uno: misurato sul Nothing Phone 3, 495 partenze lente contro 4 ritardi veri.
## Se il ritardo è vero e resta, le note lo recuperano in pochi decimi di secondo senza saltare.
## Non accumula delta: è sempre agganciato all'orologio di sistema e non può allontanarsene di più
## di MAX_PERIODS. Serve solo al disegno; il giudizio usa il tempo vero.
class_name FramePacer
extends RefCounted

## Quota dello scarto corretta a ogni fotogramma.
const PULL := 0.05
## Oltre questo scarto (in periodi) si riparte dal tempo vero.
const MAX_PERIODS := 2.5
## Quota con cui si aggiorna la durata media dei fotogrammi.
const MEAN_PULL := 0.05
## Se la media non è vicina a un numero intero di periodi, la cadenza non è quella dello schermo.
const MEAN_TOLERANCE := 0.25

var _last: float = -1.0
var _before: float = 0.0
## Durata media dei fotogrammi in periodi: 1 = tutti, 2 = uno sì e uno no (60 FPS su 120 Hz).
var _mean: float = 1.0


func reset() -> void:
	_last = -1.0
	_mean = 1.0


## Di quanti microsecondi spostare il disegno del fotogramma partito a now_usec.
func shift_usec(now_usec: int, period_usec: float) -> float:
	var now: float = float(now_usec)
	if _last < 0.0 or period_usec <= 0.0:
		_last = now
		_before = now
		return 0.0
	_mean += (minf((now - _before) / period_usec, 4.0) - _mean) * MEAN_PULL
	_before = now
	var steps: float = maxf(1.0, roundf(_mean))
	var target: float = _last + steps * period_usec
	var error: float = now - target
	if absf(_mean - steps) > MEAN_TOLERANCE or absf(error) > period_usec * MAX_PERIODS:
		_last = now
	else:
		_last = target + error * PULL
	return _last - now
