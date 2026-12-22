## Automatico della partita: gli input arrivano al ruleset nell'ordine dei tempi e l'esito non
## dipende dalla cadenza dei frame.
extends TestCase

const AutoplayDriver := preload("res://src/gameplay/autoplay_driver.gd")


## Codex: la rigenerazione sulle note lunghe dipendeva dalla cadenza dei frame. Con la salute
## portata all'istante di ogni input (callback before) l'esito è lo stesso a ogni cadenza.
func _hold_health(step_ms: float) -> float:
	var text: String = "osu file format v14\n\n[General]\nMode: 3\n\n[Difficulty]\nHPDrainRate:5\nCircleSize:4\nOverallDifficulty:5\n\n[TimingPoints]\n0,500,4,1,0,100,1,0\n\n[HitObjects]\n64,192,1000,128,0,2000:0:0:0:0:\n192,192,3000,1,0,0:0:0:0:\n"
	var b: BeatmapData = OsuParser.parse_text(text)
	assert_not_null(b, OsuParser.last_error)
	var p := CoreTestHelpers.start(b, CoreTestHelpers.settings())
	p.health.hp = 0.5
	var mania := p.ruleset as ManiaRuleset
	var before := func(at: float) -> void: p.health.update(at, mania.holding_count())
	var frames: Array = p.ruleset.autoplay_frames()
	var i: int = 0
	var t: float = 0.0
	while t <= 3500.0:
		i = AutoplayDriver.run(p.ruleset, frames, i, t, Callable(), before)
		p.ruleset.update(t)
		p.health.update(t, mania.holding_count())
		t += step_ms
	return p.health.hp


func test_rigenerazione_ln_indipendente_dai_frame() -> void:
	var reference: float = _hold_health(1.0)
	for step: float in [16.0, 33.0, 700.0]:
		assert_almost(_hold_health(step), reference, 0.0001, "passo %.0f ms" % step)
