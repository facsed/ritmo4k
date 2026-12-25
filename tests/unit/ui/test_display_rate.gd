## Scelta della frequenza dello schermo da chiedere ad Android.
extends TestCase


func test_frequenza_piu_alta_alla_stessa_risoluzione() -> void:
	var now := Vector3(1080, 2400, 60)
	var modes: Array[Vector3] = [now, Vector3(1080, 2400, 120), Vector3(1080, 2400, 90), Vector3(720, 1600, 144)]
	assert_almost(DisplayRate.best_rate(modes, now), 120.0, 0.001, "mai cambiando risoluzione")


func test_schermo_a_60() -> void:
	var now := Vector3(720, 1640, 60)
	assert_almost(DisplayRate.best_rate([now] as Array[Vector3], now), 60.0, 0.001, "unico modo")
	assert_almost(DisplayRate.best_rate([] as Array[Vector3], now), 60.0, 0.001, "nessun modo letto")
