## Tasti → corsie per la partita, senza autoload (si prova nei test unitari).
## Le Impostazioni salvano il tasto FISICO (posizione sulla tastiera): la ricerca deve
## provare prima quello, altrimenti con layout diversi (QWERTZ: Y e Z scambiate) un tasto
## legato a una corsia ne attiverebbe un'altra.
class_name KeyLaneMap
extends RefCounted


## Corsia del tasto, o -1. Prima il codice fisico, poi quello logico (eventi senza fisico).
static func lane_for(key_lanes: Dictionary, keycode: int, physical_keycode: int) -> int:
	if physical_keycode != KEY_NONE and key_lanes.has(physical_keycode):
		return int(key_lanes[physical_keycode])
	return int(key_lanes.get(keycode, -1))
