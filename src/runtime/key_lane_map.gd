## Tasti → corsie per la partita, senza autoload (si prova nei test unitari).
## Le Impostazioni salvano il tasto FISICO (posizione sulla tastiera): la ricerca deve
## provare prima quello, altrimenti con layout diversi (QWERTZ: Y e Z scambiate) un tasto
## legato a una corsia ne attiverebbe un'altra.
class_name KeyLaneMap
extends RefCounted


## Corsia del tasto, o -1: il codice fisico, o quello logico per gli eventi senza fisico.
static func lane_for(key_lanes: Dictionary, keycode: int, physical_keycode: int) -> int:
	# Il codice logico serve solo se manca il fisico: altrimenti un altro tasto fisico che
	# produce la stessa lettera attiverebbe (e rilascerebbe) la stessa corsia.
	if physical_keycode != KEY_NONE:
		return int(key_lanes.get(physical_keycode, -1))
	return int(key_lanes.get(keycode, -1))
