## Un giudizio emesso dal ruleset. Lo consumano ScoreProcessor, HealthProcessor,
## HUD, HitErrorBar e PlayResult (grafico degli scarti).
## CONTRATTO CONGELATO (docs/CONTRATTI.md).
class_name HitEvent
extends RefCounted

## Indice dell'HitObjectData giudicato.
var object_index: int = -1
var judgement: Judgement.Type = Judgement.Type.NONE
## Scarto in ms (positivo = in ritardo, negativo = in anticipo), già diviso per il rate
## così è confrontabile tra rate diversi. NAN per MISS senza input e per i tick.
var offset_ms: float = NAN
## Tempo della canzone (ms, scala della mappa) in cui è stato emesso.
var time_ms: float = 0.0
## 4K: colonna. Tamburo: corsia/azione (vedi TaikoRuleset.Lane), -1 se non pertinente.
var lane: int = -1
## True se giudica la coda di una nota lunga (ScoreV2) o la fine di un oggetto lungo.
var is_tail: bool = false
## Tamburo: nota grande colpita con entrambe le mani (punteggio doppio).
var is_strong: bool = false


static func make(p_index: int, p_judgement: Judgement.Type, p_offset: float, p_time: float, p_lane: int = -1, p_tail: bool = false) -> HitEvent:
	var e := HitEvent.new()
	e.object_index = p_index
	e.judgement = p_judgement
	e.offset_ms = p_offset
	e.time_ms = p_time
	e.lane = p_lane
	e.is_tail = p_tail
	return e


func has_offset() -> bool:
	return not is_nan(offset_ms)


func to_dict() -> Dictionary:
	return {"i": object_index, "j": judgement, "o": offset_ms if has_offset() else null,
			"t": time_ms, "l": lane, "tail": is_tail, "s": is_strong}


static func from_dict(d: Dictionary) -> HitEvent:
	var e := HitEvent.make(int(d.get("i", -1)), int(d.get("j", -1)) as Judgement.Type,
			float(d["o"]) if d.get("o") != null else NAN, float(d.get("t", 0.0)), int(d.get("l", -1)), bool(d.get("tail", false)))
	e.is_strong = bool(d.get("s", false))
	return e


func _to_string() -> String:
	return "HitEvent(#%d %s %+.1fms t=%.0f lane=%d%s)" % [
		object_index, Judgement.label(judgement), offset_ms, time_ms, lane, " coda" if is_tail else ""]
