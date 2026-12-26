## Obiettivo dichiarato ad Android e comportamento fuori da Android.
extends TestCase


func test_obiettivo_per_frequenza() -> void:
	assert_eq(GameThread.target_nsec(120.0), 2777777, "un terzo di 8,33 ms")
	assert_eq(GameThread.target_nsec(60.0), 5555555)
	assert_eq(GameThread.target_nsec(0.0), GameThread.target_nsec(30.0), "frequenza ignota")


func test_fuori_da_android_non_misura() -> void:
	assert_almost(GameThread.cpu_ms(), -1.0, 0.0001)
