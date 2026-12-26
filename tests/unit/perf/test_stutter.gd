## Riga «Scatti» del contatore: conta i fotogrammi lenti e dice dove è andato il tempo.
extends TestCase


func test_conta_e_scompone_il_peggiore() -> void:
	var o := PerfOverlay.new()
	for ms: float in [8.3, 8.3, 27.0, 8.3, 13.0]:
		o.frames.push(ms)
		o.logic.push(1.0)
		o.drawing.push(ms - 3.0)
	assert_eq(PerfOverlay.slow_count(o.frames, 1000.0 / 120.0), 2, "27 e 13 ms superano 12,5")
	assert_eq(PerfOverlay.worst_index(o.frames), 2)
	assert_true(o.stutter_text().contains("peggiore 27.0 ms\n= logica 1.0 + disegno 24.0 + altro 2.0"), o.stutter_text())
	o.free()
