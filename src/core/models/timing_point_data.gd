## Un timing point del file .osu.
## Rosso (uninherited) = cambio di BPM. Verde (inherited) = cambio di velocità (SV).
## CONTRATTO CONGELATO (docs/CONTRATTI.md).
class_name TimingPointData
extends RefCounted

var time_ms: float = 0.0
## Rosso: ms per beat (> 0). Verde: valore negativo grezzo del file.
var beat_length: float = 500.0
var meter: int = 4
var uninherited: bool = true
## Kiai Time (bit 0 di effects).
var kiai: bool = false
## Moltiplicatore di velocità. Rosso: 1.0. Verde: -100 / beat_length (nessun clamp alto).
var sv: float = 1.0
var sample_set: int = 0
var volume: int = 100


func bpm() -> float:
	return 60000.0 / beat_length if uninherited and beat_length > 0.0 else 0.0


func _to_string() -> String:
	return "TimingPoint(t=%.0f %s bl=%.3f sv=%.3f kiai=%s)" % [
		time_ms, "rosso" if uninherited else "verde", beat_length, sv, kiai]
