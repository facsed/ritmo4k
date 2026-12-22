extends TestCase


func test_overrides() -> void:
	for mode in [BeatmapData.Mode.MANIA, BeatmapData.Mode.TAIKO]:
		var raw := BeatmapData.new()
		raw.mode = mode
		raw.overall_difficulty = 7.5
		raw.hp_drain = 6.5
		for values in [Vector2(-1, -1), Vector2(0, -1), Vector2(-1, 0), Vector2(9, 8)]:
			var s := PlaySettings.new()
			s.od_override = values.x
			s.hp_override = values.y
			s.custom_rate = 1.25
			s.mods.append(ModId.Id.HARD)
			var b := ModSystem.apply_to_beatmap(raw, s.duplicate_settings())
			assert_eq(raw.overall_difficulty, 7.5)
			assert_eq(raw.hp_drain, 6.5)
			assert_eq(b.overall_difficulty, values.x if values.x >= 0 else 7.5)
			assert_eq(b.hp_drain, values.y if values.y >= 0 else 6.5)
			var score := ScoreProcessor.create(b, s, 1)
			var result := score.build_result(null)
			var record := ScoreStorage.result_from_entry(ScoreStorage.entry_from_result(result))
			assert_eq(record.custom_od, values.x >= 0)
			assert_eq(record.custom_hp, values.y >= 0, "HP personalizzato salvato")
			assert_eq(record.chart_hp, b.hp_drain)
			assert_eq(record.chart_od, b.overall_difficulty)
			var bands := HitWindows.bands_for(raw, record)
			var w := HitWindows.create(b, s)
			for i in w.order.size():
				assert_almost(bands[i].ms, w.window(w.order[i]) / 1.25, 0.0001)
	var old := ScoreStorage.result_from_entry({"rate": 1.0})
	assert_eq(old.chart_od, -1.0)
	assert_eq(old.custom_od, false)
	assert_eq(old.custom_hp, false, "voci vecchie senza HP personalizzato")


func test_custom_lighting_and_body() -> void:
	var m := ManiaSkinSpec.new()
	assert_eq(m.light_disabled("LightingN"), false)
	m.images = {"lightingn": "null", "lightingl": "_blank.png"}
	assert_eq(m.light_disabled("LightingN"), true)
	assert_eq(m.light_disabled("LightingL"), true)
	var img := Image.create(16, 300, false, Image.FORMAT_RGBA8)
	img.fill(Color.WHITE)
	img.set_pixel(1, 1, Color.TRANSPARENT)
	assert_eq(SkinImageOps.uniform_body_end(img, 64), true)
	img.set_pixel(1, 290, Color.TRANSPARENT)
	assert_eq(SkinImageOps.uniform_body_end(img, 64), false)
