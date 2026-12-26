## Ultime operazioni lente sul thread del gioco, con il loro nome. Le mostra il contatore FPS nei
## dettagli: su un telefono senza cavo è l'unico modo di sapere che cosa ha bloccato lo schermo.
class_name SlowLog
extends RefCounted

const MIN_MS := 8.0
const KEEP := 4

## true mentre si gioca davvero (non in pausa né a partita finita); lo tiene aggiornato la partita.
static var playing: bool = false
## Cresce a ogni partita nuova.
static var play_id: int = 0

static var _names := PackedStringArray()
static var _ms := PackedFloat32Array()


## Segna un'operazione cominciata a began_usec (Time.get_ticks_usec); quelle brevi non restano.
static func add(what: String, began_usec: int) -> void:
	var ms: float = (Time.get_ticks_usec() - began_usec) / 1000.0
	if ms < MIN_MS:
		return
	_names.append(what)
	_ms.append(ms)
	if _names.size() > KEEP:
		_names.remove_at(0)
		_ms.remove_at(0)


static func begin_play() -> void:
	play_id += 1
	clear()


static func text() -> String:
	var parts := PackedStringArray()
	for i in _names.size():
		parts.append("%s %d" % [_names[i], roundi(_ms[i])])
	return "" if parts.is_empty() else "Lente (ms): " + " · ".join(parts)


static func clear() -> void:
	_names.clear()
	_ms.clear()
