## Punteggio 4K. Versione base dell'Orchestrator:
## accuracy CLASSIC = (300·(MAX+300) + 200·N200 + 100·N100 + 50·N50) / (300·N)
## accuracy MODERN = (305·MAX + 300·N300 + 200·N200 + 100·N100 + 50·N50) / (305·N)
## punteggio = 1.000.000 × moltiplicatore mod × somma pesi / massimo possibile (semplificato).
## Agent A implementa le formule complete (ScoreV1 Base+Bonus con accumulatore 0..100,
## ScoreV2/lazer standardizzato) verificando le costanti su ppy/osu (docs/SPEC.md).
class_name ManiaScoreProcessor
extends ScoreProcessor


func _weight(j: int, modern: bool) -> int:
	match j:
		Judgement.Type.PERFECT: return 305 if modern else 300
		Judgement.Type.GREAT: return 300
		Judgement.Type.GOOD: return 200
		Judgement.Type.OK: return 100
		Judgement.Type.MEH: return 50
	return 0


func accuracy() -> float:
	var n: int = judged_count()
	if n == 0:
		return 1.0
	var modern: bool = settings.scoring_mode == PlaySettings.ScoringMode.MODERN
	var top: int = 305 if modern else 300
	var sum: int = 0
	for j in counts:
		if Judgement.is_basic(j):
			sum += counts[j] * _weight(j, modern)
	return float(sum) / float(top * n)


func _update_score() -> void:
	var modern: bool = settings.scoring_mode == PlaySettings.ScoringMode.MODERN
	var top: int = 305 if modern else 300
	var sum: int = 0
	for j in counts:
		if Judgement.is_basic(j):
			sum += counts[j] * _weight(j, modern)
	var mult: float = ModSystem.score_multiplier(beatmap.mode, settings)
	score = roundi(1_000_000.0 * mult * sum / float(maxi(1, top * total_judgements)))
