## Stato dei caricamenti audio di MusicService, separato dal motore (v0.7, logica pura).
##
## Il bug della v0.6: "stessa canzone?" si chiedeva al brano RICHIESTO, anche se il suo audio
## era ancora in caricamento; un secondo clic su un'altra difficoltà della stessa canzone
## scartava il caricamento in corso e restava a suonare il brano vecchio per sempre.
## Qui ci sono due stati distinti:
## - playing_path: l'audio che è DAVVERO sul deck attivo;
## - requested_path + generation: l'ultimo audio chiesto e il "biglietto" del suo caricamento.
## Un caricamento finito vale solo se il suo biglietto è ancora l'ultimo emesso: quelli superati
## si buttano (ma il loro task va comunque raccolto dal servizio, vedi WorkerThreadPool).
class_name MusicLoadState
extends RefCounted

## Cosa deve fare il servizio dopo una richiesta.
enum Action {
	NOTHING,        ## audio già sul deck (o percorso vuoto): solo metadati / posizione
	KEEP_PENDING,   ## lo stesso audio è già in caricamento: si aggiornano solo i metadati
	LOAD,           ## avvia un caricamento con il biglietto `generation`
}

var playing_path: String = ""
var requested_path: String = ""
var generation: int = 0
## true mentre il caricamento di requested_path (biglietto `generation`) è in volo.
var pending: bool = false


## Chiave di confronto: i percorsi restano quelli originali per aprire i file (Android distingue
## le maiuscole), ma il confronto ignora maiuscole e separatori.
static func key(path: String) -> String:
	return path.replace("\\", "/").to_lower()


func request(path: String) -> Action:
	if path == "":
		return Action.NOTHING
	if playing_path != "" and key(path) == key(playing_path):
		# Torna all'audio che suona: un caricamento di un altro brano ancora in volo non vale più.
		if pending:
			generation += 1
			pending = false
		requested_path = playing_path
		return Action.NOTHING
	if pending and key(path) == key(requested_path):
		return Action.KEEP_PENDING
	requested_path = path
	generation += 1
	pending = true
	return Action.LOAD


## Un caricamento è finito: true se va messo sul deck (e allora diventa l'audio che suona).
func complete(gen: int, ok: bool) -> bool:
	if gen != generation or not pending:
		return false
	pending = false
	if not ok:
		requested_path = playing_path
		return false
	playing_path = requested_path
	return true


## Il deck è stato svuotato (stop esplicito).
func clear() -> void:
	playing_path = ""
	requested_path = ""
	generation += 1
	pending = false
