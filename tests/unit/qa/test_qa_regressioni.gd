## Test di regressione dei bug trovati nella revisione incrociata (Agent D, QA).
extends TestCase


## Tamburo: con più effetti vivi la scritta del giudizio è solo quella del più recente.
func test_tamburo_una_sola_scritta_giudizio() -> void:
	var fx := PackedInt64Array([0, 0, 0, 0, 0, 0])
	var now: int = 10_000_000
	assert_eq(TaikoPlayfield.label_effect_index(fx, now), -1, "nessun effetto")
	fx[0] = now - 200_000
	fx[1] = now - 50_000
	assert_eq(TaikoPlayfield.label_effect_index(fx, now), 1, "solo il più recente")
	fx[2] = now - TaikoPlayfield.EFFECT_USEC - 1
	assert_eq(TaikoPlayfield.label_effect_index(fx, now), 1, "gli effetti scaduti non contano")

