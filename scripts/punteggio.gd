## Conta punteggio, combo e accuracy a partire dai giudizi.
class_name Punteggio
extends RefCounted

## Conteggio per giudizio, indicizzato con Judge.Giudizio (300, 100, 50, MISS).
var conteggi: PackedInt32Array = [0, 0, 0, 0]
var combo: int = 0
var combo_massima: int = 0
## Per lo scarto medio (serve a misurare la latenza, Fase 4 e 6).
var _somma_scarti: float = 0.0
var _numero_scarti: int = 0

## Valore in "punti" di ogni giudizio, per l'accuracy.
const VALORI := [300, 100, 50, 0]


func registra(giudizio: Judge.Giudizio, scarto_ms: float) -> void:
	conteggi[giudizio] += 1
	if giudizio == Judge.Giudizio.MISS:
		combo = 0
	else:
		combo += 1
		combo_massima = maxi(combo_massima, combo)
		_somma_scarti += scarto_ms
		_numero_scarti += 1


func rompi_combo() -> void:
	combo = 0


func note_giudicate() -> int:
	return conteggi[0] + conteggi[1] + conteggi[2] + conteggi[3]


## Accuracy in percentuale: media pesata dei giudizi.
## Tutti 300 = 100%. Un MISS vale 0.
func accuracy() -> float:
	var n: int = note_giudicate()
	if n == 0:
		return 100.0
	var punti: int = 0
	for g in 4:
		punti += conteggi[g] * VALORI[g]
	return 100.0 * punti / (300.0 * n)


## Punteggio su 1.000.000, proporzionale all'accuracy sul totale delle note.
func punteggio(note_totali: int) -> int:
	if note_totali == 0:
		return 0
	var punti: int = 0
	for g in 4:
		punti += conteggi[g] * VALORI[g]
	return roundi(1_000_000.0 * punti / (300.0 * note_totali))


## Media degli scarti dei colpi (ms). Positivo = in media in ritardo.
func scarto_medio() -> float:
	if _numero_scarti == 0:
		return 0.0
	return _somma_scarti / _numero_scarti
