## Legge un file .osu (osu!mania 4K) e lo trasforma in una Mappa.
##
## Uso:  var mappa := ParserOsu.carica_mappa("res://maps/test/test.osu")
## Se il file non va bene restituisce null e stampa il motivo:
## una mappa sbagliata non deve mai far crashare il gioco.
##
## Formato ufficiale: https://osu.ppy.sh/wiki/en/Client/File_formats/osu_%28file_format%29
class_name ParserOsu
extends RefCounted

## Bit del campo "tipo" di una HitObject.
const BIT_NOTA_NORMALE := 1     # bit 0
const BIT_NOTA_LUNGA := 128     # bit 7

## Sezioni scritte come "chiave: valore".
const SEZIONI_CHIAVE_VALORE := ["General", "Metadata", "Difficulty"]


## Funzione principale: legge il file e restituisce una Mappa, oppure null.
static func carica_mappa(percorso: String) -> Mappa:
	if not FileAccess.file_exists(percorso):
		printerr("[Parser] File non trovato: ", percorso)
		return null

	var testo: String = FileAccess.get_file_as_string(percorso)
	if testo.is_empty():
		printerr("[Parser] File vuoto o illeggibile: ", percorso)
		return null

	# Alcuni file iniziano con il BOM, un carattere invisibile di codifica.
	if testo.begins_with("﻿"):
		testo = testo.substr(1)

	var mappa := Mappa.new()
	mappa.cartella = percorso.get_base_dir()

	# Qui raccolgo tutte le coppie chiave: valore di General/Metadata/Difficulty.
	var valori: Dictionary = {}
	# Le righe di [HitObjects] le tengo da parte e le leggo alla fine,
	# quando so già quanti tasti ha la mappa (CircleSize).
	var righe_note: PackedStringArray = []

	# --- Macchina a stati: sezione_corrente dice cosa fare con ogni riga ---
	var sezione_corrente: String = ""
	for riga_grezza: String in testo.split("\n"):
		# strip_edges toglie spazi e il "\r" dei file con fine riga Windows.
		var riga: String = riga_grezza.strip_edges()
		if riga.is_empty() or riga.begins_with("//"):
			continue
		if riga.begins_with("[") and riga.ends_with("]"):
			sezione_corrente = riga.substr(1, riga.length() - 2)
			continue

		if sezione_corrente in SEZIONI_CHIAVE_VALORE:
			# Divido sul PRIMO ":" (il valore potrebbe contenerne altri).
			var pos: int = riga.find(":")
			if pos > 0:
				valori[riga.substr(0, pos).strip_edges()] = riga.substr(pos + 1).strip_edges()
		elif sezione_corrente == "TimingPoints":
			var tp: Dictionary = _leggi_timing_point(riga)
			if not tp.is_empty():
				mappa.timing_points.append(tp)
		elif sezione_corrente == "HitObjects":
			righe_note.append(riga)
		# Le altre sezioni ([Editor], [Events], [Colours]...) si ignorano.

	# --- Metadati ---
	mappa.file_audio = str(valori.get("AudioFilename", ""))
	mappa.titolo = str(valori.get("Title", "Senza titolo"))
	mappa.artista = str(valori.get("Artist", "Sconosciuto"))
	mappa.difficolta = str(valori.get("Version", "?"))

	# --- Validazione: solo mania (Mode 3) a 4 tasti ---
	var modalita: int = int(str(valori.get("Mode", "0")))
	if modalita != 3:
		printerr("[Parser] Rifiutata (non è una mappa mania, Mode=%d): %s" % [modalita, percorso])
		return null
	var tasti: int = roundi(float(str(valori.get("CircleSize", "0"))))
	if tasti != 4:
		printerr("[Parser] Rifiutata (ha %d tasti, servono 4): %s" % [tasti, percorso])
		return null
	mappa.colonne = tasti

	# --- Note ---
	var scartate: int = 0
	for riga in righe_note:
		var nota: Nota = _leggi_nota(riga, mappa.colonne)
		if nota == null:
			scartate += 1
		else:
			mappa.note.append(nota)

	if scartate > 0:
		push_warning("[Parser] %d righe di [HitObjects] malformate saltate in %s" % [scartate, percorso])

	# Ordino per tempo (a parità di tempo, per colonna). Il renderer e il
	# judge contano sul fatto che la lista sia ordinata.
	mappa.note.sort_custom(func(a: Nota, b: Nota) -> bool:
		if a.tempo_ms != b.tempo_ms:
			return a.tempo_ms < b.tempo_ms
		return a.colonna < b.colonna)

	if mappa.note.is_empty():
		printerr("[Parser] Nessuna nota valida in: ", percorso)
		return null

	print("[Parser] %s, %d tasti, %d note, audio: %s" % [
			mappa.descrizione(), mappa.colonne, mappa.note.size(), mappa.file_audio])
	return mappa


## Converte una riga di [HitObjects] in una Nota. Restituisce null se la
## riga è rotta, così il chiamante la può contare e saltare.
##
## Forma della riga:  x,y,tempo,tipo,hitSound,parametri,hitSample
## Esempio normale:   64,192,1000,1,0,0:0:0:0:
## Esempio lunga:     448,192,1500,128,0,2000:0:0:0:0:
static func _leggi_nota(riga: String, colonne: int) -> Nota:
	var campi: PackedStringArray = riga.split(",")
	if campi.size() < 5:
		return null
	if not (campi[0].is_valid_float() and campi[2].is_valid_int() and campi[3].is_valid_int()):
		return null

	var x: float = campi[0].to_float()
	# La colonna non è scritta nel file: si ricava dalla x (larghezza 512).
	var colonna: int = clampi(floori(x * colonne / 512.0), 0, colonne - 1)
	var tempo: int = campi[2].to_int()
	var tipo: int = campi[3].to_int()

	# Il tipo è un insieme di bit: si controlla il singolo bit con "&",
	# MAI con "==", perché altri bit (es. nuovo combo) possono essere accesi.
	if tipo & BIT_NOTA_LUNGA:
		# Nota lunga: fine_ms è il numero prima del primo ":" del campo 6.
		if campi.size() < 6:
			return null
		var fine_testo: String = campi[5].split(":")[0]
		if not fine_testo.is_valid_int():
			return null
		var fine: int = fine_testo.to_int()
		if fine <= tempo:
			return null
		return Nota.new(tempo, colonna, fine)
	elif tipo & BIT_NOTA_NORMALE:
		return Nota.new(tempo, colonna, -1)

	return null  # altri tipi (slider, spinner) non esistono in mania


## Legge una riga di [TimingPoints]. Tiene solo quelli "uninherited"
## (i veri cambi di BPM). Restituisce un Dictionary vuoto se la riga va saltata.
##
## Forma: tempo,beatLength,metro,sampleSet,sampleIndex,volume,uninherited,effetti
static func _leggi_timing_point(riga: String) -> Dictionary:
	var campi: PackedStringArray = riga.split(",")
	if campi.size() < 2:
		return {}
	var beat_ms: float = campi[1].to_float()
	# Nei file vecchi il campo uninherited manca: vale 1 di default.
	var uninherited: bool = campi.size() < 7 or campi[6].to_int() == 1
	if not uninherited or beat_ms <= 0.0:
		return {}  # cambi di velocità ignorati per ora (decisione Fase 1)
	return {
		"tempo_ms": campi[0].to_float(),
		"beat_ms": beat_ms,
		"bpm": 60000.0 / beat_ms,
	}


## Controlla le regole che valgono per ogni mappa valida.
## Restituisce la lista dei problemi trovati (vuota = tutto ok).
static func verifica(mappa: Mappa) -> PackedStringArray:
	var problemi: PackedStringArray = []
	var tempo_precedente: int = -2147483648
	var ultima_per_colonna: Dictionary = {}  # colonna -> tempo dell'ultima nota
	for i in mappa.note.size():
		var n: Nota = mappa.note[i]
		if n.colonna < 0 or n.colonna >= mappa.colonne:
			problemi.append("nota %d: colonna %d fuori range" % [i, n.colonna])
		if n.tempo_ms < tempo_precedente:
			problemi.append("nota %d: non in ordine di tempo" % i)
		if n.e_lunga() and n.fine_ms <= n.tempo_ms:
			problemi.append("nota %d: nota lunga con fine_ms <= tempo_ms" % i)
		if ultima_per_colonna.get(n.colonna, -1) == n.tempo_ms:
			problemi.append("nota %d: due note allo stesso tempo nella colonna %d" % [i, n.colonna])
		ultima_per_colonna[n.colonna] = n.tempo_ms
		tempo_precedente = n.tempo_ms
	return problemi
