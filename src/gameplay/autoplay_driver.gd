## Invia al ruleset gli input dell'automatico scaduti entro t, nell'ordine dei loro tempi.
## Tra due istanti diversi il ruleset viene aggiornato: così un frame lento non raggruppa colpi
## che il ruleset conta uno per aggiornamento (girandole del Tamburo). Gli input con lo stesso
## istante restano insieme (note grandi a due mani). Nessun autoload: si testa da solo.
extends RefCounted


## frames: [[tempo_ms, corsia, premuto], ...] ordinati. Restituisce l'indice del primo non inviato.
## on_input(lane, pressed) è facoltativo (feedback visivo e stato dei tasti della partita).
## before_input(tempo_ms) è chiamato prima di ogni input: la partita ci porta la salute a
## quell'istante, con le note tenute fino ad allora.
static func run(ruleset: Ruleset, frames: Array, from_index: int, t: float, on_input: Callable = Callable(),
		before_input: Callable = Callable()) -> int:
	var i: int = from_index
	var last: float = NAN
	while i < frames.size() and float(frames[i][0]) <= t:
		var f: Array = frames[i]
		i += 1
		var at: float = float(f[0])
		var lane: int = int(f[1])
		var pressed: bool = bool(f[2])
		if before_input.is_valid():
			before_input.call(at)
		if pressed and at != last:
			ruleset.update(at)
			last = at
		if pressed:
			ruleset.press(lane, at)
		else:
			ruleset.release(lane, at)
		if on_input.is_valid():
			on_input.call(lane, pressed)
	return i
