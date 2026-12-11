## Generatore di campioni sintetici dell'orologio audio (solo test, seed fisso, niente sleep).
##
## Simula quello che SongClock legge da Godot a ogni frame:
##   campione = posizione_nello_stream (a gradini di un blocco di mix) + tempo_dall_ultimo_mix × rate
##              + jitter gaussiano σ + picchi ±spike_ms con probabilità spike_prob
## La posizione avanza a gradini di block_ms (10–43 ms, come i buffer veri); il tempo dall'ultimo
## mix compensa il gradino, quindi il campione è "giusto in media" ma rumoroso.
## Il quarzo audio corre (1 + drift_ppm·1e-6) volte più veloce dell'orologio di sistema.
##
## run(filter) fa girare un filtro con l'API di ClockSmoother (reset/unfreeze/set_rate/
## feed_audio/time_at) e misura l'errore dell'USCITA rispetto al vero tempo audio, sia subito
## dopo ogni campione (lettura nel _process) sia a metà frame (eventi di input).
extends RefCounted

var fps: float = 60.0
var sigma_ms: float = 10.0
var block_ms: float = 21.33
var spike_ms: float = 25.0
var spike_prob: float = 0.1
var drift_ppm: float = 500.0
var rate: float = 1.0
var duration_s: float = 60.0
## Le statistiche partono da qui (prima c'è l'aggancio).
var warmup_s: float = 5.0
var seed: int = 1234
## Errore iniziale della stima (ms): il filtro parte da qui invece che dal vero tempo audio
## (es. latenza d'uscita stimata male all'avvio).
var start_error_ms: float = 0.0


func describe() -> String:
	return "%d Hz, σ %d ms, blocco %.1f ms, deriva %+d ppm, rate %.2f" % [
		roundi(fps), roundi(sigma_ms), block_ms, roundi(drift_ppm), rate]


## Restituisce { bias, p99, max_abs, monotonic, lock_s, errors: PackedFloat64Array, freq_ppm }.
## lock_s = istante dopo il quale la media mobile di 1 s dell'errore resta entro ±1 ms.
func run(filter: RefCounted) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var k_drift: float = 1.0 + drift_ppm * 1.0e-6
	var period_ms: float = 1000.0 / fps
	filter.call("set_rate", rate, 0)
	filter.call("unfreeze", 0)
	filter.call("reset", start_error_ms, 0)
	var errors := PackedFloat64Array()
	var err_times := PackedFloat64Array()
	var monotonic: bool = true
	var last_out: float = -INF
	var t: float = 0.0
	var end_ms: float = duration_s * 1000.0
	while t < end_ms:
		# frame con un po' di jitter di presentazione (±0,5 ms): l'istante del campione è noto
		t += period_ms + rng.randf_range(-0.5, 0.5)
		var sys_usec: int = int(t * 1000.0)
		# ultimo mix (in tempo reale) e posizione dello stream a quel mix
		var mix_ms: float = floorf(t / block_ms) * block_ms
		var pos_ms: float = mix_ms * rate * k_drift
		var since_mix_ms: float = t - mix_ms
		var sample: float = pos_ms + since_mix_ms * rate * k_drift
		sample += rng.randfn(0.0, sigma_ms) * rate
		if rng.randf() < spike_prob:
			sample += (spike_ms if rng.randf() < 0.5 else -spike_ms) * rate
		filter.call("feed_audio", sample, sys_usec)
		# lettura nel _process (poco dopo il campione) e a metà frame (input)
		for q in [rng.randf_range(0.1, 2.0), period_ms * 0.5]:
			var tq: float = t + float(q)
			var out: float = float(filter.call("time_at", int(tq * 1000.0)))
			if out < last_out:
				monotonic = false
			last_out = out
			errors.append((out - tq * rate * k_drift) / rate)  # in ms reali, come gli scarti dei giudizi
			err_times.append(tq)
	return _stats(errors, err_times, monotonic, filter)


func _stats(errors: PackedFloat64Array, times: PackedFloat64Array, monotonic: bool, filter: RefCounted) -> Dictionary:
	var used := PackedFloat64Array()
	var abs_used := PackedFloat64Array()
	var sum: float = 0.0
	var max_abs: float = 0.0
	for i in errors.size():
		if times[i] < warmup_s * 1000.0:
			continue
		used.append(errors[i])
		abs_used.append(absf(errors[i]))
		sum += errors[i]
		max_abs = maxf(max_abs, absf(errors[i]))
	abs_used.sort()
	var p99: float = abs_used[mini(abs_used.size() - 1, int(abs_used.size() * 0.99))] if not abs_used.is_empty() else 0.0
	# aggancio: ultima finestra di 1 s con media fuori da ±1 ms
	var lock_s: float = 0.0
	var win_start: float = 0.0
	var win_sum: float = 0.0
	var win_n: int = 0
	for i in errors.size():
		if times[i] - win_start >= 1000.0:
			if win_n > 0 and absf(win_sum / win_n) > 1.0:
				lock_s = (win_start + 1000.0) / 1000.0
			win_start = floorf(times[i] / 1000.0) * 1000.0
			win_sum = 0.0
			win_n = 0
		win_sum += errors[i]
		win_n += 1
	var freq: float = float(filter.call("frequency_correction_ppm")) if filter.has_method("frequency_correction_ppm") else 0.0
	return {
		"bias": sum / maxf(1.0, float(used.size())),
		"p99": p99,
		"max_abs": max_abs,
		"monotonic": monotonic,
		"lock_s": lock_s,
		"freq_ppm": freq,
	}
