## Casi di test del parser (tabella "File di prova" della Fase 1).
## Si lancia da terminale, nella cartella del progetto:
##   godot --headless --script res://tools/test_parser.gd
extends SceneTree

var _falliti: int = 0


func _init() -> void:
	print("\n=== Test parser .osu ===")

	# Mappa con note lunghe, accordi, BOM, fine riga Windows e un bit "nuovo combo".
	var m: Mappa = ParserOsu.carica_mappa("res://test/parser/lunghe_e_accordi.osu")
	_controlla(m != null, "lunghe_e_accordi: caricata")
	if m != null:
		_controlla(m.note.size() == 4, "lunghe_e_accordi: 4 note (trovate %d)" % m.note.size())
		_controlla(str(m.note[0]) == "Nota(col 0, 1000 ms)", "prima nota: col 0 a 1000 ms -> %s" % m.note[0])
		_controlla(str(m.note[1]) == "Nota(col 1, 1000 ms)", "accordo con tipo=5: col 1 a 1000 ms -> %s" % m.note[1])
		_controlla(str(m.note[3]) == "Nota(col 3, 1500 -> 2000 ms)", "nota lunga col 3 1500->2000 -> %s" % m.note[3])
		_controlla(m.timing_points.size() == 1 and is_equal_approx(m.timing_points[0]["bpm"], 120.0), "BPM 120, inherited ignorato")
		_controlla(m.file_audio == "audio.mp3", "file audio letto")
		_controlla(ParserOsu.verifica(m).is_empty(), "verifica() senza problemi")

	_controlla(ParserOsu.carica_mappa("res://test/parser/mappa_7k.osu") == null, "mappa 7K rifiutata")
	_controlla(ParserOsu.carica_mappa("res://test/parser/mappa_standard.osu") == null, "mappa osu! standard rifiutata")

	var rotta: Mappa = ParserOsu.carica_mappa("res://test/parser/riga_rotta.osu")
	_controlla(rotta != null and rotta.note.size() == 2, "riga rotta saltata, resto caricato")

	_controlla(ParserOsu.carica_mappa("res://test/parser/vuoto.osu") == null, "file vuoto: null senza crash")
	_controlla(ParserOsu.carica_mappa("res://test/parser/non_esiste.osu") == null, "file inesistente: null senza crash")

	# Le mappe generate
	for nome in ["prova_120bpm_facile.osu", "prova_120bpm_normale.osu"]:
		var g: Mappa = ParserOsu.carica_mappa("res://maps/test/" + nome)
		_controlla(g != null and ParserOsu.verifica(g).is_empty(), "%s: valida" % nome)
		if g != null:
			print("   prime 5 note: ", g.note.slice(0, 5))

	if _falliti == 0:
		print("=== TUTTI I TEST PASSATI ===")
	else:
		print("=== %d TEST FALLITI ===" % _falliti)
	quit(1 if _falliti > 0 else 0)


func _controlla(condizione: bool, descrizione: String) -> void:
	if condizione:
		print("  OK    ", descrizione)
	else:
		print("  FALLITO  ", descrizione)
		_falliti += 1
