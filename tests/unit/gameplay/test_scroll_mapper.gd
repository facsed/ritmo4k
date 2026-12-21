## Test della matematica dello scorrimento: posizioni integrate con gli SV, velocità costante,
## tempo a schermo 4K, velocità del Tamburo e barline.
extends TestCase

const MAPPA_SV := """osu file format v14

[General]
AudioFilename: a.mp3
Mode: 3

[Difficulty]
CircleSize:4
OverallDifficulty:8

[TimingPoints]
0,500,4,1,0,60,1,0
1000,-50,4,1,0,60,0,0
2000,-200,4,1,0,60,0,0
3000,400,3,1,0,60,1,0

[HitObjects]
64,192,500,1,0,0:0:0:0:
64,192,4000,1,0,0:0:0:0:
"""

const MAPPA_TAMBURO := """osu file format v14

[General]
AudioFilename: a.mp3
Mode: 1

[Difficulty]
OverallDifficulty:5
SliderMultiplier:1.4

[TimingPoints]
0,500,4,1,0,60,1,0
2000,-50,4,1,0,60,0,1

[HitObjects]
256,192,1000,1,0,0:0:0:0:
256,192,3000,1,8,0:0:0:0:
"""


func _mappa(testo: String) -> BeatmapData:
	var b: BeatmapData = OsuParser.parse_text(testo, "res://x")
	assert_not_null(b, OsuParser.last_error)
	return b


func test_posizione_integrata_sugli_sv() -> void:
	var m: ScrollMapper = ScrollMapper.for_mania(_mappa(MAPPA_SV))
	assert_almost(m.position_at(500.0), 500.0, 0.001, "SV 1 fino a 1000")
	assert_almost(m.position_at(1500.0), 1000.0 + 500.0 * 2.0, 0.001, "SV 2 da 1000")
	assert_almost(m.position_at(2500.0), 3000.0 + 500.0 * 0.5, 0.001, "SV 0,5 da 2000")
	assert_almost(m.position_at(3500.0), 3500.0 + 500.0, 0.001, "il rosso a 3000 riporta SV 1")
	assert_almost(m.multiplier_at(1999.0), 2.0)
	assert_almost(m.multiplier_at(2000.0), 0.5, 0.0001, "il nuovo SV vale già al suo istante")


func test_posizione_prima_dello_zero() -> void:
	var m: ScrollMapper = ScrollMapper.for_mania(_mappa(MAPPA_SV))
	assert_almost(m.position_at(-1500.0), -1500.0, 0.001, "preavviso: estrapolazione lineare")


func test_velocita_costante_ignora_sv() -> void:
	var m: ScrollMapper = ScrollMapper.for_mania(_mappa(MAPPA_SV), true)
	assert_eq(m.segment_count(), 1)
	assert_almost(m.position_at(2500.0), 2500.0, 0.001)


func test_posizione_monotonica() -> void:
	var m: ScrollMapper = ScrollMapper.from_segments(PackedFloat64Array([0.0, 100.0, 200.0]), PackedFloat64Array([1.0, 10000.0, 0.01]))
	var prev: float = -INF
	for t in range(-100, 400, 7):
		var p: float = m.position_at(float(t))
		assert_true(p >= prev, "t=%d" % t)
		prev = p
	assert_almost(m.position_at(200.0), 100.0 + 100.0 * 10000.0, 0.01, "SV estremi senza tetto")


func test_stesso_istante_rosso_e_verde() -> void:
	var b: BeatmapData = _mappa(MAPPA_SV.replace("2000,-200,4,1,0,60,0,0", "2000,-200,4,1,0,60,0,0\n2000,500,4,1,0,60,1,0"))
	var m: ScrollMapper = ScrollMapper.for_mania(b)
	assert_almost(m.multiplier_at(2100.0), 0.5, 0.0001, "a parità di tempo il verde (dopo il rosso) vince")


func test_tempo_a_schermo() -> void:
	assert_almost(ScrollMapper.mania_time_on_screen(20.0, 402.0), 13720.0 * 402.0 / 480.0 / 20.0, 0.001)
	assert_almost(ScrollMapper.mania_time_on_screen(40.0, 480.0), 343.0, 0.001)
	assert_almost(ScrollMapper.mania_time_on_screen(0.0, 480.0), 13720.0, 0.001, "velocità limitata a 1..40")


func test_velocita_tamburo() -> void:
	var b: BeatmapData = _mappa(MAPPA_TAMBURO)
	# 245 unità ogni 375 ms anche a 120 BPM
	assert_almost(ScrollMapper.taiko_velocity(b, 1000.0), 245.0 / 375.0, 0.0001)
	assert_almost(ScrollMapper.taiko_velocity(b, 3000.0), 490.0 / 375.0, 0.0001, "SV 2")
	assert_almost(ScrollMapper.taiko_velocity(b, 3000.0, 1.5), 735.0 / 375.0, 0.0001, "moltiplicatore utente")
	assert_almost(ScrollMapper.taiko_velocity(b, 3000.0, 1.0, true), 245.0 / 375.0, 0.0001, "velocità costante")


func test_barline() -> void:
	var b: BeatmapData = _mappa(MAPPA_SV)
	var bars: PackedFloat64Array = ScrollMapper.barline_times(b, 4500.0)
	# rosso 500 ms × 4 = 2000 ms da 0 a 3000; poi 400 × 3 = 1200 ms da 3000 a 4500
	assert_eq(bars, PackedFloat64Array([0.0, 2000.0, 3000.0, 4200.0]))


func test_real_scroll() -> void:
	var field := TaikoPlayfield.new()
	for bpm in [90.0, 180.0]:
		var b := _mappa(MAPPA_TAMBURO.replace("0,500,4", "0,%s,4" % (60000.0 / bpm)))
		for speed in [0.75, 1.0, 1.25, 1.5]:
			field.rate = speed
			var distance: float = 100.0 * speed * ScrollMapper.taiko_velocity(b, 1000.0) * field._scroll_scale()
			assert_almost(distance, 65.33333, 0.001)
	field.free()


func test_real_scroll_mania() -> void:
	var field := ManiaPlayfield.new()
	field._travel = 600.0
	field._line_y = 600.0
	var b := _mappa(MAPPA_SV.replace("0,500,4", "0,666.666667,4").replace("3000,400,3", "3000,333.333333,3"))
	field._mapper = ScrollMapper.for_mania(b)
	var reference := 600.0 * 100.0 / ScrollMapper.mania_time_on_screen(field.scroll_speed)
	for t in [500.0, 3500.0, 1200.0]:
		for speed in [0.75, 1.0, 1.25, 1.5]:
			field.rate = speed
			field.time_ms = t
			field._update_scroll(402.0)
			var pos := field._mapper.position_at(t)
			assert_almost(field._y(pos), field._line_y, 0.001)
			field.time_ms += 100.0 * speed
			field._update_scroll(402.0)
			assert_almost(field._y(pos) - field._line_y, reference * (2 if t == 1200.0 else 1), 0.001)
	field.free()


## Codex: l'effetto di un colpo fuori tempo nel Tamburo deve stare dove la nota era disegnata
## all'istante del colpo, a ogni rate (prima il rate si applicava due volte).
func test_tamburo_effetto_dove_era_la_nota() -> void:
	var velocity: float = 0.4
	for play_rate: float in [0.5, 1.0, 1.5, 2.0]:
		var scale: float = 1.0 / play_rate  # _scroll_scale() con moltiplicatore 1
		var note_ms: float = 1000.0
		var hit_map_ms: float = 1040.0      # 40 ms di mappa in ritardo
		var offset_real: float = (hit_map_ms - note_ms) / play_rate
		# posizione disegnata della nota all'istante del colpo, relativa al bersaglio
		var note_x: float = (note_ms - hit_map_ms) * velocity * scale
		assert_almost(TaikoPlayfield.effect_dx(offset_real, play_rate, velocity, scale), note_x, 0.001, "rate %.1f" % play_rate)
