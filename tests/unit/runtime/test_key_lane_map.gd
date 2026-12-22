## Tasti della partita: il codice fisico salvato dalle Impostazioni vince su quello logico.
extends TestCase


## Codex: con un layout in cui il tasto fisico Y produce la lettera Z, e Y e Z legate a due
## corsie diverse, la pressione attivava la corsia di Z (codice logico letto per primo).
func test_tasto_fisico_prima_di_quello_logico() -> void:
	var lanes: Dictionary = {int(KEY_Y): 0, int(KEY_Z): 3}
	assert_eq(KeyLaneMap.lane_for(lanes, KEY_Z, KEY_Y), 0, "conta la posizione fisica")
	assert_eq(KeyLaneMap.lane_for(lanes, KEY_Y, KEY_NONE), 0, "senza fisico: codice logico")
	assert_eq(KeyLaneMap.lane_for(lanes, KEY_A, KEY_A), -1, "tasto non legato")
	assert_eq(KeyLaneMap.lane_for(lanes, KEY_Y, KEY_Z), 3, "il fisico Z resta sulla sua corsia")
	assert_eq(KeyLaneMap.lane_for(lanes, KEY_Z, KEY_Q), -1, "fisico non legato: niente corsia anche se la lettera lo è")
