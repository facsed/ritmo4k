## Un gruppo della lista brani: un pacchetto (Etterna/StepMania o set osu! con più brani),
## un set osu! normale (una canzone con più difficoltà) oppure la "lista piatta" (un unico
## gruppo senza intestazione). Lo costruisce SongListLogic; la vista lo legge soltanto.
class_name SongGroup
extends RefCounted

enum Kind {
	SET,   ## una canzone, più difficoltà: le righe mostrano solo [versione]
	PACK,  ## brani diversi: le righe mostrano titolo + [versione]
	FLAT,  ## lista piatta: nessuna intestazione, righe sempre visibili
}

## Chiave stabile del gruppo ("pack:<nome>", "set:<cartella>", "flat"): è quella che
## finisce nel dizionario dei gruppi aperti, quindi non deve cambiare tra un aggiornamento e l'altro.
var id: String = ""
var kind: Kind = Kind.SET
## Titolo dell'intestazione (nome del pacchetto ripulito, oppure titolo della canzone).
var title: String = ""
## Artista (solo per i SET; nei pacchetti resta vuoto).
var artist: String = ""
## Autore comune a tutte le mappe del gruppo; "" se sono di autori diversi ("vari").
var creator: String = ""
## Mappe del gruppo, già nell'ordine in cui vanno mostrate.
var infos: Array[BeatmapInfo] = []

# Statistiche del gruppo calcolate una volta sola (servono a intestazione e ordinamento).
var min_nps: float = 0.0
var max_nps: float = 0.0
var min_bpm: float = 0.0
var min_duration_ms: int = 0
## Ultima partita salvata tra le mappe del gruppo (secondi unix, 0 = mai giocato).
var last_played: int = 0


func has_header() -> bool:
	return kind != Kind.FLAT
