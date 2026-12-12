## v0.7: OD e HP scelti nel Song Select per la mappa selezionata (stato della sola sessione).
## Logica pura, così la regola "si azzerano al cambio di mappa" è testata senza la UI.
## -1 = usa il valore della mappa (come PlaySettings.od_override / hp_override).
class_name OdHpOverrides
extends RefCounted

var od_override: float = -1.0
var hp_override: float = -1.0
## Mappa a cui si riferiscono i valori ("" = nessuna ancora).
var map_path: String = ""


## Torna ai valori della mappa.
func reset() -> void:
	od_override = -1.0
	hp_override = -1.0


## Selezione di una mappa: se è un'altra, i valori si azzerano. Una modifica fatta su una mappa
## non deve finire in silenzio su quella successiva.
func select(path: String) -> void:
	if path != map_path:
		reset()
	map_path = path


## Prima selezione dopo che la schermata è stata ricreata (es. ritorno dai Risultati): se è la
## mappa appena giocata si riprendono i valori con cui si è giocato, altrimenti si azzerano.
## last_path / last: mappa e impostazioni dell'ultima partita avviata (possono mancare).
func restore(path: String, last_path: String, last: PlaySettings) -> void:
	map_path = path
	if last != null and path != "" and path == last_path:
		od_override = last.od_override
		hp_override = last.hp_override
	else:
		reset()


## Copia i valori nelle impostazioni della partita.
func copy_to(s: PlaySettings) -> void:
	if s == null:
		return
	s.od_override = od_override
	s.hp_override = hp_override


func has_any() -> bool:
	return od_override >= 0.0 or hp_override >= 0.0
