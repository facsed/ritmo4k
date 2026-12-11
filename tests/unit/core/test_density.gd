## Grafico di densità: strati per dimensione degli accordi, Tamburo, rate.
extends TestCase


func _mania(objs: Array) -> BeatmapData:
	var x: Array[int] = [64, 192, 320, 448]
	var lines: PackedStringArray = []
	for o in objs:
		lines.append("%d,192,%d,1,0,0:0:0:0:" % [x[o[1]], o[0]])
	var text: String = "osu file format v14\n\n[General]\nMode: 3\n\n[Difficulty]\nCircleSize:4\n\n[TimingPoints]\n0,500,4,1,0,100,1,0\n\n[HitObjects]\n" + "\n".join(lines) + "\n"
	return OsuParser.parse_text(text)


func test_strati_accordi() -> void:
	# 0 ms: singola; 1000: jump; 2000: hand; 3000: quad; 4000: singola finale
	var b: BeatmapData = _mania([[0, 0], [1000, 0], [1000, 1], [2000, 0], [2000, 1], [2000, 2], [3000, 0], [3000, 1], [3000, 2], [3000, 3], [4000, 3]])
	var d: ChartDensityData = ChartDensityCalculator.compute(b, 4)
	assert_eq(d.bucket_count, 4)
	assert_eq(d.layers.size(), 4)
	# ogni bucket dura 1 s: NPS = note nel bucket
	assert_almost(d.layers[0][0], 1.0)
	assert_almost(d.layers[1][1], 2.0)
	assert_almost(d.layers[2][2], 3.0)
	assert_almost(d.layers[3][3], 4.0 + 0.0)
	assert_almost(d.total_nps(3), 5.0, 0.001, "quad + nota finale nell'ultimo bucket")
	assert_almost(d.peak_nps, 5.0)
	assert_eq(ChartDensityCalculator.peak_bucket(d), 3)


func test_accordo_con_tolleranza() -> void:
	var b: BeatmapData = _mania([[0, 0], [1000, 0], [1001, 1], [2000, 0]])
	var d: ChartDensityData = ChartDensityCalculator.compute(b, 2)
	assert_almost(d.layers[1][1], 2.0, 0.001, "1000 e 1001 sono lo stesso accordo")


func test_scaled_for_rate() -> void:
	var b: BeatmapData = OsuParser.parse_file(CoreTestHelpers.REFERENCE_MAPS[0])
	var d: ChartDensityData = ChartDensityCalculator.compute(b)
	var f: ChartDensityData = ChartDensityCalculator.scaled_for_rate(d, 1.5)
	assert_eq(f.bucket_count, d.bucket_count)
	assert_almost(f.peak_nps, d.peak_nps * 1.5, 0.01)
	assert_almost(float(f.end_ms - f.start_ms), (d.end_ms - d.start_ms) / 1.5, 1.0)
	var mid: int = d.bucket_count / 2
	assert_almost(f.total_nps(mid), d.total_nps(mid) * 1.5, 0.001)
	assert_almost(ChartDensityCalculator.nps_at(f, (f.start_ms + f.end_ms) / 2.0), ChartDensityCalculator.nps_at(d, (d.start_ms + d.end_ms) / 2.0) * 1.5, 0.01)
	assert_eq(ChartDensityCalculator.peak_bucket(f), ChartDensityCalculator.peak_bucket(d))


func test_tamburo_strati_e_kiai() -> void:
	var b: BeatmapData = OsuParser.parse_file(CoreTestHelpers.REFERENCE_MAPS[2])
	var d: ChartDensityData = ChartDensityCalculator.compute(b)
	assert_eq(d.kiai.size(), d.bucket_count)
	assert_eq(d.specials.size(), d.bucket_count)
	var kiai: float = 0.0
	var specials: float = 0.0
	for i in d.bucket_count:
		kiai += d.kiai[i]
		specials += d.specials[i]
		assert_true(d.layers[1][i] <= d.layers[0][i] + 0.0001, "i cambi colore non superano i colpi")
	assert_true(kiai > 0.0)
	assert_true(specials > 0.0)
	assert_true(d.average_nps > 0.0 and d.average_nps <= d.peak_nps)


func test_mappa_vuota() -> void:
	var b := BeatmapData.new()
	var d: ChartDensityData = ChartDensityCalculator.compute(b, 10)
	assert_not_null(d)
	assert_almost(d.peak_nps, 0.0)
