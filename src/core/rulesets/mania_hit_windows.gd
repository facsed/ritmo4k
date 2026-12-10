## Finestre 4K (stile classico): MAX ±16, 300 = 64-3·OD, 200 = 97-3·OD, 100 = 127-3·OD,
## 50 = 151-3·OD, MISS = 188-3·OD; +0,5 ms con inclusione "<=" (arrotondamento classico).
## EASY ×7/5, HARD ×5/7 (MAX incluso). Il rate scala tutte le finestre (precisione reale costante).
## Proprietario: Agent A (verificare contro ppy/osu ManiaHitWindows / docs/SPEC.md).
class_name ManiaHitWindows
extends HitWindows


static func make(od: float, s: PlaySettings) -> ManiaHitWindows:
	var w := ManiaHitWindows.new()
	w.inclusive = true
	w.order = [Judgement.Type.PERFECT, Judgement.Type.GREAT, Judgement.Type.GOOD, Judgement.Type.OK, Judgement.Type.MEH]
	var base: Dictionary = {
		Judgement.Type.PERFECT: 16.0,
		Judgement.Type.GREAT: 64.0 - 3.0 * od,
		Judgement.Type.GOOD: 97.0 - 3.0 * od,
		Judgement.Type.OK: 127.0 - 3.0 * od,
		Judgement.Type.MEH: 151.0 - 3.0 * od,
		Judgement.Type.MISS: 188.0 - 3.0 * od,
	}
	var mult: float = 1.0
	if s != null and s.has_mod(ModId.Id.EASY):
		mult = 7.0 / 5.0
	elif s != null and s.has_mod(ModId.Id.HARD):
		mult = 5.0 / 7.0
	var rate: float = ModSystem.effective_rate(s) if s != null else 1.0
	for j in base:
		# floor(x * mult) + 0.5 come nel client classico, poi scala nel tempo della mappa
		w.windows[j] = (floorf(base[j] * mult) + 0.5) * rate
	return w
