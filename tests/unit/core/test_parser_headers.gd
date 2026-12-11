## Lettura delle sole intestazioni (headers_only): stessi metadati del parsing completo,
## nessun oggetto, anche quando [HitObjects] non è l'ultima sezione o manca.
extends TestCase


func test_intestazioni_come_parsing_completo() -> void:
	for path in CoreTestHelpers.REFERENCE_MAPS:
		var full: BeatmapData = OsuParser.parse_file(path)
		var head: BeatmapData = OsuParser.parse_file(path, true)
		assert_not_null(head, path)
		assert_true(head.hit_objects.is_empty() and head.timing_points.is_empty(), "niente oggetti né timing point")
		for k in ["title", "title_unicode", "artist", "creator", "version", "tags", "audio_filename",
				"background_filename", "preview_time_ms", "mode", "circle_size", "overall_difficulty",
				"hp_drain", "beatmap_id", "beatmap_set_id", "format_version"]:
			assert_eq(head.get(k), full.get(k), "%s: %s" % [path.get_file(), k])
		assert_eq(head.breaks, full.breaks, "pause (sezione Events)")


func test_sezioni_dopo_gli_oggetti_e_senza_oggetti() -> void:
	var base: String = "osu file format v14\n[General]\nMode: 3\nAudioFilename: a.ogg\n[Difficulty]\nCircleSize:4\nOverallDifficulty:7\n"
	# senza [HitObjects]: si legge tutto
	var b: BeatmapData = OsuParser.parse_text(base + "[Metadata]\nTitle:Senza oggetti\n", "", true)
	assert_eq(b.title, "Senza oggetti")
	# "[HitObjects]" dentro un valore non è l'inizio della sezione
	b = OsuParser.parse_text(base + "[Metadata]\nTitle:x [HitObjects] y\nVersion:Dura\n[HitObjects]\n64,192,1000,1,0,0:0:0:0:\n", "", true)
	assert_eq(b.title, "x [HitObjects] y")
	assert_eq(b.version, "Dura")
	assert_almost(b.overall_difficulty, 7.0)
