## Salute (HP). Interfaccia CONGELATA.
##
## 4K (ppy/osu osu.Game.Rulesets.Mania/Scoring/ManiaHealthProcessor.cs + LegacyDrainingHealthProcessor.cs):
##   niente drain passivo: solo i giudizi muovono la barra (si evita anche il "drain lento" dell'issue #25648).
##   Con DR = HPDrainRate:
##     MAX   +(0,0055 - DR×0,0005) × M      300 +(0,005 - DR×0,0005) × M      200 +(0,004 - DR×0,0004) × M
##     100   0                               50  -(DR+1) × 0,0016
##     MISS  -(DR+1) × 0,0075  (testa o coda di una nota lunga in MODERN: -(DR+1) × 0,00375)
##   M ("HpMultiplierNormal") si calcola una volta con la stessa simulazione iterativa del client
##   (vedi _compute_hp_multiplier_normal). Si parte da 1, a 0 si fallisce (salvo IMMORTALE).
##   Note lunghe tenute: lenta rigenerazione richiesta dalla specifica (non presente in lazer):
##   ogni nota tenuta ridà per secondo quanto un MAX (HOLD_REGEN_PER_SECOND × aumento MAX).
## Tamburo, "Norma" (ppy/osu TaikoHealthProcessor.cs, TaikoJudgement.cs, TaikoSwellJudgement.cs):
##   parte da 0, niente drain, si passa con >= 50% alla fine.
##   colpo riuscito: valore × 1 / (3 × colpi_totali × DifficultyRange(DR, 0.5, 0.75, 0.98))
##     con valore OTTIMO 3,0 e BUONO 1,1 (quindi OTTIMO >> BUONO);
##   MISS: -1,0 × DifficultyRange(DR, 0.0018, 0.0075, 0.0120); girandola non completata: -0,65 × stesso fattore;
##   tick di rullo e colpi di girandola: 0 (TaikoDrumRollTickJudgement: HealthIncreaseFor = 0).
##   Se la mappa non ha colpi che danno salute la barra va a 1.
## Mod: MORTE IMPROVVISA (fallisce al primo MISS / combo rotta), PERFEZIONE (fallisce al primo giudizio
## non massimo: 4K MODERN solo MAX, 4K CLASSIC MAX o 300, Tamburo solo OTTIMO), IMMORTALE (non fallisce mai).
class_name HealthProcessor
extends RefCounted

signal failed_now

## Rigenerazione delle note lunghe tenute, in "aumenti di un MAX" al secondo per nota.
const HOLD_REGEN_PER_SECOND := 1.0
## Norma del Tamburo.
const TAIKO_PASS_HP := 0.5

var beatmap: BeatmapData
var settings: PlaySettings
## 0..1
var hp: float = 1.0
var failed: bool = false
var _is_taiko: bool = false
var _last_time: float = NAN
var _classic: bool = false
## 4K: moltiplicatore degli aumenti (HpMultiplierNormal).
var hp_multiplier_normal: float = 1.0
## Tamburo: moltiplicatori per colpi riusciti e per i MISS.
var _taiko_hit_multiplier: float = 0.0
var _taiko_miss_multiplier: float = 0.0
## Fallito per una mod (MORTE IMPROVVISA / PERFEZIONE): vale anche nel Tamburo.
var _mod_failed: bool = false


static func create(b: BeatmapData, s: PlaySettings, judgeable: int) -> HealthProcessor:
	var h := HealthProcessor.new()
	h.setup(b, s, judgeable)
	return h


func setup(b: BeatmapData, s: PlaySettings, _judgeable: int) -> void:
	beatmap = b
	settings = s if s != null else PlaySettings.new()
	_is_taiko = b.mode == BeatmapData.Mode.TAIKO
	_classic = settings.scoring_mode == PlaySettings.ScoringMode.CLASSIC
	failed = false
	_mod_failed = false
	_last_time = NAN
	var dr: float = b.hp_drain
	if _is_taiko:
		var hits: int = b.count_kind(HitObjectData.Kind.TAIKO_HIT)
		_taiko_hit_multiplier = 1.0 / (3.0 * maxi(1, hits) * HitWindows.difficulty_range(dr, 0.5, 0.75, 0.98))
		_taiko_miss_multiplier = HitWindows.difficulty_range(dr, 0.0018, 0.0075, 0.0120)
		# nessun oggetto che dà salute: barra piena per non rendere la mappa impossibile
		hp = 0.0 if hits > 0 else 1.0
	else:
		hp = 1.0
		hp_multiplier_normal = _compute_hp_multiplier_normal()


## Variazione di salute per un evento (senza applicarla). Utile anche ai test.
func health_delta(e: HitEvent) -> float:
	var dr: float = beatmap.hp_drain
	var o: HitObjectData = null
	if e.object_index >= 0 and e.object_index < beatmap.hit_objects.size():
		o = beatmap.hit_objects[e.object_index]
	if _is_taiko:
		if o == null:
			return 0.0
		if o.kind == HitObjectData.Kind.TAIKO_HIT:
			match e.judgement:
				Judgement.Type.GREAT: return 3.0 * _taiko_hit_multiplier
				Judgement.Type.OK: return 1.1 * _taiko_hit_multiplier
				Judgement.Type.MISS: return -1.0 * _taiko_miss_multiplier
		elif o.kind == HitObjectData.Kind.SWELL and e.is_tail and e.judgement == Judgement.Type.TICK_MISS:
			return -0.65 * _taiko_miss_multiplier
		return 0.0
	# 4K
	var is_ln_part: bool = o != null and o.kind == HitObjectData.Kind.HOLD and not _classic
	match e.judgement:
		Judgement.Type.MISS:
			return -(dr + 1.0) * (0.00375 if is_ln_part else 0.0075)
		Judgement.Type.MEH:
			return -(dr + 1.0) * 0.0016
		Judgement.Type.OK:
			return 0.0
		Judgement.Type.GOOD:
			return hp_multiplier_normal * (0.004 - dr * 0.0004)
		Judgement.Type.GREAT:
			return hp_multiplier_normal * (0.005 - dr * 0.0005)
		Judgement.Type.PERFECT:
			return hp_multiplier_normal * _perfect_increase()
	return 0.0


func apply(e: HitEvent) -> void:
	if failed:
		return
	hp = clampf(hp + health_delta(e), 0.0, 1.0)
	if _fails_by_mod(e):
		_fail(true)
		return
	if not _is_taiko and hp <= 0.0 and not settings.has_mod(ModId.Id.NO_FAIL):
		_fail(false)


## holding = quante note lunghe sono tenute in questo momento.
func update(time_ms: float, holding: int) -> void:
	if is_nan(_last_time):
		_last_time = time_ms
		return
	# Un tempo precedente (input acquisito prima dell'ultimo frame) non riporta indietro
	# l'orologio: altrimenti lo stesso tratto si conterebbe due volte.
	if time_ms <= _last_time:
		return
	var dt: float = time_ms - _last_time
	_last_time = time_ms
	if not _is_taiko and holding > 0 and not failed:
		var per_ms: float = HOLD_REGEN_PER_SECOND * hp_multiplier_normal * _perfect_increase() / 1000.0
		hp = minf(1.0, hp + per_ms * dt * holding)


## A fine partita: passato o no.
func passed() -> bool:
	if _mod_failed:
		return false
	if settings.has_mod(ModId.Id.NO_FAIL):
		return true
	if _is_taiko:
		return hp >= TAIKO_PASS_HP
	return not failed


func _perfect_increase() -> float:
	return maxf(0.0, 0.0055 - beatmap.hp_drain * 0.0005)


func _fails_by_mod(e: HitEvent) -> bool:
	var j: Judgement.Type = e.judgement
	# nel 4K il "rilascio durante il corpo" (TICK_MISS senza coda) rompe la combo
	var combo_break: bool = j == Judgement.Type.MISS or (not _is_taiko and j == Judgement.Type.TICK_MISS)
	if settings.has_mod(ModId.Id.SUDDEN_DEATH) and combo_break:
		return true
	if settings.has_mod(ModId.Id.PERFECT_ONLY):
		if combo_break:
			return true
		if Judgement.is_basic(j):
			if _is_taiko:
				return j != Judgement.Type.GREAT
			if _classic:
				return j != Judgement.Type.PERFECT and j != Judgement.Type.GREAT
			return j != Judgement.Type.PERFECT
	return false


func _fail(by_mod: bool) -> void:
	failed = true
	_mod_failed = _mod_failed or by_mod
	if by_mod:
		hp = 0.0 if not _is_taiko else hp
	failed_now.emit()


## Simulazione di LegacyDrainingHealthProcessor.ComputeDrainRate (solo per ottenere HpMultiplierNormal:
## nel 4K il drain risultante viene poi ignorato). Si prova un drain di prova e, finché la mappa
## "non si riesce a finire" o recupera troppo poco, si riduce il drain e si alza il moltiplicatore.
func _compute_hp_multiplier_normal() -> float:
	var objects: Array[HitObjectData] = beatmap.hit_objects
	if objects.is_empty():
		return 1.0
	var dr: float = beatmap.hp_drain
	var lowest_hp_ever: float = HitWindows.difficulty_range(dr, 0.975, 0.8, 0.3)
	var lowest_hp_end: float = HitWindows.difficulty_range(dr, 0.99, 0.9, 0.4)
	var recovery_available: float = HitWindows.difficulty_range(dr, 0.04, 0.02, 0.0)
	var mult: float = 1.0
	var test_drop: float = 0.00025
	var perfect: float = _perfect_increase()
	var drain_start: float = objects[0].time_ms
	for _iteration in 3000:
		var cur: Array[float] = [1.0, 1.0]  # [hp, hp senza tetto]
		var last_time: float = drain_start
		var cur_break: int = 0
		var fail: bool = false
		for o in objects:
			var start: float = o.time_ms
			var fine: float = maxf(start, o.end_time_ms)
			while cur_break < beatmap.breaks.size() and beatmap.breaks[cur_break].y <= start:
				last_time = start
				cur_break += 1
			_reduce(cur, test_drop * (start - last_time))
			last_time = fine
			if cur[0] <= lowest_hp_ever:
				fail = true
				test_drop *= 0.96
				break
			var reduction: float = test_drop * (fine - start)
			var overkill: float = maxf(0.0, reduction - cur[0])
			_reduce(cur, reduction)
			if o.kind == HitObjectData.Kind.HOLD:
				# oggetti annidati: testa e coda (il corpo non dà salute)
				_increase(cur, mult * perfect)
				_increase(cur, mult * perfect)
			if overkill > 0.0 and cur[0] - overkill <= lowest_hp_ever:
				fail = true
				test_drop *= 0.96
				break
			if o.kind != HitObjectData.Kind.HOLD:
				_increase(cur, mult * perfect)
		if not fail and cur[0] < lowest_hp_end:
			fail = true
			test_drop *= 0.94
			mult *= 1.01
		var recovery: float = (cur[1] - 1.0) / maxi(1, objects.size())
		if not fail and recovery < recovery_available:
			fail = true
			test_drop *= 0.96
			mult *= 1.01
		if not fail and is_inf(mult):
			return 1.0
		if not fail:
			return mult
	return mult


static func _reduce(cur: Array[float], amount: float) -> void:
	cur[1] = maxf(0.0, cur[1] - amount)
	cur[0] = maxf(0.0, cur[0] - amount)


static func _increase(cur: Array[float], amount: float) -> void:
	cur[1] += amount
	cur[0] = clampf(cur[0] + amount, 0.0, 1.0)
