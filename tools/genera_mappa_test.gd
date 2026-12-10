## Genera una mappa di prova (.osu) con il suo audio sintetizzato (.wav).
## Ogni nota della mappa ha un suono nell'audio, così si sente subito
## se le note arrivano sulla linea in orario.
##
## Si lancia da terminale, nella cartella del progetto:
##   godot --headless --script res://tools/genera_mappa_test.gd
extends SceneTree

const CARTELLA := "res://maps/test"
const NOME_AUDIO := "prova_120bpm.wav"
const FREQ_CAMPIONAMENTO := 44100
const BPM := 120.0
const BEAT_MS := 60000.0 / BPM
const DURATA_S := 62.0
## x da scrivere nel .osu per ogni colonna (centro della colonna su 512).
const X_COLONNA := [64, 192, 320, 448]
## Nota musicale di ogni colonna (Do, Mi, Sol, Do acuto).
const FREQ_COLONNA := [523.25, 659.25, 783.99, 1046.5]

var _rng := RandomNumberGenerator.new()


func _init() -> void:
	_rng.seed = 42
	DirAccess.make_dir_recursive_absolute(CARTELLA)

	var note: Array = _genera_note()  # Array di [tempo_ms, colonna, fine_ms]
	_scrivi_osu(CARTELLA.path_join("prova_120bpm_normale.osu"), "Normale", note)
	# Versione facile: solo le note sul beat, una per tempo.
	var facili: Array = []
	var ultimo_tempo: int = -1
	for n in note:
		if int(n[0]) % int(BEAT_MS) == 0 and n[0] != ultimo_tempo and n[2] < 0:
			facili.append(n)
			ultimo_tempo = n[0]
	_scrivi_osu(CARTELLA.path_join("prova_120bpm_facile.osu"), "Facile", facili)

	_scrivi_wav(CARTELLA.path_join(NOME_AUDIO), note)
	print("Generate %d note (normale) e %d (facile)" % [note.size(), facili.size()])
	quit()


# ---------------------------------------------------------------------------
# Mappa
# ---------------------------------------------------------------------------

func _genera_note() -> Array:
	var note: Array = []
	var libera_da: Array = [0, 0, 0, 0]  # una colonna è occupata durante una nota lunga

	var aggiungi := func(beat: float, colonna: int, durata_beat: float = 0.0) -> bool:
		var t: int = roundi(beat * BEAT_MS)
		if t < libera_da[colonna]:
			return false
		var fine: int = -1
		if durata_beat > 0.0:
			fine = roundi((beat + durata_beat) * BEAT_MS)
		note.append([t, colonna, fine])
		libera_da[colonna] = (fine if fine > 0 else t) + 1
		return true

	# A) battute 4-19: una nota per beat, a scaletta
	var scala := [0, 1, 2, 3, 3, 2, 1, 0]
	for b in range(4, 20):
		aggiungi.call(b, scala[b % 8])

	# B) 20-51: ottavi, con un accordo ogni 4 beat
	var precedente: int = 0
	for i in range(40, 104):
		var beat: float = i / 2.0
		var c: int = (precedente + _rng.randi_range(1, 3)) % 4
		aggiungi.call(beat, c)
		if i % 8 == 0:
			aggiungi.call(beat, (c + 2) % 4)
		precedente = c

	# C) 52-67: note lunghe di un beat alternate, con tocchi sui controtempi
	for b in range(52, 68):
		var lunga: int = [0, 3, 1, 2][b % 4]
		aggiungi.call(b, lunga, 0.75)
		aggiungi.call(b + 0.5, (lunga + 2) % 4)

	# D) 68-99: ottavi con brevi trilli a sedicesimi
	precedente = 0
	for i in range(68 * 2, 100 * 2):
		var beat: float = i / 2.0
		var c: int = (precedente + _rng.randi_range(1, 3)) % 4
		aggiungi.call(beat, c)
		if i % 8 == 6:
			aggiungi.call(beat + 0.25, (c + 1) % 4)
		precedente = c

	# E) 100-111: accordi di due note sul beat, poi un accordo finale di 4
	for b in range(100, 112):
		var c: int = b % 4
		aggiungi.call(b, c)
		aggiungi.call(b, (c + 2) % 4)
	for c in 4:
		aggiungi.call(112, c)

	note.sort_custom(func(a, b): return a[0] < b[0] or (a[0] == b[0] and a[1] < b[1]))
	return note


func _scrivi_osu(percorso: String, difficolta: String, note: Array) -> void:
	var f := FileAccess.open(percorso, FileAccess.WRITE)
	f.store_line("osu file format v14")
	f.store_line("")
	f.store_line("[General]")
	f.store_line("AudioFilename: " + NOME_AUDIO)
	f.store_line("AudioLeadIn: 0")
	f.store_line("PreviewTime: 10000")
	f.store_line("Mode: 3")
	f.store_line("")
	f.store_line("[Metadata]")
	f.store_line("Title:Prova sintetica")
	f.store_line("Artist:Ritmo4K")
	f.store_line("Creator:genera_mappa_test.gd")
	f.store_line("Version:" + difficolta)
	f.store_line("")
	f.store_line("[Difficulty]")
	f.store_line("HPDrainRate:7")
	f.store_line("CircleSize:4")
	f.store_line("OverallDifficulty:7")
	f.store_line("")
	f.store_line("[TimingPoints]")
	f.store_line("0,%s,4,1,0,60,1,0" % BEAT_MS)
	f.store_line("")
	f.store_line("[HitObjects]")
	for n in note:
		if n[2] >= 0:
			f.store_line("%d,192,%d,128,0,%d:0:0:0:0:" % [X_COLONNA[n[1]], n[0], n[2]])
		else:
			f.store_line("%d,192,%d,1,0,0:0:0:0:" % [X_COLONNA[n[1]], n[0]])
	f.close()


# ---------------------------------------------------------------------------
# Audio
# ---------------------------------------------------------------------------

func _scrivi_wav(percorso: String, note: Array) -> void:
	var n: int = int(DURATA_S * FREQ_CAMPIONAMENTO)
	var mix := PackedFloat32Array()
	mix.resize(n)

	# Cassa su ogni beat, charleston sui controtempi
	var beat: int = 0
	while beat * BEAT_MS / 1000.0 < DURATA_S - 1.0:
		_cassa(mix, beat * BEAT_MS / 1000.0)
		_charleston(mix, (beat + 0.5) * BEAT_MS / 1000.0)
		beat += 1

	# Un suono per ogni nota
	for nota in note:
		var t: float = nota[0] / 1000.0
		var durata: float = 0.18
		if nota[2] >= 0:
			durata = (nota[2] - nota[0]) / 1000.0
		_tono(mix, t, FREQ_COLONNA[nota[1]], durata, nota[2] >= 0)

	# Conversione in 16 bit
	var dati := PackedByteArray()
	dati.resize(n * 2)
	for i in n:
		dati.encode_s16(i * 2, int(clampf(mix[i], -1.0, 1.0) * 32000.0))

	var f := FileAccess.open(percorso, FileAccess.WRITE)
	f.store_buffer("RIFF".to_ascii_buffer())
	f.store_32(36 + dati.size())
	f.store_buffer("WAVEfmt ".to_ascii_buffer())
	f.store_32(16)                         # dimensione blocco fmt
	f.store_16(1)                          # PCM
	f.store_16(1)                          # mono
	f.store_32(FREQ_CAMPIONAMENTO)
	f.store_32(FREQ_CAMPIONAMENTO * 2)     # byte al secondo
	f.store_16(2)                          # byte per campione
	f.store_16(16)                         # bit
	f.store_buffer("data".to_ascii_buffer())
	f.store_32(dati.size())
	f.store_buffer(dati)
	f.close()


func _cassa(mix: PackedFloat32Array, t: float) -> void:
	var inizio: int = int(t * FREQ_CAMPIONAMENTO)
	var fase: float = 0.0
	for i in int(0.16 * FREQ_CAMPIONAMENTO):
		if inizio + i >= mix.size():
			return
		var s: float = float(i) / FREQ_CAMPIONAMENTO
		var freq: float = 45.0 + 110.0 * exp(-s * 30.0)
		fase += TAU * freq / FREQ_CAMPIONAMENTO
		mix[inizio + i] += sin(fase) * exp(-s * 18.0) * 0.55


func _charleston(mix: PackedFloat32Array, t: float) -> void:
	var inizio: int = int(t * FREQ_CAMPIONAMENTO)
	for i in int(0.03 * FREQ_CAMPIONAMENTO):
		if inizio + i >= mix.size():
			return
		var s: float = float(i) / FREQ_CAMPIONAMENTO
		mix[inizio + i] += _rng.randf_range(-1, 1) * exp(-s * 120.0) * 0.08


func _tono(mix: PackedFloat32Array, t: float, freq: float, durata: float, lunga: bool) -> void:
	var inizio: int = int(t * FREQ_CAMPIONAMENTO)
	var campioni: int = int((durata + 0.05) * FREQ_CAMPIONAMENTO)
	for i in campioni:
		if inizio + i >= mix.size():
			return
		var s: float = float(i) / FREQ_CAMPIONAMENTO
		var inviluppo: float
		if lunga:
			# attacco netto, poi suono tenuto, poi sfuma alla fine
			inviluppo = (0.6 * exp(-s * 25.0) + 0.4) * clampf((durata + 0.05 - s) / 0.05, 0.0, 1.0)
		else:
			inviluppo = exp(-s * 22.0)
		var onda: float = sin(TAU * freq * s) + 0.3 * sin(TAU * 2.0 * freq * s)
		mix[inizio + i] += onda * inviluppo * 0.22
