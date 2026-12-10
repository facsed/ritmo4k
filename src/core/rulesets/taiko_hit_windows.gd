## Finestre Tamburo (stile classico, inclusione "<", -0,5 ms):
## GREAT = 50-3·OD; OK = 120-8·OD (OD<=5) / 110-6·OD (OD>=5); MISS = 135-8·OD / 120-5·OD.
## EASY dimezza l'OD, HARD lo moltiplica ×1,4 (max 10). Il rate scala nel tempo della mappa.
## Proprietario: Agent A (verificare contro ppy/osu TaikoHitWindows).
class_name TaikoHitWindows
extends HitWindows


static func make(od: float, s: PlaySettings) -> TaikoHitWindows:
	var w := TaikoHitWindows.new()
	w.inclusive = false
	w.order = [Judgement.Type.GREAT, Judgement.Type.OK]
	if s != null and s.has_mod(ModId.Id.EASY):
		od *= 0.5
	elif s != null and s.has_mod(ModId.Id.HARD):
		od = minf(10.0, od * 1.4)
	var great: float = 50.0 - 3.0 * od
	var ok: float = (120.0 - 8.0 * od) if od <= 5.0 else (110.0 - 6.0 * od)
	var miss: float = (135.0 - 8.0 * od) if od <= 5.0 else (120.0 - 5.0 * od)
	var rate: float = ModSystem.effective_rate(s) if s != null else 1.0
	w.windows[Judgement.Type.GREAT] = (floorf(great) + 0.5) * rate
	w.windows[Judgement.Type.OK] = (floorf(ok) + 0.5) * rate
	w.windows[Judgement.Type.MISS] = (floorf(miss) + 0.5) * rate
	return w
