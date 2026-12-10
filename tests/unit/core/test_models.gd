## Test dei contratti dati e della versione base di parser/ruleset (Orchestrator).
extends TestCase

const MAPPA_4K := """osu file format v14

[General]
AudioFilename: audio.mp3
PreviewTime: 1000
Mode: 3

[Metadata]
Title:Prova
Artist:Test
Version:Normale

[Difficulty]
HPDrainRate:7
CircleSize:4
OverallDifficulty:8

[Events]
0,0,"sfondo.jpg",0,0
2,5000,7000

[TimingPoints]
0,500,4,1,0,60,1,0
2000,-50,4,1,0,60,0,1
4000,400,4,1,0,60,1,0

[HitObjects]
448,192,1500,128,0,2000:0:0:0:0:
64,192,1000,1,0,0:0:0:0:
192,192,1000,5,0,0:0:0:0:
320,192,1250,1,0,0:0:0:0:
"""


func test_parser_4k_base() -> void:
	var b: BeatmapData = OsuParser.parse_text(MAPPA_4K, "res://x")
	assert_not_null(b, OsuParser.last_error)
	assert_eq(b.hit_objects.size(), 4)
	assert_eq(b.hit_objects[0].column, 0)
	assert_eq(b.hit_objects[1].column, 1, "tipo 5 (nuovo combo) è ancora una nota")
	assert_eq(b.hit_objects[3].kind, HitObjectData.Kind.HOLD)
	assert_eq(b.hit_objects[3].end_time_ms, 2000)
	assert_eq(b.hit_objects[2].index, 2)
	assert_eq(b.background_filename, "sfondo.jpg")
	assert_eq(b.breaks.size(), 1)
	assert_eq(b.audio_path(), "res://x/audio.mp3")


func test_timing_points() -> void:
	var b: BeatmapData = OsuParser.parse_text(MAPPA_4K)
	assert_eq(b.timing_points.size(), 3)
	assert_almost(b.sv_at(1000), 1.0)
	assert_almost(b.sv_at(2500), 2.0, 0.001, "verde -50 = SV 2.0")
	assert_almost(b.sv_at(4500), 1.0, 0.001, "il rosso azzera lo SV")
	assert_true(b.is_kiai_at(2500))
	assert_false(b.is_kiai_at(4500))
	assert_almost(b.bpm_at(100), 120.0)
	assert_almost(b.bpm_at(4100), 150.0)


func test_headers_only() -> void:
	var b: BeatmapData = OsuParser.parse_text(MAPPA_4K, "", true)
	assert_not_null(b)
	assert_true(b.headers_only)
	assert_eq(b.hit_objects.size(), 0)
	assert_eq(b.title, "Prova")


func test_rifiuta_7k() -> void:
	assert_null(OsuParser.parse_text(MAPPA_4K.replace("CircleSize:4", "CircleSize:7")))


func test_autoplay_perfetto() -> void:
	var b: BeatmapData = OsuParser.parse_text(MAPPA_4K)
	var s := PlaySettings.new()
	var r: Ruleset = Ruleset.create(b, s)
	var sp: ScoreProcessor = ScoreProcessor.create(b, s, r.judgeable_count())
	r.judged.connect(sp.apply)
	for f in r.autoplay_frames():
		r.update(f[0])
		if f[2]:
			r.press(f[1], f[0])
		else:
			r.release(f[1], f[0])
	r.update(10000)
	assert_true(r.is_finished())
	assert_eq(sp.judged_count(), r.judgeable_count())
	assert_almost(sp.accuracy(), 1.0)
	assert_eq(sp.max_combo, r.judgeable_count())


func test_tutto_miss() -> void:
	var b: BeatmapData = OsuParser.parse_text(MAPPA_4K)
	var r: Ruleset = Ruleset.create(b, PlaySettings.new())
	var misses: Array[int] = [0]
	r.judged.connect(func(e: HitEvent) -> void:
		if e.judgement == Judgement.Type.MISS: misses[0] += 1)
	r.update(10000)
	assert_eq(misses[0], r.judgeable_count())


func test_serializzazione_risultato() -> void:
	var r := PlayResult.new()
	r.score = 123456
	r.counts = {Judgement.Type.PERFECT: 3, Judgement.Type.MISS: 1}
	r.hit_events.append(HitEvent.make(0, Judgement.Type.PERFECT, 5.0, 1000.0, 2))
	r.hit_events.append(HitEvent.make(1, Judgement.Type.MISS, NAN, 2000.0, 1))
	var back: PlayResult = PlayResult.from_dict(JSON.parse_string(JSON.stringify(r.to_dict())))
	assert_eq(back.score, 123456)
	assert_eq(back.count(Judgement.Type.PERFECT), 3)
	assert_eq(back.hit_events.size(), 2)
	assert_false(back.hit_events[1].has_offset())


func test_mod_mirror() -> void:
	var b: BeatmapData = OsuParser.parse_text(MAPPA_4K)
	var s := PlaySettings.new()
	s.mods.append(ModId.Id.MIRROR)
	var m: BeatmapData = ModSystem.apply_to_beatmap(b, s)
	assert_eq(m.hit_objects[3].column, 0, "la nota lunga in colonna 3 passa in colonna 0")
	assert_eq(m.hit_objects[0].column, 2, "dopo il riordino, a 1000 ms viene prima la colonna 2")
	assert_eq(b.hit_objects[0].column, 0, "l'originale non cambia")


func test_densita() -> void:
	var b: BeatmapData = OsuParser.parse_text(MAPPA_4K)
	var d: ChartDensityData = ChartDensityCalculator.compute(b, 10)
	assert_eq(d.layers.size(), 4)
	assert_true(d.peak_nps > 0.0)
	var back: ChartDensityData = ChartDensityData.from_dict(d.to_dict())
	assert_eq(back.bucket_count, 10)
