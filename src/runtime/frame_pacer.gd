## Istante regolare di ogni fotogramma, per disegnare le note senza scatti.
##
## Lo schermo mostra i fotogrammi a distanza fissa, ma _process parte un po' prima o un po' dopo,
## a seconda di quando la coda si libera. Disegnando le note all'istante di partenza, quei
## millisecondi diventano passi di lunghezza diversa. Qui l'istante viene riportato sulla cadenza
## dello schermo: passi interi del periodo, con una piccola correzione verso il tempo vero.
## Non accumula delta: è sempre agganciato all'orologio di sistema e non può allontanarsene di più
## di un periodo. Serve solo al disegno; il giudizio usa il tempo vero.
class_name FramePacer
extends RefCounted

## Quota dello scarto corretta a ogni fotogramma.
const PULL := 0.1
## Dopo un blocco così lungo (in periodi) si riparte dal tempo vero.
const RESET_PERIODS := 8.0

var _last: float = -1.0


func reset() -> void:
	_last = -1.0


## Di quanti microsecondi spostare il disegno del fotogramma partito a now_usec.
func shift_usec(now_usec: int, period_usec: float) -> float:
	var now: float = float(now_usec)
	if _last < 0.0 or period_usec <= 0.0 or now - _last > period_usec * RESET_PERIODS:
		_last = now
		return 0.0
	var target: float = _last + maxf(1.0, roundf((now - _last) / period_usec)) * period_usec
	var error: float = now - target
	_last = now if absf(error) > period_usec else target + error * PULL
	return _last - now
