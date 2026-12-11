## Funzioni comuni ai test del core (non è un file di test: il runner carica solo test_*.gd).
class_name CoreTestHelpers
extends RefCounted

const REFERENCE_MAPS: Array[String] = [
	"res://songs/ritmo_corrente_170/ritmo_corrente_170_stream.osu",
	"res://songs/ritmo_tenute_140/ritmo_tenute_140_note_lunghe.osu",
	"res://songs/ritmo_tamburo_160/ritmo_tamburo_160_tamburo.osu",
	"res://songs/ritmo_cambi_bpm/ritmo_cambi_bpm_cambi.osu",
]


## Risultato di una partita simulata.
class Play:
	var ruleset: Ruleset
	var score: ScoreProcessor
	var health: HealthProcessor
	var events: Array[HitEvent] = []


static func settings(mode: PlaySettings.ScoringMode = PlaySettings.ScoringMode.MODERN, mods: Array[int] = []) -> PlaySettings:
	var s := PlaySettings.new()
	s.scoring_mode = mode
	s.mods = mods.duplicate()
	return s


## Prepara ruleset + punteggio + salute collegati.
static func start(b: BeatmapData, s: PlaySettings) -> Play:
	var p := Play.new()
	p.ruleset = Ruleset.create(b, s)
	p.score = ScoreProcessor.create(b, s, p.ruleset.judgeable_count())
	p.health = HealthProcessor.create(b, s, p.ruleset.judgeable_count())
	p.ruleset.judged.connect(p.score.apply)
	p.ruleset.judged.connect(p.health.apply)
	p.ruleset.judged.connect(func(e: HitEvent) -> void: p.events.append(e))
	return p


## Esegue i frame [t, lane, pressed] come farebbe il gameplay: update a ogni frame, poi l'input.
static func run_frames(p: Play, frames: Array, end_ms: float = -1.0) -> void:
	for f in frames:
		p.ruleset.update(f[0])
		if f[2]:
			p.ruleset.press(f[1], f[0])
		else:
			p.ruleset.release(f[1], f[0])
		var holding: int = (p.ruleset as ManiaRuleset).holding_count() if p.ruleset is ManiaRuleset else 0
		p.health.update(f[0], holding)
	var fine: float = end_ms if end_ms >= 0.0 else p.ruleset.beatmap.last_object_end_ms() + 5000.0
	p.ruleset.update(fine)


static func autoplay(b: BeatmapData, s: PlaySettings) -> Play:
	var p: Play = start(b, s)
	run_frames(p, p.ruleset.autoplay_frames())
	return p


static func count(events: Array[HitEvent], j: Judgement.Type) -> int:
	var n: int = 0
	for e in events:
		if e.judgement == j:
			n += 1
	return n


static func load_map(path: String) -> BeatmapData:
	return OsuParser.parse_file(path)
