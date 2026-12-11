## Punteggio 4K.
##
## CLASSIC = ScoreV1 (massimo 1.000.000). Fonte: osu-wiki Gameplay/Score/ScoreV1/osu!mania.
##   Per ogni nota (le note lunghe contano una volta sola):
##     valore_nota = 1.000.000 × moltiplicatore_mod × 0,5 / note_totali
##     Base  = valore_nota × HitValue / 320
##     Bonus = clamp(Bonus + HitBonus - HitPunishment, 0, 100)   (parte da 100, MISS lo azzera)
##     BonusScore = valore_nota × HitBonusValue × sqrt(Bonus) / 320
##   Tabella (HitValue, HitBonusValue, HitBonus, HitPunishment):
##     MAX 320/32/+2/0   300 300/32/+1/0   200 200/16/0/8   100 100/8/0/24   50 50/4/0/44   MISS 0/0/-/∞
##   Il "ModDivider" storico oggi vale sempre 1 (osu-wiki), quindi non c'è.
##   Accuracy = (300·(MAX+300) + 200·N200 + 100·N100 + 50·N50) / (300·N).
##
## MODERN = punteggio standardizzato lazer. Fonte: ppy/osu osu.Game.Rulesets.Mania/Scoring/ManiaScoreProcessor.cs:
##   totale = 150.000 × comboProgress + 850.000 × acc^(2 + 2·acc) × accuracyProgress
##   combo: ogni giudizio vale base × clamp(log4(combo), 0.5, log4(400)), con base MAX = 300;
##   accuracy con pesi MAX 305, 300, 200, 100, 50 (diviso 305 per giudizio).
##   NOTA: la specifica citava la formula generica di lazer (500.000×acc×combo + 500.000×acc^5×acc_progress,
##   ScoreProcessor.ComputeTotalScore): il 4K di lazer la sostituisce con quella sopra. La scelta è in
##   USE_MANIA_SPECIFIC_FORMULA (true = come il sorgente attuale di ppy/osu).
class_name ManiaScoreProcessor
extends ScoreProcessor

const USE_MANIA_SPECIFIC_FORMULA := true
const MAX_SCORE := 1_000_000.0

## ScoreV1: [HitValue, HitBonusValue, HitBonus, HitPunishment] per giudizio.
const V1_TABLE: Dictionary = {
	Judgement.Type.PERFECT: [320, 32, 2, 0],
	Judgement.Type.GREAT: [300, 32, 1, 0],
	Judgement.Type.GOOD: [200, 16, 0, 8],
	Judgement.Type.OK: [100, 8, 0, 24],
	Judgement.Type.MEH: [50, 4, 0, 44],
	Judgement.Type.MISS: [0, 0, 0, 1000000],
}

# --- CLASSIC
var _v1_bonus: float = 100.0
var _v1_total: float = 0.0
# --- MODERN
var _combo_portion: float = 0.0
var _max_combo_portion: float = 1.0
var _base_score: float = 0.0
var _max_base_score: float = 0.0
var _accuracy_judged: int = 0


func setup(b: BeatmapData, s: PlaySettings, judgeable: int) -> void:
	super.setup(b, s, judgeable)
	_v1_bonus = 100.0
	_v1_total = 0.0
	_combo_portion = 0.0
	_base_score = 0.0
	_max_base_score = 0.0
	_accuracy_judged = 0
	# massimo della parte combo: tutti MAX in fila (stesso ordine di somma della partita)
	_max_combo_portion = 0.0
	for i in range(1, judgeable + 1):
		_max_combo_portion += 300.0 * ScoreProcessor.lazer_combo_factor(i)


## Nel 4K anche il "rilascio durante il corpo" (TICK_MISS) rompe la combo.
func _combo_effect(e: HitEvent) -> int:
	if e.judgement == Judgement.Type.TICK_MISS:
		return -1
	return super._combo_effect(e)


func _accumulate(e: HitEvent) -> void:
	if not Judgement.is_basic(e.judgement):
		return
	var j: Judgement.Type = e.judgement
	# CLASSIC (ScoreV1)
	var row: Array = V1_TABLE[j]
	var note_value: float = MAX_SCORE * _mod_multiplier() * 0.5 / maxi(1, total_judgements)
	_v1_bonus = clampf(_v1_bonus + row[2] - row[3], 0.0, 100.0)
	_v1_total += note_value * row[0] / 320.0 + note_value * row[1] * sqrt(_v1_bonus) / 320.0
	# MODERN (lazer)
	_base_score += _modern_weight(j)
	_max_base_score += 305.0
	_accuracy_judged += 1
	if j != Judgement.Type.MISS:
		var combo_base: float = 300.0 if j == Judgement.Type.PERFECT else _modern_weight(j)
		_combo_portion += combo_base * ScoreProcessor.lazer_combo_factor(combo)


func _update_score() -> void:
	if is_classic():
		score = roundi(_v1_total)
		return
	var acc: float = _base_score / _max_base_score if _max_base_score > 0.0 else 1.0
	var combo_progress: float = _combo_portion / _max_combo_portion if _max_combo_portion > 0.0 else 1.0
	var acc_progress: float = float(_accuracy_judged) / maxi(1, total_judgements)
	var raw: float
	if USE_MANIA_SPECIFIC_FORMULA:
		raw = 150000.0 * combo_progress + 850000.0 * pow(acc, 2.0 + 2.0 * acc) * acc_progress
	else:
		raw = 500000.0 * acc * combo_progress + 500000.0 * pow(acc, 5.0) * acc_progress
	score = roundi(roundf(raw) * _mod_multiplier())


func accuracy() -> float:
	var n: int = judged_count()
	if n == 0:
		return 1.0
	var classic: bool = is_classic()
	var top: int = 300 if classic else 305
	var sum: float = 0.0
	for j in counts:
		if Judgement.is_basic(j):
			var w: float = 300.0 if (classic and j == Judgement.Type.PERFECT) else _modern_weight(j)
			sum += counts[j] * w
	return sum / float(top * n)


## MODERN: SS anche con accuracy < 100% se tutti i giudizi sono MAX o 300 (ppy/osu RankFromScore).
func grade() -> String:
	var g: String = super.grade()
	if not is_classic() and judged_count() > 0 and (g == "S" or g == "SS"):
		var imperfect: int = count(Judgement.Type.GOOD) + count(Judgement.Type.OK) + count(Judgement.Type.MEH) + count(Judgement.Type.MISS)
		if imperfect == 0:
			return "SS"
	return g


func _mod_multiplier() -> float:
	return ModSystem.score_multiplier(beatmap.mode, settings)


static func _modern_weight(j: int) -> float:
	match j:
		Judgement.Type.PERFECT: return 305.0
		Judgement.Type.GREAT: return 300.0
		Judgement.Type.GOOD: return 200.0
		Judgement.Type.OK: return 100.0
		Judgement.Type.MEH: return 50.0
	return 0.0
