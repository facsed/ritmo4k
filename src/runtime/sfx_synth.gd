## Sintetizzatore degli effetti sonori: tutti i suoni del gioco sono generati da codice
## (originali, nessun campione esterno). Classe pura: restituisce AudioStreamWAV a 16 bit mono,
## a 48 kHz come il mixer del progetto (niente ricampionamento), senza silenzio iniziale.
class_name SfxSynth
extends RefCounted

const MIX_RATE := 48000
## Nomi di tutti i suoni (gli stessi accettati da Sfx.play()).
const NAMES: Array[String] = ["don", "kat", "don_big", "kat_big", "hit", "click", "ui_tap", "ui_back", "combo_break"]


## Genera il suono richiesto (null se il nome è sconosciuto).
static func make(sound_name: String) -> AudioStreamWAV:
	var s: PackedFloat32Array
	match sound_name:
		"don": s = _drum_center(0.30, 0.10, 0.85)
		"don_big": s = _mix(_drum_center(0.45, 0.16, 1.0), _drum_center_octave(0.45), 0.35)
		"kat": s = _drum_rim(0.16, 0.035, 0.75, 1850.0)
		"kat_big": s = _mix(_drum_rim(0.26, 0.06, 0.9, 1500.0), _drum_rim(0.26, 0.05, 0.6, 2600.0), 0.5)
		"hit": s = _tick(0.07, 1650.0, 0.55)
		"click": s = _metronome(0.05)
		"ui_tap": s = _blip(0.09, 880.0, 1320.0, 0.32)
		"ui_back": s = _blip(0.11, 660.0, 420.0, 0.32)
		"combo_break": s = _fall(0.38)
		"silence": s = PackedFloat32Array(); s.resize(MIX_RATE / 10)
		_: return null
	return to_wav(s)


## Converte campioni float (-1..1) in AudioStreamWAV 16 bit mono.
static func to_wav(samples: PackedFloat32Array) -> AudioStreamWAV:
	var data := PackedByteArray()
	data.resize(samples.size() * 2)
	for i in samples.size():
		data.encode_s16(i * 2, int(clampf(samples[i], -1.0, 1.0) * 32767.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = MIX_RATE
	w.stereo = false
	w.data = data
	return w


# ------------------------------------------------------------------ strumenti

## Centro del tamburo: sinusoide che scende di frequenza (colpo "pieno") + clic d'attacco.
static func _drum_center(dur: float, decay: float, amp: float) -> PackedFloat32Array:
	var n: int = int(dur * MIX_RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var phase: float = 0.0
	var lp: float = 0.0
	for i in n:
		var t: float = float(i) / MIX_RATE
		var f: float = 62.0 + 110.0 * exp(-t / 0.035)  # da ~170 Hz a ~62 Hz
		phase += TAU * f / MIX_RATE
		var body: float = sin(phase) * exp(-t / decay)
		lp += (rng.randf_range(-1.0, 1.0) - lp) * 0.15  # rumore filtrato (pelle colpita)
		var click: float = lp * exp(-t / 0.006) * 0.6
		out[i] = tanh((body + click) * 1.4) * amp
	return _finish(out)


## Strato un'ottava sopra per il colpo grande.
static func _drum_center_octave(dur: float) -> PackedFloat32Array:
	var n: int = int(dur * MIX_RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var phase: float = 0.0
	for i in n:
		var t: float = float(i) / MIX_RATE
		phase += TAU * (124.0 + 150.0 * exp(-t / 0.03)) / MIX_RATE
		out[i] = sin(phase) * exp(-t / 0.09)
	return out


## Bordo del tamburo: rumore acuto secco + due toni "legnosi".
static func _drum_rim(dur: float, decay: float, amp: float, tone: float) -> PackedFloat32Array:
	var n: int = int(dur * MIX_RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 23
	var prev_in: float = 0.0
	var hp: float = 0.0
	for i in n:
		var t: float = float(i) / MIX_RATE
		var x: float = rng.randf_range(-1.0, 1.0)
		hp = 0.82 * (hp + x - prev_in)  # passa-alto semplice
		prev_in = x
		var noise: float = hp * exp(-t / (decay * 0.5)) * 0.7
		var tones: float = (sin(TAU * tone * t) + 0.6 * sin(TAU * tone * 1.63 * t)) * exp(-t / decay) * 0.5
		out[i] = (noise + tones) * amp
	return _finish(out)


## Colpo 4K: tic breve e pulito.
static func _tick(dur: float, f: float, amp: float) -> PackedFloat32Array:
	var n: int = int(dur * MIX_RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 37
	for i in n:
		var t: float = float(i) / MIX_RATE
		var tone: float = sin(TAU * f * t) * exp(-t / 0.014)
		var noise: float = rng.randf_range(-1.0, 1.0) * exp(-t / 0.004) * 0.35
		out[i] = (tone + noise) * amp
	return _finish(out)


## Click del metronomo (calibrazione): due toni acuti cortissimi.
static func _metronome(dur: float) -> PackedFloat32Array:
	var n: int = int(dur * MIX_RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	for i in n:
		var t: float = float(i) / MIX_RATE
		out[i] = (sin(TAU * 2100.0 * t) * 0.6 + sin(TAU * 1050.0 * t) * 0.4) * exp(-t / 0.009) * 0.8
	return _finish(out)


## Suono dell'interfaccia: breve glissando con attacco morbido.
static func _blip(dur: float, f0: float, f1: float, amp: float) -> PackedFloat32Array:
	var n: int = int(dur * MIX_RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var phase: float = 0.0
	for i in n:
		var t: float = float(i) / MIX_RATE
		var f: float = lerpf(f0, f1, minf(1.0, t / (dur * 0.5)))
		phase += TAU * f / MIX_RATE
		var env: float = minf(1.0, t / 0.003) * exp(-t / (dur * 0.35))
		out[i] = (sin(phase) + 0.25 * sin(phase * 2.0)) * env * amp
	return _finish(out)


## Combo persa: tono armonico che cade verso il grave.
static func _fall(dur: float) -> PackedFloat32Array:
	var n: int = int(dur * MIX_RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var phase: float = 0.0
	for i in n:
		var t: float = float(i) / MIX_RATE
		var f: float = 110.0 + 330.0 * exp(-t / 0.12)
		phase += TAU * f / MIX_RATE
		var v: float = sin(phase) + 0.5 * sin(phase * 2.0) + 0.33 * sin(phase * 3.0)
		out[i] = v * minf(1.0, t / 0.004) * exp(-t / 0.13) * 0.32
	return _finish(out)


static func _mix(a: PackedFloat32Array, b: PackedFloat32Array, b_gain: float) -> PackedFloat32Array:
	var out: PackedFloat32Array = a.duplicate()
	for i in mini(a.size(), b.size()):
		out[i] = clampf(a[i] + b[i] * b_gain, -1.0, 1.0)
	return _finish(out)


## Dissolvenza finale di 5 ms (evita il "clic" quando il suono si interrompe).
static func _finish(s: PackedFloat32Array) -> PackedFloat32Array:
	var fade: int = mini(s.size(), MIX_RATE / 200)
	for k in fade:
		s[s.size() - 1 - k] *= float(k) / fade
	return s
