## Finestre Tamburo.
##
## Verificate su ppy/osu (osu.Game.Rulesets.Taiko/Scoring/TaikoHitWindows.cs) e osu-wiki
## (Gameplay/Judgement/osu!taiko):
##   OTTIMO (GREAT) = DifficultyRange(OD, 50, 35, 20)  -> 50-3·OD
##   BUONO  (OK)    = DifficultyRange(OD, 120, 80, 50) -> 120-8·OD (OD<=5) / 110-6·OD (OD>=5)
##   MISS           = DifficultyRange(OD, 135, 95, 70) -> 135-8·OD (OD<=5) / 120-5·OD (OD>=5)
## Arrotondamento: floor(x) - 0,5 con "<=", cioè "errore arrotondato < finestra troncata".
## Nel client classico la sola finestra MISS usa "<=" (osu-wiki): in CLASSIC vale floor(x) + 0,5.
## FACILE: OD × 0,5. DURO: OD × 1,4 (massimo 10) (ppy/osu ModEasy/ModHardRock.ADJUST_RATIO).
## Rate: NON scala le finestre nel tempo della mappa, quindi in tempo reale con VELOCE (1,5×)
## diventano ×2/3 e con LENTO (0,75×) ×4/3, come da specifica.
## Una nota non colpita è persa dopo la finestra BUONO (HitWindows.CanBeHit).
class_name TaikoHitWindows
extends HitWindows

const EASY_OD_RATIO := 0.5
const HARD_OD_RATIO := 1.4

## OD effettivo dopo le mod (serve anche alle girandole).
var effective_od: float = 5.0


static func make(od: float, s: PlaySettings) -> TaikoHitWindows:
	var w := TaikoHitWindows.new()
	w.inclusive = true
	w.order = [Judgement.Type.GREAT, Judgement.Type.OK]
	od = adjusted_od(od, s)
	w.effective_od = od
	var classic: bool = s != null and s.scoring_mode == PlaySettings.ScoringMode.CLASSIC
	w.windows[Judgement.Type.GREAT] = floorf(HitWindows.difficulty_range(od, 50.0, 35.0, 20.0) + 1e-9) - 0.5
	w.windows[Judgement.Type.OK] = floorf(HitWindows.difficulty_range(od, 120.0, 80.0, 50.0) + 1e-9) - 0.5
	var miss: float = floorf(HitWindows.difficulty_range(od, 135.0, 95.0, 70.0) + 1e-9)
	w.windows[Judgement.Type.MISS] = miss + 0.5 if classic else miss - 0.5
	w.late_limit_ms = w.window(Judgement.Type.OK)
	return w


## OD dopo FACILE / DURO.
static func adjusted_od(od: float, s: PlaySettings) -> float:
	od = clampf(od, 0.0, 10.0)
	if s != null and s.has_mod(ModId.Id.EASY):
		od *= EASY_OD_RATIO
	elif s != null and s.has_mod(ModId.Id.HARD):
		od = minf(10.0, od * HARD_OD_RATIO)
	return od
