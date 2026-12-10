## Test dei suoni sintetizzati: esistono tutti, sono brevi e partono subito (niente silenzio iniziale).
extends TestCase


func test_tutti_i_suoni_generati() -> void:
	for n in SfxSynth.NAMES:
		var w: AudioStreamWAV = SfxSynth.make(n)
		assert_not_null(w, n)
		if w == null:
			continue
		assert_eq(w.format, AudioStreamWAV.FORMAT_16_BITS, n)
		assert_eq(w.mix_rate, SfxSynth.MIX_RATE, n)
		var secs: float = w.data.size() / 2.0 / SfxSynth.MIX_RATE
		assert_true(secs > 0.02 and secs < 0.6, "%s dura %.3f s" % [n, secs])


func test_nome_sconosciuto() -> void:
	assert_null(SfxSynth.make("inesistente"))


func test_niente_silenzio_iniziale() -> void:
	for n in SfxSynth.NAMES:
		var d: PackedByteArray = SfxSynth.make(n).data
		var picco: int = 0
		for i in range(0, mini(d.size(), 2 * 96), 2):  # primi 2 ms
			picco = maxi(picco, absi(d.decode_s16(i)))
		assert_true(picco > 300, "%s deve suonare entro 2 ms (picco %d)" % [n, picco])


func test_suoni_deterministici() -> void:
	assert_eq(SfxSynth.make("kat").data, SfxSynth.make("kat").data, "stesso seed, stesso suono")
