## Punteggio, combo e accuracy. Riceve gli HitEvent del ruleset.
## Interfaccia CONGELATA. Versione base dell'Orchestrator; Agent A implementa
## ManiaScoreProcessor (CLASSIC/V1 con Bonus 0..100 e MODERN/V2) e TaikoScoreProcessor.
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
	counts.clear()
	events.clear()


func apply(e: HitEvent) -> void:
	events.append(e)
	counts[int(e.judgement)] = int(counts.get(int(e.judgement), 0)) + 1
	if Judgement.is_basic(e.judgement):
		if Judgement.breaks_combo(e.judgement):
			combo = 0
		else:
			combo += 1
			max_combo = maxi(max_combo, combo)
	_update_score()
	changed.emit()


## Accuracy 0..1 sui giudizi ricevuti finora.
func accuracy() -> float:
	return 1.0


func judged_count() -> int:
	var n: int = 0
	for j in counts:
		if Judgement.is_basic(j):
			n += counts[j]
	return n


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
	r.scoring_mode = settings.scoring_mode
	r.score = score
	r.accuracy = accuracy()
	r.max_combo = max_combo
	r.max_possible_combo = total_judgements
	r.counts = counts.duplicate()
	r.hit_events = events.duplicate()
	r.compute_offset_stats()
	r.grade = grade()
	r.final_hp = health.hp if health != null else 1.0
	r.passed = health.passed() if health != null else true
	r.practice = settings.practice
	r.autoplay = settings.has_mod(ModId.Id.AUTOPLAY)
	r.timestamp = int(Time.get_unix_time_from_system())
	return r


func _update_score() -> void:
	pass
