## Parser .osu: tolleranza, modalità rifiutate, versioni vecchie.
extends TestCase

const MAP := """osu file format v14

[General]
AudioFilename: a.wav
Mode: 3

[Metadata]
Title:T
Version:V

[Difficulty]
HPDrainRate:5
CircleSize:4
OverallDifficulty:5
SliderMultiplier:1.4
SliderTickRate:1

[TimingPoints]
0,500,4,1,0,100,1,0
4000,-50,4,1,0,100,0,1

[HitObjects]
64,192,1000,1,0,0:0:0:0:
192,192,1500,1,8,0:0:0:0:
320,192,2000,1,2,0:0:0:0:
448,192,2500,1,4,0:0:0:0:
64,192,3000,1,12,0:0:0:0:
192,192,3500,128,0,4000:0:0:0:0:
320,192,4500,128,4,5000:0:0:0:0:
448,192,7000,128,0,9000:0:0:0:0:
"""


func test_bom_crlf_e_righe_rotte() -> void:
	var text: String = char(0xFEFF) + MAP.replace("\n", "\r\n")
	text = text.replace("[HitObjects]\r\n", "[HitObjects]\r\nquesta,riga,non,va\r\n256,192\r\n")
	var b: BeatmapData = OsuParser.parse_text(text)
	assert_not_null(b, OsuParser.last_error)
	assert_eq(b.hit_objects.size(), 8)
	assert_eq(OsuParser.last_skipped_lines, 2)
	assert_eq(b.title, "T")


func test_versione_vecchia_offset_24() -> void:
	var b: BeatmapData = OsuParser.parse_text(MAP.replace("v14", "v3"))
	assert_eq(b.format_version, 3)
	assert_eq(b.hit_objects[0].time_ms, 1024)
	assert_almost(b.timing_points[0].time_ms, 24.0)


func test_export_v128() -> void:
	var b: BeatmapData = OsuParser.parse_text(MAP.replace("v14", "v128"))
	assert_not_null(b)
	assert_eq(b.format_version, 128)
	assert_eq(b.hit_objects[0].time_ms, 1000)


func test_modalita_rifiutate() -> void:
	for mode in [0, 1, 2]:
		assert_null(OsuParser.parse_text(MAP.replace("Mode: 3", "Mode: %d" % mode)), "Mode %d rifiutata" % mode)
		assert_true(OsuParser.last_error.contains("4K") and OsuParser.last_error.contains("Mode=%d" % mode),
				"messaggio chiaro: " + OsuParser.last_error)
	assert_null(OsuParser.parse_text(MAP.replace("Mode: 3\n", "")), "senza Mode = standard")


func test_difficolta_limitata() -> void:
	var b: BeatmapData = OsuParser.parse_text(MAP.replace("OverallDifficulty:5", "OverallDifficulty:15").replace("SliderMultiplier:1.4", "SliderMultiplier:9"))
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
		assert_true(b.duration_ms() >= 30000 and b.duration_ms() <= 60000, "durata 30-60 s: " + path)
		assert_true(FileAccess.file_exists(b.audio_path()), "audio presente: " + path)


func test_mappa_cambi_bpm() -> void:
	var b: BeatmapData = OsuParser.parse_file(CoreTestHelpers.REFERENCE_MAPS[2])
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
