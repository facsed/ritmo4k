## COPIA DI CONFRONTO (solo test) del vecchio ClockSmoother asimmetrico della v0.2, usata da
## test_clock_filter_bias.gd per misurare il suo bias con lo stesso generatore del filtro nuovo.
## Non usarla nel gioco.
## Logica pura del clock ibrido di SongClock (niente Node, niente AudioServer: testabile).
##
## Idea: il tempo "liscio" avanza con l'orologio di sistema (microsecondi) moltiplicato per il
## rate; ogni volta che arriva un campione della posizione audio lo usiamo per correggere
## piano piano la deriva. Regole:
##  - guardiano monotonico sui campioni: un campione audio MINORE del precedente è vecchio
##    (thread audio e thread di gioco non sono sincronizzati) e viene scartato;
##  - scarto piccolo: correzione dolce (una frazione per campione), così non si vedono scatti;
##  - scarto grande (> snap_threshold_ms × rate): riallineamento immediato (seek, buffer perso);
##  - il tempo restituito non torna mai indietro mentre si gioca (al massimo resta fermo
##    finché il riferimento lo raggiunge).
## Tutti i tempi sono in ms nella scala della MAPPA; gli istanti di sistema in microsecondi.
extends RefCounted

## Oltre questo scarto (ms mappa a rate 1) si salta direttamente alla posizione audio.
var snap_threshold_ms: float = 80.0
## Frazione dello scarto corretta a ogni campione quando l'audio è AVANTI (recuperiamo in fretta).
var correction_forward: float = 0.1
## Frazione dello scarto corretta quando l'audio è INDIETRO (rallentiamo piano).
var correction_backward: float = 0.05

var _rate: float = 1.0
var _base_ms: float = 0.0       # tempo mappa all'istante _base_usec
var _base_usec: int = 0
var _last_audio_ms: float = -INF  # ultimo campione audio accettato
var _last_out_ms: float = -INF    # ultimo tempo restituito (guardiano dell'uscita)
var _frozen: bool = true          # fermo/in pausa il tempo non avanza (parte fermo: serve unfreeze)


## Riparte da t_ms all'istante now_usec (start, seek, ripresa dopo un loop).
func reset(t_ms: float, now_usec: int) -> void:
	_base_ms = t_ms
	_base_usec = now_usec
	_last_audio_ms = -INF
	_last_out_ms = -INF


## Cambia il rate senza salti: il tempo attuale diventa la nuova base.
func set_rate(rate: float, now_usec: int) -> void:
	_rebase(now_usec)
	_rate = maxf(0.01, rate)


func get_rate() -> float:
	return _rate


## Blocca il tempo (pausa). Il tempo resta quello raggiunto a now_usec.
func freeze(now_usec: int) -> void:
	if _frozen:
		return
	_rebase(now_usec)
	_frozen = true


## Riprende dopo freeze(): il tempo riparte da dove si era fermato.
func unfreeze(now_usec: int) -> void:
	if not _frozen:
		return
	_frozen = false
	_base_usec = now_usec
	_last_audio_ms = -INF  # dopo la pausa la posizione audio può essere un po' indietro


func is_frozen() -> bool:
	return _frozen


## Tempo previsto (senza guardiano d'uscita) a now_usec.
func predicted_at(now_usec: int) -> float:
	if _frozen:
		return _base_ms
	return _base_ms + float(now_usec - _base_usec) / 1000.0 * _rate


## Tempo da mostrare/usare a now_usec: monotonico (mai minore del precedente).
func time_at(now_usec: int) -> float:
	var t: float = predicted_at(now_usec)
	if t < _last_out_ms:
		return _last_out_ms
	_last_out_ms = t
	return t


## Nuovo campione della posizione audio (già compensato con latenze, in ms mappa).
## Restituisce false se il campione è stato scartato (più vecchio del precedente).
func feed_audio(audio_ms: float, now_usec: int) -> bool:
	if _frozen:
		return false
	if audio_ms < _last_audio_ms:
		return false  # campione vecchio: vince l'avanzamento interpolato
	_last_audio_ms = audio_ms
	var predicted: float = predicted_at(now_usec)
	var diff: float = audio_ms - predicted
	var corrected: float
	if absf(diff) > snap_threshold_ms * _rate:
		corrected = audio_ms
		if diff < -500.0 * _rate:
			_last_out_ms = -INF  # salto enorme all'indietro (seek esterno): niente blocco
	elif diff > 0.0:
		corrected = predicted + diff * correction_forward
	else:
		corrected = predicted + diff * correction_backward
	_base_ms = corrected
	_base_usec = now_usec
	return true


func _rebase(now_usec: int) -> void:
	_base_ms = predicted_at(now_usec)
	_base_usec = now_usec
