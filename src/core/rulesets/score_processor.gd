## Punteggio, combo e accuracy. Riceve gli HitEvent del ruleset.
## Interfaccia CONGELATA. Implementazioni: ManiaScoreProcessor (CLASSIC = ScoreV1, MODERN = lazer)
## e TaikoScoreProcessor (CLASSIC = ScoreV1, MODERN = lazer).
class_name ScoreProcessor
extends RefCounted

## Emesso dopo ogni apply().
signal changed

var beatmap: BeatmapData
var settings: PlaySettings
## Giudizi base attesi in tutta la partita (da Ruleset.judgeable_count()).
var total_judgements: int = 0

var score: int = 0
var combo: int = 0
var max_combo: int = 0
## Judgement.Type (int) -> conteggio
var counts: Dictionary = {}
var events: Array[HitEvent] = []
## Parte "bonus" del punteggio (MODERN: rulli, girandole, note grandi a due mani), già dentro score.
var bonus_score: int = 0


static func create(b: BeatmapData, s: PlaySettings, judgeable: int) -> ScoreProcessor:
	var p: ScoreProcessor = TaikoScoreProcessor.new() if b.mode == BeatmapData.Mode.TAIKO else ManiaScoreProcessor.new()
	p.setup(b, s, judgeable)
	return p


func setup(b: BeatmapData, s: PlaySettings, judgeable: int) -> void:
	beatmap = b
	settings = s if s != null else PlaySettings.new()
	total_judgements = judgeable
	score = 0
	combo = 0
	max_combo = 0
	bonus_score = 0
	counts.clear()
	events.clear()


func apply(e: HitEvent) -> void:
	events.append(e)
	counts[int(e.judgement)] = int(counts.get(int(e.judgement), 0)) + 1
	var effect: int = _combo_effect(e)
	if effect > 0:
		combo += 1
		max_combo = maxi(max_combo, combo)
	elif effect < 0:
		combo = 0
	_accumulate(e)
	_update_score()
	changed.emit()


## True se il punteggio è in modalità CLASSIC.
func is_classic() -> bool:
	return settings.scoring_mode == PlaySettings.ScoringMode.CLASSIC


## Accuracy 0..1 sui giudizi ricevuti finora.
func accuracy() -> float:
	return 1.0


func judged_count() -> int:
	var n: int = 0
	for j in counts:
		if Judgement.is_basic(j):
			n += counts[j]
	return n


func count(j: Judgement.Type) -> int:
	return int(counts.get(int(j), 0))


func grade() -> String:
	var a: float = accuracy()
	if a >= 1.0: return "SS"
	if a > 0.95: return "S"
	if a > 0.90: return "A"
	if a > 0.80: return "B"
	if a > 0.70: return "C"
	return "D"


## Costruisce il risultato finale.
func build_result(health: HealthProcessor) -> PlayResult:
	var r := PlayResult.new()
	r.osu_path = beatmap.osu_path
	r.title = beatmap.display_title()
	r.artist = beatmap.display_artist()
	r.version = beatmap.version
	r.mode = beatmap.mode
	r.mods = settings.mods.duplicate()
	r.rate = ModSystem.effective_rate(settings)
	r.chart_od = beatmap.overall_difficulty
	r.chart_hp = beatmap.hp_drain
	r.custom_od = settings.od_override >= 0.0
	r.custom_hp = settings.hp_override >= 0.0
	r.scoring_mode = settings.scoring_mode
	r.score = score
	r.accuracy = accuracy()
	r.max_combo = max_combo
	r.max_possible_combo = total_judgements
	r.counts = counts.duplicate()
	r.hit_events = events.duplicate()
	for event in r.hit_events:
		if event.judgement == Judgement.Type.MISS and event.object_index >= 0 and event.object_index < beatmap.hit_objects.size():
			var note := beatmap.hit_objects[event.object_index]
			event.set_meta("target_ms", note.end_time_ms if event.is_tail else note.time_ms)
	r.compute_offset_stats()
	r.grade = grade()
	r.final_hp = health.hp if health != null else 1.0
	r.passed = health.passed() if health != null else true
	r.practice = settings.practice
	r.autoplay = settings.has_mod(ModId.Id.AUTOPLAY)
	return r


## Effetto sulla combo: +1 aumenta, -1 azzera, 0 niente. Default: i giudizi base
## aumentano la combo, il MISS la azzera, i tick non la toccano.
func _combo_effect(e: HitEvent) -> int:
	if not Judgement.is_basic(e.judgement):
		return 0
	return -1 if Judgement.breaks_combo(e.judgement) else 1


## Aggiorna le somme interne (chiamato dopo l'aggiornamento della combo).
func _accumulate(_e: HitEvent) -> void:
	pass


func _update_score() -> void:
	pass


## Parte "combo" del punteggio lazer per un giudizio: base × clamp(log4(combo), 0.5, log4(400)).
## Fonte: ppy/osu ManiaScoreProcessor/TaikoScoreProcessor.GetComboScoreChange (combo_base = 4).
static func lazer_combo_factor(combo_after: int) -> float:
	if combo_after <= 0:
		return 0.5
	return clampf(log(float(combo_after)) / log(4.0), 0.5, log(400.0) / log(4.0))
