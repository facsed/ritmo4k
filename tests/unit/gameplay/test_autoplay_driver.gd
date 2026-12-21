## Automatico della partita: gli input arrivano al ruleset nell'ordine dei tempi e l'esito non
## dipende dalla cadenza dei frame.
extends TestCase

const AutoplayDriver := preload("res://src/gameplay/autoplay_driver.gd")


func _swell_autoplay(steps: Array) -> Array:
	var text: String = "osu file format v14\n\n[General]\nMode: 1\n\n[Difficulty]\nHPDrainRate:5\nCircleSize:5\nOverallDifficulty:5\nSliderMultiplier:1.4\nSliderTickRate:1\n\n[TimingPoints]\n0,500,4,1,0,100,1,0\n\n[HitObjects]\n256,192,1000,12,0,2000,0:0:0:0:\n"
	var b: BeatmapData = OsuParser.parse_text(text)
	assert_not_null(b, OsuParser.last_error)
	var p := CoreTestHelpers.start(b, CoreTestHelpers.settings())
	var frames: Array = p.ruleset.autoplay_frames()
	var i: int = 0
	for t: float in steps:
		i = AutoplayDriver.run(p.ruleset, frames, i, t)
		p.ruleset.update(t)
	return [(p.ruleset as TaikoRuleset).swell_progress(0), CoreTestHelpers.count(p.events, Judgement.Type.TICK_MISS)]


## Codex: con un frame lento più colpi di girandola finivano in un solo update e il ruleset ne
## contava uno: la girandola dell'automatico falliva.
func test_girandola_con_frame_lento() -> void:
	var regular: Array = []
	var t: float = 900.0
	while t <= 2600.0:
		regular.append(t)
		t += 16.0
	var smooth := _swell_autoplay(regular)
	var stalled := _swell_autoplay([900.0, 1000.0, 1300.0, 1700.0, 2600.0])
	assert_eq(smooth[1], 0, "automatico regolare: girandola completata")
	assert_eq(stalled, smooth, "stesso esito con i frame lenti")
