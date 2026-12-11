## Parser .osu: tolleranza, Tamburo (rulli, girandole, note grandi), versioni vecchie.
extends TestCase

const TAIKO := """osu file format v14

[General]
AudioFilename: a.wav
Mode: 1

[Metadata]
Title:T
Version:V

[Difficulty]
HPDrainRate:5
CircleSize:2
OverallDifficulty:5
SliderMultiplier:1.4
SliderTickRate:1

[TimingPoints]
0,500,4,1,0,100,1,0
4000,-50,4,1,0,100,0,1

[HitObjects]
256,192,1000,1,0,0:0:0:0:
256,192,1500,1,8,0:0:0:0:
256,192,2000,1,2,0:0:0:0:
256,192,2500,1,4,0:0:0:0:
256,192,3000,1,12,0:0:0:0:
256,192,3500,2,0,L|456:192,1,140
256,192,4500,2,4,L|456:192,2,140
256,192,7000,12,0,9000,0:0:0:0:
"""


func test_taiko_colori_e_grandi() -> void:
	var b: BeatmapData = OsuParser.parse_text(TAIKO)
	assert_not_null(b, OsuParser.last_error)
	var o: Array[HitObjectData] = b.hit_objects
	assert_eq(o.size(), 8)
	assert_false(o[0].is_kat)
	assert_true(o[1].is_kat, "clap = bordo")
	assert_true(o[2].is_kat, "whistle = bordo")
	assert_true(o[3].is_big and not o[3].is_kat, "finish = grande")
	assert_true(o[4].is_big and o[4].is_kat)


func test_drumroll_durata_e_tick() -> void:
	var b: BeatmapData = OsuParser.parse_text(TAIKO)
	var r: HitObjectData = b.hit_objects[5]
	assert_eq(r.kind, HitObjectData.Kind.DRUMROLL)
	# 140 / (1.4 × 100 × 1) × 500 × 1 = 500 ms
	assert_eq(r.end_time_ms, 4000)
	# tick ogni 500/4 = 125 ms finché t < fine + 62,5: 3500..4000 -> 5 tick
	assert_eq(r.ticks_ms.size(), 5)
	assert_eq(r.ticks_ms[1], 3625)
	# secondo rullo: SV 2 (verde -50) e 2 passaggi: 140×2 / (140×2) × 500 = 500 ms
	var r2: HitObjectData = b.hit_objects[6]
	assert_eq(r2.end_time_ms, 5000)
	assert_true(r2.is_big)


func test_drumroll_tick_rate_3() -> void:
	var b: BeatmapData = OsuParser.parse_text(TAIKO.replace("SliderTickRate:1", "SliderTickRate:3"))
	var r: HitObjectData = b.hit_objects[5]
	# tick ogni 500/3 ms
	assert_eq(r.ticks_ms.size(), 4)
	assert_eq(r.ticks_ms[1], 3667)


func test_swell_required_hits() -> void:
	var b: BeatmapData = OsuParser.parse_text(TAIKO)
	var s: HitObjectData = b.hit_objects[7]
	assert_eq(s.kind, HitObjectData.Kind.SWELL)
	assert_eq(s.end_time_ms, 9000)
	# 2 s × DifficultyRange(5, 3, 5, 7.5)=5 × 1,65 = 16,5 -> 16
	assert_eq(s.required_hits, 16)
	assert_eq(OsuParser.swell_required_hits(1000, 0), 4, "3 × 1,65 = 4,95 -> 4")
	assert_eq(OsuParser.swell_required_hits(1000, 10), 12, "7,5 × 1,65 = 12,375 -> 12")
	assert_eq(OsuParser.swell_required_hits(10, 0), 1, "almeno 1")


func test_bom_crlf_e_righe_rotte() -> void:
	var text: String = char(0xFEFF) + TAIKO.replace("\n", "\r\n")
	text = text.replace("[HitObjects]\r\n", "[HitObjects]\r\nquesta,riga,non,va\r\n256,192\r\n")
	var b: BeatmapData = OsuParser.parse_text(text)
	assert_not_null(b, OsuParser.last_error)
	assert_eq(b.hit_objects.size(), 8)
	assert_eq(OsuParser.last_skipped_lines, 2)
	assert_eq(b.title, "T")


func test_versione_vecchia_offset_24() -> void:
	var b: BeatmapData = OsuParser.parse_text(TAIKO.replace("v14", "v3"))
	assert_eq(b.format_version, 3)
	assert_eq(b.hit_objects[0].time_ms, 1024)
	assert_almost(b.timing_points[0].time_ms, 24.0)


func test_export_v128() -> void:
	var b: BeatmapData = OsuParser.parse_text(TAIKO.replace("v14", "v128"))
	assert_not_null(b)
	assert_eq(b.format_version, 128)
	assert_eq(b.hit_objects[0].time_ms, 1000)


func test_modalita_rifiutate() -> void:
	assert_null(OsuParser.parse_text(TAIKO.replace("Mode: 1", "Mode: 0")), "standard rifiutata")
	assert_null(OsuParser.parse_text(TAIKO.replace("Mode: 1", "Mode: 2")))
	assert_null(OsuParser.parse_text(TAIKO.replace("Mode: 1\n", "")), "senza Mode = standard")
	assert_true(OsuParser.last_error != "")


func test_difficolta_limitata() -> void:
	var b: BeatmapData = OsuParser.parse_text(TAIKO.replace("OverallDifficulty:5", "OverallDifficulty:15").replace("SliderMultiplier:1.4", "SliderMultiplier:9"))
	assert_almost(b.overall_difficulty, 10.0)
	assert_almost(b.slider_multiplier, 3.6)
	assert_almost(b.approach_rate, 10.0, 0.001, "senza ApproachRate, AR = OD")


func test_mappe_di_riferimento() -> void:
	for path in CoreTestHelpers.REFERENCE_MAPS:
		var b: BeatmapData = OsuParser.parse_file(path)
		assert_not_null(b, path + " " + OsuParser.last_error)
		if b == null:
			continue
		assert_eq(OsuParser.last_skipped_lines, 0, path)
		assert_true(b.hit_objects.size() > 50, path)
		assert_true(b.duration_ms() >= 25000 and b.duration_ms() <= 65000, "durata 30-60 s circa: " + path)
		assert_true(FileAccess.file_exists(b.audio_path()), "audio presente: " + path)


func test_mappa_tamburo_riferimento() -> void:
	var b: BeatmapData = OsuParser.parse_file(CoreTestHelpers.REFERENCE_MAPS[2])
	assert_eq(b.mode, BeatmapData.Mode.TAIKO)
	assert_true(b.count_kind(HitObjectData.Kind.DRUMROLL) >= 2)
	assert_true(b.count_kind(HitObjectData.Kind.SWELL) >= 2)
	var big: int = 0
	for o in b.hit_objects:
		if o.is_big and o.kind == HitObjectData.Kind.TAIKO_HIT:
			big += 1
	assert_true(big >= 4)
	var kiai: bool = false
	for tp in b.timing_points:
		kiai = kiai or tp.kiai
	assert_true(kiai)
	# il rullo grande ha SV 1,5: durata comunque di 3 beat (375 ms)
	for o in b.hit_objects:
		if o.kind == HitObjectData.Kind.DRUMROLL and o.is_big:
			assert_true(absi(o.duration_ms() - 1125) <= 1, "durata rullo con SV: %d" % o.duration_ms())


func test_mappa_cambi_bpm() -> void:
	var b: BeatmapData = OsuParser.parse_file(CoreTestHelpers.REFERENCE_MAPS[3])
	var reds: int = 0
	var greens: int = 0
	for tp in b.timing_points:
		if tp.uninherited:
			reds += 1
		else:
			greens += 1
	assert_true(reds >= 4)
	assert_true(greens >= 5)
	assert_true(b.count_kind(HitObjectData.Kind.HOLD) > 0)
