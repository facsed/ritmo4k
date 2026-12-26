## Ritardo dell'uscita audio di Android: conti puri (la misura vera richiede un telefono).
extends TestCase


func test_ritardo_della_coda() -> void:
	# 8820 campioni consegnati e non ancora usciti = 200 ms; 10 ms fa → 190.
	assert_almost(DeviceLatency.queue_ms(20_000, 11_180, 0), 200.0, 0.001)
	assert_almost(DeviceLatency.queue_ms(20_000, 11_180, 10_000_000), 190.0, 0.001)


func test_stima_con_i_due_blocchi_di_godot() -> void:
	var s := PackedFloat64Array()
	for i: int in 20:
		s.append(150.0 + float(i % 3))
	assert_almost(DeviceLatency.estimate(s), 151.0 + 46.44, 0.01)


func test_stime_non_credibili() -> void:
	assert_eq(DeviceLatency.estimate(PackedFloat64Array([150.0, 150.0])), -1.0, "pochi campioni")
	var s := PackedFloat64Array()
	for i: int in 20:
		s.append(100.0 + 10.0 * i)
	assert_eq(DeviceLatency.estimate(s), -1.0, "troppo sparsi")
	s.fill(2000.0)
	assert_eq(DeviceLatency.estimate(s), -1.0, "fuori scala")


func test_offset_salvato_senza_il_ritardo() -> void:
	assert_eq(OffsetConfig.without_latency(250.0, 210.4), 40.0, "il totale resta quello trovato a mano")
	assert_eq(OffsetConfig.without_latency(0.0, 210.4), 0.0, "mai calibrato: niente da togliere")
