## Punteggio Tamburo.
##
## CLASSIC = ScoreV1 (senza tetto). Fonti: ppy/osu osu.Game.Rulesets.Taiko/Difficulty/TaikoLegacyScoreSimulator.cs,
## osu.Game/Rulesets/Objects/Legacy/LegacyRulesetExtensions.CalculateDifficultyPeppyStars, osu-wiki ScoreV1/osu!taiko.
##   Colpo: valore = 300 (OTTIMO) o 150 (BUONO)
##          + bonus combo = (int)(valore/35) × 2 × (stelle+1) × min(combo_precedente, 100) / 10 (intero, a scaglioni di 10)
##            (con 300 e stelle=4: +80 ogni 10 combo, fino a +800 a 100 combo; la mod moltiplica il bonus)
##          × 1,2 in Kiai (troncato) × 2 se nota grande colpita con due mani (HitEvent.is_strong).
##   stelle = round((HP + OD + 2 + clamp(oggetti/durata_s × 8, 0, 16)) / 38 × 5)   ("difficulty peppy stars")
##   Tick del rullo: 300 (× 1,2 in Kiai, troncato); rullo grande: +1/5 poi ×2 (720).
##   Colpo di girandola: 300 fissi. Girandola completata: (300 + bonus combo) × Kiai × 2.
##   Accuracy = (OTTIMO + 0,5 × BUONO) / N.
##
## MODERN = punteggio standardizzato lazer (ppy/osu TaikoScoreProcessor.cs):
##   totale = 250.000 × comboProgress + 750.000 × acc^3,6 × accuracyProgress + bonus
##   combo: base (OTTIMO 300, BUONO 150) × clamp(log4(combo), 0.5, log4(400));
##   bonus: nota grande a due mani 50×7 = 350, tick di rullo 10 (+50×3 se rullo grande),
##   girandola completata 50 (i singoli colpi di girandola non danno bonus).
##
## Gradi (docs/SPEC.md): SS = 100%; S > 95% con almeno 90% di OTTIMO; A > 90% con almeno 80%;
## B > 80% con almeno 70%; C con più del 60% di OTTIMO; altrimenti D.
## (L'osu-wiki usa una tabella simile basata solo sulla % di OTTIMO e sui MISS.)
class_name TaikoScoreProcessor
extends ScoreProcessor

const KIAI_MULTIPLIER := 1.2

## "Stelle" classiche della mappa (usate solo dal bonus combo ScoreV1).
var difficulty_stars: int = 0

var _v1_total: int = 0
var _combo_portion: float = 0.0
var _max_combo_portion: float = 1.0
var _base_score: float = 0.0
var _accuracy_judged: int = 0
var _bonus: float = 0.0


func setup(b: BeatmapData, s: PlaySettings, judgeable: int) -> void:
	super.setup(b, s, judgeable)
	difficulty_stars = compute_difficulty_stars(b)
	_v1_total = 0
	_combo_portion = 0.0
	_base_score = 0.0
	_accuracy_judged = 0
	_bonus = 0.0
	_max_combo_portion = 0.0
	for i in range(1, judgeable + 1):
		_max_combo_portion += 300.0 * ScoreProcessor.lazer_combo_factor(i)


## Stelle classiche: round((HP + OD + CS(=2) + rapporto oggetti/durata) / 38 × 5).
## durata = (inizio ultimo oggetto - inizio primo - pause) / 1000 (intero).
static func compute_difficulty_stars(b: BeatmapData) -> int:
	var objects: Array[HitObjectData] = b.hit_objects
	if objects.is_empty():
		return 0
	var break_ms: int = 0
	for br in b.breaks:
		break_ms += br.y - br.x
	var drain_s: int = (objects[-1].time_ms - objects[0].time_ms - break_ms) / 1000
	var ratio: float = 16.0
	if drain_s != 0:
		ratio = clampf(float(objects.size()) / drain_s * 8.0, 0.0, 16.0)
	return roundi((b.hp_drain + b.overall_difficulty + 2.0 + ratio) / 38.0 * 5.0)


func _accumulate(e: HitEvent) -> void:
	if e.object_index < 0 or e.object_index >= beatmap.hit_objects.size():
		return
	var o: HitObjectData = beatmap.hit_objects[e.object_index]
	match o.kind:
		HitObjectData.Kind.TAIKO_HIT:
			if not Judgement.is_basic(e.judgement):
				return
			_accuracy_judged += 1
			if e.judgement == Judgement.Type.MISS:
				return
			var value: int = 300 if e.judgement == Judgement.Type.GREAT else 150
			# ScoreV1: la combo che conta è quella PRIMA di questo colpo
			var add: int = value + _combo_bonus(value, combo - 1)
			if beatmap.is_kiai_at(o.time_ms):
				add = int(add * KIAI_MULTIPLIER)
			if e.is_strong:
				add *= 2
			_v1_total += add
			# lazer
			_base_score += value
			_combo_portion += value * ScoreProcessor.lazer_combo_factor(combo)
			if e.is_strong:
				_bonus += 50.0 * 7.0
		HitObjectData.Kind.DRUMROLL:
			if e.judgement != Judgement.Type.TICK_HIT:
				return
			var tick: int = 300
			if beatmap.is_kiai_at(o.time_ms):
				tick = int(tick * KIAI_MULTIPLIER)
			if o.is_big:
				tick += tick / 5
				tick *= 2
			_v1_total += tick
			_bonus += 10.0 + (50.0 * 3.0 if o.is_big else 0.0)
		HitObjectData.Kind.SWELL:
			if e.judgement != Judgement.Type.TICK_HIT:
				return
			if not e.is_tail:
				_v1_total += 300
				return
			var fin: int = 300 + _combo_bonus(300, combo)
			if beatmap.is_kiai_at(o.end_time_ms):
				fin = int(fin * KIAI_MULTIPLIER)
			_v1_total += fin * 2
			_bonus += 50.0


## Bonus combo ScoreV1 (intero): (valore/35)×2×(stelle+1) × scaglione di 10 (max 10), × mod.
func _combo_bonus(value: int, combo_before: int) -> int:
	var per_step: int = (value / 35) * 2 * (difficulty_stars + 1)
	per_step = int(per_step * ModSystem.score_multiplier(beatmap.mode, settings))
	return per_step * (mini(100, maxi(0, combo_before)) / 10)


func _update_score() -> void:
	if is_classic():
		score = _v1_total
		bonus_score = 0
		return
	var acc: float = accuracy()
	# Senza colpi normali ancora giudicati (solo tick di rulli o girandole) la combo non vale
	# nulla: con 1,0 una mappa di soli rulli darebbe 250.000 punti senza input.
	var combo_progress: float = _combo_portion / _max_combo_portion if _max_combo_portion > 0.0 else 0.0
	var acc_progress: float = float(_accuracy_judged) / maxi(1, total_judgements)
	var mult: float = ModSystem.score_multiplier(beatmap.mode, settings)
	var raw: float = 250000.0 * combo_progress + 750000.0 * pow(acc, 3.6) * acc_progress + _bonus
	score = roundi(roundf(raw) * mult)
	bonus_score = roundi(_bonus * mult)


func accuracy() -> float:
	var n: int = judged_count()
	if n == 0:
		return 1.0
	return (count(Judgement.Type.GREAT) + 0.5 * count(Judgement.Type.OK)) / float(n)


func grade() -> String:
	var n: int = judged_count()
	if n == 0:
		return "SS"
	var a: float = accuracy()
	var great_ratio: float = count(Judgement.Type.GREAT) / float(n)
	if a >= 1.0: return "SS"
	if a > 0.95 and great_ratio >= 0.9: return "S"
	if a > 0.90 and great_ratio >= 0.8: return "A"
	if a > 0.80 and great_ratio >= 0.7: return "B"
	if great_ratio > 0.6: return "C"
	return "D"
