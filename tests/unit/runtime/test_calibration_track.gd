## Test della traccia metronomo sintetizzata (CalibrationTrack).
extends TestCase


func _sample(wav: AudioStreamWAV, i: int) -> int:
	return wav.data.decode_s16(i * 2)


func test_formato_e_durata() -> void:
	var wav: AudioStreamWAV = CalibrationTrack.generate()
	assert_eq(wav.mix_rate, 48000)
	assert_false(wav.stereo, "mono")
	assert_eq(wav.format, AudioStreamWAV.FORMAT_16_BITS)
	assert_eq(wav.loop_mode, AudioStreamWAV.LOOP_DISABLED, "senza loop")
	assert_eq(wav.data.size(), 60 * 48000 * 2, "60 s esatti")
	assert_almost(wav.get_length(), 60.0, 0.001)


func test_click_esattamente_sui_battiti() -> void:
	var wav: AudioStreamWAV = CalibrationTrack.generate()
	# prima del primo battito (1000 ms = campione 48000) silenzio assoluto
	for i in range(47000, 48000):
		assert_eq(_sample(wav, i), 0)
	# il click parte a fase 0 nel campione del battito e sale subito
	assert_eq(_sample(wav, 48000), 0)
	assert_true(_sample(wav, 48001) > 0, "attacco immediato")
	assert_true(_sample(wav, 48000 + 24000 + 1) > 0, "secondo battito a 1500 ms")
	# tra i click (dopo 60 ms di coda) silenzio
	assert_eq(_sample(wav, 48000 + 4000), 0)


func test_accento_ogni_4_battiti() -> void:
	var wav: AudioStreamWAV = CalibrationTrack.generate()
	var peak_accent: int = 0
	var peak_normal: int = 0
	for i in 480:  # primi 10 ms di ogni click
		peak_accent = maxi(peak_accent, absi(_sample(wav, 48000 + i)))          # battito 0: accento
		peak_normal = maxi(peak_normal, absi(_sample(wav, 48000 + 24000 + i)))  # battito 1
	assert_true(peak_accent > peak_normal, "il primo battito della battuta è più forte")
	var peak_bar2: int = 0
	for i in 480:
		peak_bar2 = maxi(peak_bar2, absi(_sample(wav, 48000 + 4 * 24000 + i)))
	assert_eq(peak_bar2, peak_accent, "battito 4 = inizio della battuta successiva")
