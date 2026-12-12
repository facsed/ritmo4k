## Quando passare al brano successivo nell'hub (v0.7, logica pura). Molti mp3 finiscono con
## 3-5 s di silenzio: si parte con la dissolvenza un po' prima della fine. I brani corti (< 10 s)
## aspettano il segnale "finished" del player.
class_name MusicEndPolicy
extends RefCounted

const EARLY_MS := 1500.0
const MIN_LENGTH_MS := 10000.0


## true se, alla posizione pos_ms di un brano lungo length_ms, è ora della dissolvenza anticipata.
static func should_crossfade(pos_ms: float, length_ms: float) -> bool:
	if length_ms < MIN_LENGTH_MS:
		return false
	return pos_ms >= length_ms - EARLY_MS
