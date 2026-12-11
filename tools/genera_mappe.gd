## Genera le 4 mappe di riferimento (con audio WAV sintetizzato, originale) in res://songs/.
##   godot --headless --path <progetto> --script res://tools/genera_mappe.gd
## Deterministico: stesso risultato a ogni esecuzione (RNG con seed fisso).
##
## Mappe:
##   ritmo_corrente_170  4K stream (1/4 a 170 BPM, jump/hand/quad)
##   ritmo_tenute_140    4K note lunghe dense (accordi di LN, LN corte, rilasci sui beat)
##   ritmo_tamburo_160   Tamburo con note grandi, rulli (anche con SV diverso), girandole, Kiai
##   ritmo_cambi_bpm     4K con cambi di BPM, cambi di velocità (SV) e Kiai
## Audio: 22050 Hz mono 16 bit; ogni nota ha il suo suono esattamente all'istante della nota.
extends SceneTree

const SR := 22050
const ROOT := "res://songs"
const COL_X: Array[int] = [64, 192, 320, 448]
## Frequenze per colonna (Do, Mi, Sol, Do acuto).
const COL_FREQ: Array[float] = [523.25, 659.25, 783.99, 1046.5]


func _init() -> void:
	_corrente()
	_tenute()
	_tamburo()
	_cambi_bpm()
	print("Mappe generate in ", ProjectSettings.globalize_path(ROOT))
	quit(0)


# ================================================================== 4K stream

func _corrente() -> void:
	var bpm: float = 170.0
	var beat: float = 60000.0 / bpm
	var t0: float = 1000.0
	var rng := RandomNumberGenerator.new()
	rng.seed = 1701
	var notes: Array = []  # [t_ms, col, end_ms(-1)]
	var q: float = beat / 4.0
	var b: int = 0
	# intro: 2 battute a semiminime
	for i in 8:
		notes.append([t0 + i * beat, [0, 1, 2, 3, 3, 2, 1, 0][i], -1])
	b = 8
	# stream a rulli e trilli (8 battute)
	var roll: Array[int] = [0, 1, 2, 3, 2, 1, 0, 1, 3, 2, 1, 2, 0, 3, 1, 2]
	for i in 8 * 16:
		var t: float = t0 + b * beat + i * q
		notes.append([t, roll[i % roll.size()], -1])
	b += 32
	# jumpstream: un accordo da 2 su ogni beat, hand ogni battuta, quad a fine frase (8 battute)
	var prev: int = -1
	for i in 8 * 16:
		var t: float = t0 + b * beat + i * q
		var cols: Array[int] = []
		if i % 16 == 0 and i > 0 and (i / 16) % 4 == 0:
			cols = [0, 1, 2, 3]
		elif i % 16 == 0:
			cols = _pick(rng, 3, prev)
		elif i % 4 == 0:
			cols = _pick(rng, 2, prev)
		else:
			cols = _pick(rng, 1, prev)
		for c in cols:
			notes.append([t, c, -1])
		prev = cols[0]
	b += 32
	# ripresa: trilli su due colonne alternate (4 battute), per arrivare oltre i 30 s
	for i in 4 * 16:
		var pair: Array = [0, 3] if (i / 16) % 2 == 0 else [1, 2]
		notes.append([t0 + b * beat + i * q, pair[i % 2], -1])
	b += 16
	# chiusura: stream veloce e quad finale
	for i in 16:
		notes.append([t0 + b * beat + i * q, [0, 2, 1, 3][i % 4], -1])
	b += 4
	for c in 4:
		notes.append([t0 + b * beat, c, -1])
	var timing: Array = [[t0, beat, 4, true, false, 1.0]]
	var fine: float = t0 + (b + 4) * beat
	_write_mania("ritmo_corrente_170", "Corrente veloce", "Stream", 8.0, 7.0, timing, notes, t0 + 40 * beat)
	var audio := _Synth.new(fine + 1500.0)
	_beat_kicks(audio, timing, t0, fine, 0.35)
	for n in notes:
		audio.pluck(n[0], COL_FREQ[n[1]], 0.30, 110.0)
	audio.save_wav(ROOT.path_join("ritmo_corrente_170/ritmo_corrente_170.wav"))


func _pick(rng: RandomNumberGenerator, count: int, avoid: int) -> Array[int]:
	var cols: Array[int] = [0, 1, 2, 3]
	# niente "jack" sulla prima colonna rispetto alla nota precedente
	for i in range(3, 0, -1):
		var j: int = rng.randi_range(0, i)
		var tmp: int = cols[i]
		cols[i] = cols[j]
		cols[j] = tmp
	if cols[0] == avoid:
		cols.reverse()
	var out: Array[int] = cols.slice(0, count)
	return out


# ================================================================== 4K note lunghe

func _tenute() -> void:
	var bpm: float = 140.0
	var beat: float = 60000.0 / bpm
	var t0: float = 800.0
	var notes: Array = []
	var bar: int = 0
	# 1) LN lunghe alternate che si sovrappongono (4 battute)
	for i in 16:
		var c: int = i % 4
		var t: float = t0 + i * beat
		notes.append([t, c, t + beat * 1.5])
	bar += 4
	# 2) accordi di LN da 2 e note singole sopra (4 battute)
	for i in 8:
		var t: float = t0 + bar * 4 * beat + i * 2 * beat
		var pair: Array = [0, 3] if i % 2 == 0 else [1, 2]
		for c in pair:
			notes.append([t, c, t + beat * 1.75])
		var other: Array = [1, 2] if i % 2 == 0 else [0, 3]
		notes.append([t + beat * 0.5, other[0], -1])
		notes.append([t + beat * 1.0, other[1], -1])
		notes.append([t + beat * 1.5, other[0], -1])
	bar += 4
	# 3) LN corte a 1/2 con rilascio sul beat successivo ("inverse" leggero) (4 battute)
	for i in 32:
		var t: float = t0 + bar * 4 * beat + i * beat / 2.0
		notes.append([t, [0, 2, 1, 3][i % 4], t + beat / 4.0])
	bar += 4
	# 4) LN lunghissima in colonna 0 con stream sulle altre (4 battute)
	var ts: float = t0 + bar * 4 * beat
	notes.append([ts, 0, ts + 16 * beat - beat / 2.0])
	for i in 64:
		notes.append([ts + i * beat / 4.0, [1, 2, 3, 2][i % 4], -1])
	bar += 4
	# 4b) scala di LN a 1/2 beat che si accavallano su tutte le colonne (4 battute)
	for i in 32:
		var t: float = t0 + bar * 4 * beat + i * beat / 2.0
		notes.append([t, i % 4, t + beat * 1.25])
	bar += 4
	# 5) accordo finale di 4 LN
	var tf: float = t0 + bar * 4 * beat
	for c in 4:
		notes.append([tf, c, tf + 2 * beat])
	var timing: Array = [[t0, beat, 4, true, false, 1.0]]
	var fine: float = tf + 3 * beat
	_write_mania("ritmo_tenute_140", "Tenute dense", "Note lunghe", 7.5, 6.0, timing, notes, t0 + 8 * 4 * beat)
	var audio := _Synth.new(fine + 1500.0)
	_beat_kicks(audio, timing, t0, fine, 0.3)
	for n in notes:
		if n[2] > 0:
			audio.hold_tone(n[0], n[2] - n[0], COL_FREQ[n[1]] / 2.0, 0.16)
			audio.pluck(n[0], COL_FREQ[n[1]], 0.25, 90.0)
			audio.pluck(n[2], COL_FREQ[n[1]] * 1.5, 0.10, 60.0)
		else:
			audio.pluck(n[0], COL_FREQ[n[1]], 0.28, 100.0)
	audio.save_wav(ROOT.path_join("ritmo_tenute_140/ritmo_tenute_140.wav"))


# ================================================================== Tamburo

func _tamburo() -> void:
	var bpm: float = 160.0
	var beat: float = 60000.0 / bpm
	var t0: float = 1200.0
	var sm: float = 1.4
	# oggetti: {kind: "hit"/"roll"/"swell", t, kat, big, end, length, sv}
	var objs: Array = []
	var beat_i: float = 0.0
	# frase 1: semiminime e crome, nota grande a fine frase (4 battute)
	var p1: Array = ["d", "k", "d", "d", "k", "d", "k", "k"]
	for i in 15:
		objs.append({"kind": "hit", "t": t0 + i * beat, "kat": p1[i % p1.size()] == "k", "big": false})
	objs.append({"kind": "hit", "t": t0 + 15 * beat, "kat": false, "big": true})
	beat_i = 16.0
	# frase 2: 1/4 con cambi colore (4 battute)
	var p2: String = "dkdd kddk dkkd kdkd "
	var k: int = 0
	for i in 64:
		var ch: String = p2[k % p2.length()]
		k += 1
		if ch == " ":
			continue
		objs.append({"kind": "hit", "t": t0 + (beat_i + i / 4.0) * beat, "kat": ch == "k", "big": false})
	beat_i += 16.0
	# rullo di 2 beat (SV 1) + nota grande bordo
	objs.append({"kind": "roll", "t": t0 + beat_i * beat, "beats": 2.0, "big": false, "sv": 1.0})
	beat_i += 3.0
	objs.append({"kind": "hit", "t": t0 + beat_i * beat, "kat": true, "big": true})
	beat_i += 1.0
	# girandola di 3 beat
	objs.append({"kind": "swell", "t": t0 + beat_i * beat, "end": t0 + (beat_i + 3.0) * beat})
	beat_i += 4.0
	# Kiai: frase con note grandi e un rullo grande con SV 1,5 (8 battute)
	var kiai_start: float = t0 + beat_i * beat
	for i in 24:
		var big: bool = i % 8 == 7
		objs.append({"kind": "hit", "t": t0 + (beat_i + i * 0.5) * beat, "kat": (i / 2) % 2 == 1, "big": big})
	beat_i += 12.0
	objs.append({"kind": "roll", "t": t0 + beat_i * beat, "beats": 3.0, "big": true, "sv": 1.5})
	beat_i += 4.0
	for i in 16:
		objs.append({"kind": "hit", "t": t0 + (beat_i + i * 0.25) * beat, "kat": i % 3 == 0, "big": false})
	beat_i += 4.0
	objs.append({"kind": "hit", "t": t0 + beat_i * beat, "kat": false, "big": true})
	beat_i += 2.0
	var kiai_end: float = t0 + beat_i * beat
	# dopo il Kiai: crome con gruppi di colore (4 battute) e un rullo piccolo di 2 beat
	var p3: String = "ddkdkkdk"
	for i in 32:
		objs.append({"kind": "hit", "t": t0 + (beat_i + i * 0.5) * beat, "kat": p3[i % p3.length()] == "k", "big": false})
	beat_i += 16.0
	objs.append({"kind": "roll", "t": t0 + beat_i * beat, "beats": 2.0, "big": false, "sv": 1.0})
	beat_i += 3.0
	# finale: girandola corta e due note grandi
	objs.append({"kind": "swell", "t": t0 + beat_i * beat, "end": t0 + (beat_i + 2.0) * beat})
	beat_i += 3.0
	objs.append({"kind": "hit", "t": t0 + beat_i * beat, "kat": true, "big": true})
	objs.append({"kind": "hit", "t": t0 + (beat_i + 1.0) * beat, "kat": false, "big": true})
	var fine: float = t0 + (beat_i + 3.0) * beat

	# timing: rosso, verde SV 1,5 durante il rullo grande, Kiai on/off
	var timing: Array = [[t0, beat, 4, true, false, 1.0], [kiai_start, -100.0, 4, false, true, 1.0]]
	for o in objs:
		if o["kind"] == "roll" and o["sv"] != 1.0:
			timing.append([o["t"], -100.0 / o["sv"], 4, false, true, o["sv"]])
			timing.append([o["t"] + o["beats"] * beat, -100.0, 4, false, true, 1.0])
	timing.append([kiai_end, -100.0, 4, false, false, 1.0])
	timing.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])

	var lines: PackedStringArray = []
	for o in objs:
		var t: int = roundi(o["t"])
		match o["kind"]:
			"hit":
				var hs: int = (8 if o["kat"] else 0) | (4 if o["big"] else 0)
				lines.append("256,192,%d,1,%d,0:0:0:0:" % [t, hs])
			"roll":
				# length = beats × SliderMultiplier × 100 × SV  (durata = length / (SM×100×SV) × beat)
				var length: float = o["beats"] * sm * 100.0 * o["sv"]
				lines.append("256,192,%d,2,%d,L|456:192,1,%s" % [t, 4 if o["big"] else 0, str(length)])
			"swell":
				lines.append("256,192,%d,12,0,%d,0:0:0:0:" % [t, roundi(o["end"])])
	var text: String = _header("ritmo_tamburo_160.wav", roundi(kiai_start), 1, "Tamburo in festa", "Tamburo", 6.0, 2.0, 6.0, sm, 1.0)
	text += _timing_text(timing) + "\n[HitObjects]\n" + "\n".join(lines) + "\n"
	_save_text(ROOT.path_join("ritmo_tamburo_160/ritmo_tamburo_160_tamburo.osu"), text)

	# audio: ricavo i tick dei rulli con la stessa funzione del parser
	var audio := _Synth.new(fine + 1500.0)
	audio.pad(kiai_start, kiai_end - kiai_start, [220.0, 277.18, 329.63], 0.05)
	for o in objs:
		match o["kind"]:
			"hit":
				var amp: float = 0.55 if o["big"] else 0.38
				if o["kat"]:
					audio.rim(o["t"], amp)
				else:
					audio.drum(o["t"], amp)
				if o["big"]:
					audio.pluck(o["t"], 880.0 if o["kat"] else 440.0, 0.12, 200.0)
			"roll":
				var dur: float = o["beats"] * beat
				var ticks: PackedInt32Array = OsuParser.drumroll_ticks(roundi(o["t"]), roundi(o["t"]) + int(dur), beat, 1.0)
				for tk in ticks:
					audio.tap(tk, 0.22 if o["big"] else 0.16)
			"swell":
				audio.sweep(o["t"], o["end"] - o["t"], 300.0, 900.0, 0.12)
	audio.save_wav(ROOT.path_join("ritmo_tamburo_160/ritmo_tamburo_160.wav"))


# ================================================================== 4K cambi BPM / SV / Kiai

func _cambi_bpm() -> void:
	var t0: float = 1000.0
	# sezioni: [bpm, beats, sv, kiai, divisione (note per beat)]
	var sections: Array = [
		[120.0, 16, 1.0, false, 1],
		[180.0, 24, 0.75, false, 2],
		[180.0, 16, 1.5, true, 4],
		[90.0, 12, 2.0, false, 2],
		[150.0, 16, 0.5, true, 2],
		[150.0, 8, 1.0, false, 1],
	]
	var timing: Array = []
	var notes: Array = []
	var t: float = t0
	var prev_bpm: float = -1.0
	var kiai_spans: Array = []
	var n: int = 0
	for s in sections:
		var beat: float = 60000.0 / s[0]
		if s[0] != prev_bpm:
			timing.append([t, beat, 4, true, s[3], 1.0])
			prev_bpm = s[0]
		timing.append([t, -100.0 / s[2], 4, false, s[3], s[2]])
		if s[3]:
			kiai_spans.append([t, t + s[1] * beat])
		var steps: int = s[1] * s[4]
		for i in steps:
			var tt: float = t + i * beat / s[4]
			var c: int = [0, 1, 2, 3, 2, 1][n % 6]
			n += 1
			# una nota lunga ogni 8 nelle sezioni lente
			if s[4] <= 2 and i % 8 == 4 and i + 2 < steps:
				notes.append([tt, (c + 2) % 4, tt + beat])
			elif i % 8 == 0:
				notes.append([tt, c, -1])
				notes.append([tt, (c + 2) % 4, -1])
			else:
				notes.append([tt, c, -1])
		t += s[1] * beat
	# evita che una nota cada dentro una nota lunga della stessa colonna
	notes = _remove_overlaps(notes)
	var fine: float = t + 1000.0
	_write_mania("ritmo_cambi_bpm", "Cambi di passo", "Cambi", 7.0, 6.5, timing, notes, roundi(t0 + 40.0 * 500.0))
	var audio := _Synth.new(fine + 1500.0)
	for span in kiai_spans:
		audio.pad(span[0], span[1] - span[0], [261.63, 329.63, 392.0], 0.05)
	# un colpo di cassa su ogni beat, seguendo i cambi di BPM
	_beat_kicks(audio, timing, t0, t, 0.35)
	for nn in notes:
		if nn[2] > 0:
			audio.hold_tone(nn[0], nn[2] - nn[0], COL_FREQ[nn[1]] / 2.0, 0.14)
		audio.pluck(nn[0], COL_FREQ[nn[1]], 0.28, 100.0)
	audio.save_wav(ROOT.path_join("ritmo_cambi_bpm/ritmo_cambi_bpm.wav"))


func _remove_overlaps(notes: Array) -> Array:
	notes.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0] or (a[0] == b[0] and a[1] < b[1]))
	var busy_until: Array[float] = [-1.0, -1.0, -1.0, -1.0]
	var out: Array = []
	for nt in notes:
		if nt[0] <= busy_until[nt[1]] + 1.0:
			continue
		out.append(nt)
		busy_until[nt[1]] = nt[2] if nt[2] > 0 else nt[0]
	return out


# ================================================================== scrittura .osu

func _write_mania(folder: String, title: String, version: String, od: float, hp: float, timing: Array, notes: Array, preview: float) -> void:
	notes = _remove_overlaps(notes)
	var lines: PackedStringArray = []
	for nt in notes:
		var t: int = roundi(nt[0])
		if nt[2] > 0:
			lines.append("%d,192,%d,128,0,%d:0:0:0:0:" % [COL_X[nt[1]], t, roundi(nt[2])])
		else:
			lines.append("%d,192,%d,1,0,0:0:0:0:" % [COL_X[nt[1]], t])
	var text: String = _header(folder + ".wav", roundi(preview), 3, title, version, hp, 4.0, od, 1.4, 1.0)
	text += _timing_text(timing) + "\n[HitObjects]\n" + "\n".join(lines) + "\n"
	_save_text(ROOT.path_join(folder).path_join("%s_%s.osu" % [folder, version.to_lower().replace(" ", "_")]), text)


func _header(audio: String, preview: int, mode: int, title: String, version: String, hp: float, cs: float, od: float, sm: float, tick: float) -> String:
	return """osu file format v14

[General]
AudioFilename: %s
AudioLeadIn: 0
PreviewTime: %d
Mode: %d

[Metadata]
Title:%s
TitleUnicode:%s
Artist:Ritmo4K
ArtistUnicode:Ritmo4K
Creator:genera_mappe.gd
Version:%s
Source:Ritmo4K
Tags:riferimento test sintetico
BeatmapID:0
BeatmapSetID:-1

[Difficulty]
HPDrainRate:%s
CircleSize:%s
OverallDifficulty:%s
ApproachRate:5
SliderMultiplier:%s
SliderTickRate:%s

[Events]
//Background and Video events
//Break Periods

""" % [audio, preview, mode, title, title, version, str(hp), str(cs), str(od), str(sm), str(tick)]


## timing: [time, beat_length, meter, uninherited, kiai, sv]
func _timing_text(timing: Array) -> String:
	var out: String = "[TimingPoints]\n"
	for tp in timing:
		out += "%s,%s,%d,1,0,70,%d,%d\n" % [str(snappedf(tp[0], 0.001)), str(snappedf(tp[1], 0.000001)), tp[2], 1 if tp[3] else 0, 1 if tp[4] else 0]
	return out


func _save_text(path: String, text: String) -> void:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(text)
	f.close()
	print("  scritto ", path)


## Una cassa su ogni beat, seguendo i punti rossi.
func _beat_kicks(audio: _Synth, timing: Array, from_ms: float, to_ms: float, amp: float) -> void:
	var reds: Array = []
	for tp in timing:
		if tp[3]:
			reds.append(tp)
	for i in reds.size():
		var start: float = maxf(from_ms, reds[i][0])
		var stop: float = reds[i + 1][0] if i + 1 < reds.size() else to_ms
		var tb: float = start
		var k: int = 0
		while tb < stop - 1.0:
			audio.kick(tb, amp if k % 4 == 0 else amp * 0.6)
			k += 1
			tb = start + k * reds[i][1]


# ================================================================== sintetizzatore

class _Synth:
	var buf: PackedFloat32Array = PackedFloat32Array()
	var rng := RandomNumberGenerator.new()

	func _init(length_ms: float) -> void:
		buf.resize(int(length_ms / 1000.0 * SR) + 1)
		rng.seed = 4242

	func _idx(t_ms: float) -> int:
		return int(round(t_ms / 1000.0 * SR))

	## Nota pizzicata: sinusoide con armonica e decadimento esponenziale.
	func pluck(t_ms: float, freq: float, amp: float, dur_ms: float) -> void:
		var i0: int = _idx(t_ms)
		var n: int = int(dur_ms / 1000.0 * SR)
		for i in n:
			var k: int = i0 + i
			if k < 0 or k >= buf.size():
				continue
			var tt: float = float(i) / SR
			var env: float = exp(-tt * 1000.0 / (dur_ms * 0.35)) * minf(1.0, i / 40.0)
			buf[k] += amp * env * (sin(TAU * freq * tt) + 0.3 * sin(TAU * freq * 2.0 * tt))

	## Cassa: sinusoide che scende da 150 a 50 Hz.
	func kick(t_ms: float, amp: float) -> void:
		var i0: int = _idx(t_ms)
		var n: int = int(0.14 * SR)
		var phase: float = 0.0
		for i in n:
			var k: int = i0 + i
			if k < 0 or k >= buf.size():
				continue
			var tt: float = float(i) / SR
			var f: float = 50.0 + 100.0 * exp(-tt * 30.0)
			phase += TAU * f / SR
			buf[k] += amp * exp(-tt * 22.0) * sin(phase) * minf(1.0, i / 20.0)

	## Colpo al centro: tamburo grave.
	func drum(t_ms: float, amp: float) -> void:
		var i0: int = _idx(t_ms)
		var n: int = int(0.22 * SR)
		var phase: float = 0.0
		for i in n:
			var k: int = i0 + i
			if k < 0 or k >= buf.size():
				continue
			var tt: float = float(i) / SR
			var f: float = 95.0 + 80.0 * exp(-tt * 25.0)
			phase += TAU * f / SR
			buf[k] += amp * exp(-tt * 14.0) * (sin(phase) + 0.25 * sin(phase * 2.7)) * minf(1.0, i / 20.0)

	## Colpo sul bordo: clic secco (rumore filtrato + tono acuto).
	func rim(t_ms: float, amp: float) -> void:
		var i0: int = _idx(t_ms)
		var n: int = int(0.09 * SR)
		var prev: float = 0.0
		for i in n:
			var k: int = i0 + i
			if k < 0 or k >= buf.size():
				continue
			var tt: float = float(i) / SR
			var noise: float = rng.randf_range(-1.0, 1.0)
			var hp: float = noise - prev
			prev = noise
			buf[k] += amp * exp(-tt * 45.0) * (0.45 * hp + 0.8 * sin(TAU * 1760.0 * tt)) * minf(1.0, i / 10.0)

	## Tocco leggero (tick dei rulli).
	func tap(t_ms: float, amp: float) -> void:
		pluck(t_ms, 1318.5, amp, 45.0)

	## Suono tenuto (note lunghe): sinusoide con attacco e rilascio morbidi.
	func hold_tone(t_ms: float, dur_ms: float, freq: float, amp: float) -> void:
		var i0: int = _idx(t_ms)
		var n: int = int(dur_ms / 1000.0 * SR)
		var fade: float = 0.015 * SR
		for i in n:
			var k: int = i0 + i
			if k < 0 or k >= buf.size():
				continue
			var tt: float = float(i) / SR
			var env: float = minf(1.0, minf(i / fade, (n - i) / fade))
			buf[k] += amp * env * (sin(TAU * freq * tt) + 0.2 * sin(TAU * freq * 3.0 * tt))

	## Glissando (girandole): da f0 a f1 in dur_ms.
	func sweep(t_ms: float, dur_ms: float, f0: float, f1: float, amp: float) -> void:
		var i0: int = _idx(t_ms)
		var n: int = int(dur_ms / 1000.0 * SR)
		var phase: float = 0.0
		var fade: float = 0.02 * SR
		for i in n:
			var k: int = i0 + i
			if k < 0 or k >= buf.size():
				continue
			var f: float = lerpf(f0, f1, float(i) / n)
			phase += TAU * f / SR
			var env: float = minf(1.0, minf(i / fade, (n - i) / fade))
			buf[k] += amp * env * sin(phase)

	## Accordo di sottofondo (Kiai).
	func pad(t_ms: float, dur_ms: float, freqs: Array, amp: float) -> void:
		var i0: int = _idx(t_ms)
		var n: int = int(dur_ms / 1000.0 * SR)
		var fade: float = 0.25 * SR
		for i in n:
			var k: int = i0 + i
			if k < 0 or k >= buf.size():
				continue
			var tt: float = float(i) / SR
			var env: float = minf(1.0, minf(i / fade, (n - i) / fade))
			var s: float = 0.0
			for f in freqs:
				s += sin(TAU * f * tt)
			buf[k] += amp * env * s

	## Normalizza e salva come WAV PCM 16 bit mono.
	func save_wav(path: String) -> void:
		var peak: float = 0.0001
		for v in buf:
			peak = maxf(peak, absf(v))
		var gain: float = 0.9 / peak
		var data := PackedByteArray()
		data.resize(buf.size() * 2)
		for i in buf.size():
			data.encode_s16(i * 2, int(clampf(buf[i] * gain, -1.0, 1.0) * 32767.0))
		var f := FileAccess.open(path, FileAccess.WRITE)
		f.store_buffer("RIFF".to_ascii_buffer())
		f.store_32(36 + data.size())
		f.store_buffer("WAVEfmt ".to_ascii_buffer())
		f.store_32(16)
		f.store_16(1)        # PCM
		f.store_16(1)        # mono
		f.store_32(SR)
		f.store_32(SR * 2)   # byte al secondo
		f.store_16(2)        # byte per campione
		f.store_16(16)       # bit
		f.store_buffer("data".to_ascii_buffer())
		f.store_32(data.size())
		f.store_buffer(data)
		f.close()
		print("  scritto ", path, " (", data.size() / 1024, " KB)")
