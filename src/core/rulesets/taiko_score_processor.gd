## Punteggio Tamburo. Versione base dell'Orchestrator (accuracy = (GREAT + 0,5·OK) / N).
## Agent A implementa ScoreV1 completo: valore per nota a scaglioni di 10 combo fino a 100,
## ×2 note grandi a due mani, ×0,5 OK, +20% Kiai, 300 fissi per tick e colpi di girandola,
## gradi SS/S/A/B con requisito di % GREAT (docs/SPEC.md).
class_name TaikoScoreProcessor
extends ScoreProcessor


func accuracy() -> float:
	var n: int = judged_count()
	if n == 0:
		return 1.0
	var great: int = int(counts.get(Judgement.Type.GREAT, 0))
	var ok: int = int(counts.get(Judgement.Type.OK, 0))
	return (great + 0.5 * ok) / float(n)


func _update_score() -> void:
	var great: int = int(counts.get(Judgement.Type.GREAT, 0))
	var ok: int = int(counts.get(Judgement.Type.OK, 0))
	var ticks: int = int(counts.get(Judgement.Type.TICK_HIT, 0))
	score = roundi((great * 300 + ok * 150 + ticks * 300) * ModSystem.score_multiplier(beatmap.mode, settings))
