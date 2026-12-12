## Finestre 4K.
##
## Valori verificati su ppy/osu (osu.Game.Rulesets.Mania/Scoring/ManiaHitWindows.cs) e osu-wiki
## (Gameplay/Judgement/osu!mania):
##   CLASSIC (client classico / mod Classic, mappe 4K native):
##     MAX ±16, 300 = 64-3·OD, 200 = 97-3·OD, 100 = 127-3·OD, 50 = 151-3·OD, MISS = 188-3·OD
##     (scritte nel sorgente come 34/67/97/121/158 + 3·(10-OD); qui OD limitato a 0..15, v0.7).
##   MODERN (lazer): uguali tranne il MAX, che si stringe con l'OD:
##     MAX = DifficultyRange(OD, 22.4, 19.4, 13.9) -> 22,4-0,6·OD (OD<=5) / 24,9-1,1·OD (OD>=5).
##   Ogni finestra = floor(base × moltiplicatore) + 0,5, inclusione "<=".
##   Moltiplicatore = rate / difficoltà: FACILE difficoltà 1/1,4 (finestre ×7/5), DURO 1,4 (×5/7).
##   Il rate moltiplica le finestre nel tempo della mappa: in tempo reale restano uguali
##   ("in mania hit windows are designed to be independent of track playback rate").
##   MISS in ritardo: CLASSIC dopo la finestra 100 ("late MEH hits are impossible", osu-wiki),
##   MODERN dopo la finestra 50 (HitWindows.CanBeHit usa il giudizio più basso riuscito).
class_name ManiaHitWindows
extends HitWindows

## Moltiplicatore di difficoltà delle mod FACILE/DURO (ppy/osu ManiaModHardRock/Easy.HIT_WINDOW_DIFFICULTY_MULTIPLIER).
const HARD_DIFFICULTY_MULTIPLIER := 1.4
## Note lunghe: le finestre di rilascio della coda (MODERN) sono 1,5 volte più larghe
## (ppy/osu TailNote.RELEASE_WINDOW_LENIENCE).
const RELEASE_WINDOW_LENIENCE := 1.5

## True se costruite in modalità CLASSIC.
var classic: bool = false


static func make(od: float, s: PlaySettings) -> ManiaHitWindows:
	var w := ManiaHitWindows.new()
	w.inclusive = true
	w.order = [Judgement.Type.PERFECT, Judgement.Type.GREAT, Judgement.Type.GOOD, Judgement.Type.OK, Judgement.Type.MEH]
	w.classic = s != null and s.scoring_mode == PlaySettings.ScoringMode.CLASSIC
	# Fino a 15 (non 10): l'OD scelto a mano può superare quello delle mappe. A OD 15 la finestra
	# più stretta (MAX moderna) vale ancora 8,4 ms di base, quindi nessuna finestra diventa ≤ 0.
	od = clampf(od, 0.0, DifficultyResolver.OD_MAX_MANIA)
	var base: Dictionary = {
		Judgement.Type.PERFECT: 16.0 if w.classic else HitWindows.difficulty_range(od, 22.4, 19.4, 13.9),
		Judgement.Type.GREAT: 64.0 - 3.0 * od,
		Judgement.Type.GOOD: 97.0 - 3.0 * od,
		Judgement.Type.OK: 127.0 - 3.0 * od,
		Judgement.Type.MEH: 151.0 - 3.0 * od,
		Judgement.Type.MISS: 188.0 - 3.0 * od,
	}
	var difficulty: float = 1.0
	if s != null and s.has_mod(ModId.Id.EASY):
		difficulty = 1.0 / HARD_DIFFICULTY_MULTIPLIER
	elif s != null and s.has_mod(ModId.Id.HARD):
		difficulty = HARD_DIFFICULTY_MULTIPLIER
	var rate: float = ModSystem.effective_rate(s) if s != null else 1.0
	var total: float = rate / difficulty
	for j in base:
		# floor(base × moltiplicatore) + 0,5: stessa formula del client (il +0,5 riproduce
		# il confronto "errore arrotondato <= finestra troncata").
		# Il piccolo epsilon evita che 64 × 1.0 diventi 63.9999 per errori di virgola mobile.
		w.windows[j] = floorf(base[j] * total + 1e-9) + 0.5
	w.late_limit_ms = w.window(Judgement.Type.OK) if w.classic else w.window(Judgement.Type.MEH)
	return w


## Finestra per il rilascio della coda in MODERN (×1,5).
func release_window(j: Judgement.Type) -> float:
	return window(j) * RELEASE_WINDOW_LENIENCE
