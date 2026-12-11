## Traccia metronomo sintetizzata in memoria per la calibrazione (niente file, niente asset).
##
## AudioStreamWAV mono 16 bit a 48 kHz, 120 BPM, 60 s, SENZA loop (così la posizione del player
## non torna mai a zero durante una fase). Click sinusoidale con inviluppo esponenziale (8 ms):
## 1200 Hz sul primo battito di ogni battuta (accento ogni 4), 880 Hz sugli altri.
## Il click comincia esattamente nel campione del battito (fase 0): l'attacco è l'istante del battito.
## I battiti sono quelli di CalibrationChart.beat_times_ms() (primo a 1000 ms).
## Si riproduce con lo stesso SongClock della partita: clock.load_stream(CalibrationTrack.generate()).
## Memoria: ~5,8 MB; rilasciare il riferimento all'uscita dalla schermata.
class_name CalibrationTrack
extends RefCounted

const MIX_RATE := 48000
const ACCENT_HZ := 1200.0
const BEAT_HZ := 880.0
const ENVELOPE_MS := 8.0
const CLICK_MS := 60.0
const ACCENT_GAIN := 0.8
const BEAT_GAIN := 0.55


static func generate(duration_ms: float = CalibrationChart.DURATION_MS,
		interval_ms: float = CalibrationChart.BEAT_INTERVAL_MS,
		first_beat_ms: float = CalibrationChart.FIRST_BEAT_MS,
		beats_per_bar: int = CalibrationChart.BEATS_PER_BAR,
		mix_rate: int = MIX_RATE) -> AudioStreamWAV:
	var total: int = int(round(duration_ms * mix_rate / 1000.0))
	var accent: PackedByteArray = _click(ACCENT_HZ, ACCENT_GAIN, mix_rate)
	var normal: PackedByteArray = _click(BEAT_HZ, BEAT_GAIN, mix_rate)
	var data := PackedByteArray()
	var written: int = 0  # campioni già scritti
	var beats: PackedFloat64Array = CalibrationChart.beat_times_ms(duration_ms, interval_ms, first_beat_ms)
	for i in beats.size():
		var start: int = int(round(beats[i] * mix_rate / 1000.0))
		data.append_array(_silence(start - written))
		written = start
		var click: PackedByteArray = accent if i % beats_per_bar == 0 else normal
		var room: int = mini(click.size() / 2, total - written)
		if i + 1 < beats.size():
			room = mini(room, int(round(beats[i + 1] * mix_rate / 1000.0)) - written)
		data.append_array(click.slice(0, room * 2))
		written += room
	data.append_array(_silence(total - written))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = mix_rate
	wav.stereo = false
	wav.loop_mode = AudioStreamWAV.LOOP_DISABLED
	wav.data = data
	return wav


## Click: sinusoide da fase 0 con inviluppo e^(−t/8 ms), in PCM 16 bit little endian.
static func _click(freq_hz: float, gain: float, mix_rate: int) -> PackedByteArray:
	var n: int = int(CLICK_MS * mix_rate / 1000.0)
	var out := PackedByteArray()
	out.resize(n * 2)
	for i in n:
		var t: float = float(i) / float(mix_rate)
		var v: float = gain * sin(TAU * freq_hz * t) * exp(-t * 1000.0 / ENVELOPE_MS)
		out.encode_s16(i * 2, int(clampf(v, -1.0, 1.0) * 32767.0))
	return out


static func _silence(samples: int) -> PackedByteArray:
	var z := PackedByteArray()
	if samples > 0:
		z.resize(samples * 2)  # resize riempie di zeri
	return z
