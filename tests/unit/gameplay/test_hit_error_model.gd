## Test della barra degli errori: buffer circolare fisso e media mobile EWMA.
extends TestCase


func test_media_mobile() -> void:
	var m := HitErrorModel.new()
	assert_false(m.has_mean)
	m.add(10.0, Judgement.Type.GREAT, 0)
	assert_almost(m.mean_ms, 10.0, 0.001, "il primo valore inizializza la media")
	m.add(-10.0, Judgement.Type.GREAT, 1)
	assert_almost(m.mean_ms, 10.0 - 20.0 * m.ewma_weight, 0.001)


func test_nan_ignorato() -> void:
	var m := HitErrorModel.new()
	m.add(NAN, Judgement.Type.MISS, 0)
	assert_eq(m.count(), 0)
	assert_false(m.has_mean)


func test_buffer_circolare() -> void:
	var m := HitErrorModel.new()
	for i in HitErrorModel.CAPACITY + 5:
		m.add(float(i), Judgement.Type.GOOD, i)
	assert_eq(m.count(), HitErrorModel.CAPACITY)
	assert_almost(m.offset_at(0), 5.0, 0.001, "i più vecchi sono stati sovrascritti")
	assert_almost(m.offset_at(m.count() - 1), float(HitErrorModel.CAPACITY + 4), 0.001)
	m.clear()
	assert_eq(m.count(), 0)
