## Una riga della lista virtualizzata: intestazione di un gruppo oppure una mappa.
## Le righe stanno in un array piatto (SongListLogic.flatten): la vista disegna solo
## quelle visibili, senza creare un nodo per riga.
class_name SongRow
extends RefCounted

enum Kind { HEADER, CHART }

var kind: Kind = Kind.CHART
var group: SongGroup = null
## Posizione del gruppo nell'elenco dei gruppi (comoda per aprire/chiudere).
var group_index: int = -1
## Solo per le righe CHART.
var info: BeatmapInfo = null
## Solo per le righe HEADER: il gruppo è aperto?
var expanded: bool = false


func is_header() -> bool:
	return kind == Kind.HEADER
