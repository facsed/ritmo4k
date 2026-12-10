## Una singola nota della mappa.
##
## Questo è il "contratto" deciso nella Fase 1: tutti gli altri moduli
## (renderer, judge, punteggio) vedono solo questi campi.
## Usiamo una classe e non un Dictionary: se scrivi nota.tempo_mss per
## sbaglio, l'editor ti avvisa subito invece di restituire null in silenzio.
class_name Nota
extends RefCounted

## Stati di gioco di una nota. Non arrivano dal file .osu:
## li cambia il Judge mentre si gioca.
enum Stato {
	IN_ATTESA,  ## non ancora giocata
	TENUTA,     ## nota lunga: la testa è stata colpita e il dito è ancora giù
	COLPITA,    ## giudicata (300/100/50), o nota lunga tenuta fino in fondo
	MANCATA,    ## MISS, oppure nota lunga rilasciata troppo presto
}

## Istante in cui va colpita, in millisecondi dall'inizio dell'audio.
var tempo_ms: int = 0
## Colonna da 0 a 3, da sinistra a destra.
var colonna: int = 0
## Istante di rilascio per le note lunghe, -1 per le note normali.
var fine_ms: int = -1

## Stato di gioco (vedi enum Stato sopra).
var stato: Stato = Stato.IN_ATTESA


func _init(p_tempo_ms: int = 0, p_colonna: int = 0, p_fine_ms: int = -1) -> void:
	tempo_ms = p_tempo_ms
	colonna = p_colonna
	fine_ms = p_fine_ms


## Vero se è una nota da tenere premuta.
func e_lunga() -> bool:
	return fine_ms >= 0


## Così print(nota) mostra qualcosa di leggibile.
func _to_string() -> String:
	if e_lunga():
		return "Nota(col %d, %d -> %d ms)" % [colonna, tempo_ms, fine_ms]
	return "Nota(col %d, %d ms)" % [colonna, tempo_ms]
