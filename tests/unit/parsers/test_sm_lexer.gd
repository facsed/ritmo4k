## Lettore dei tag #TAG:valore; (BOM, CRLF, commenti, escape, tag non chiusi).
extends TestCase


func _tag(tags: Array, i: int) -> String:
	return tags[i][0]


func test_tag_semplici_e_parametri() -> void:
	var t: Array = SmLexer.tokenize("#title:Ciao;\n#NOTES:a:b: c :d;\n#VUOTO:;")
	assert_eq(t.size(), 3)
	assert_eq(_tag(t, 0), "TITLE", "nome in maiuscolo")
	assert_eq((t[0][1] as PackedStringArray)[0], "Ciao")
	assert_eq((t[1][1] as PackedStringArray).size(), 4)
	assert_eq((t[1][1] as PackedStringArray)[2], " c ")
	assert_eq((t[2][1] as PackedStringArray)[0], "")


func test_bom_e_fine_riga() -> void:
	var t: Array = SmLexer.tokenize(char(0xFEFF) + "#TITLE:Uno;\r\n#ARTIST:Due;\r#MUSIC:t.ogg;")
	assert_eq(t.size(), 3, "BOM, CRLF e CR")
	assert_eq(_tag(t, 0), "TITLE", "il BOM non entra nel nome")
	assert_eq((t[2][1] as PackedStringArray)[0], "t.ogg")


func test_commenti() -> void:
	var t: Array = SmLexer.tokenize("// commento #FINTO:no;\n#TITLE:A // coda\nB;\n#X:1,// c\n2;")
	assert_eq(t.size(), 2, "un tag dentro un commento non esiste")
	assert_eq((t[0][1] as PackedStringArray)[0], "A \nB", "il commento arriva a fine riga")
	assert_eq((t[1][1] as PackedStringArray)[0], "1,\n2")


func test_escape() -> void:
	var t: Array = SmLexer.tokenize("#TITLE:a\\:b\\;c\\\\d;")
	assert_eq((t[0][1] as PackedStringArray).size(), 1, "i due punti protetti non separano")
	assert_eq((t[0][1] as PackedStringArray)[0], "a:b;c\\d")


func test_tag_non_chiuso_non_inghiotte_i_successivi() -> void:
	var t: Array = SmLexer.tokenize("#TITLE:Rotto\n#ARTIST:X;\n#FINE:senza")
	assert_eq(t.size(), 3)
	assert_eq((t[0][1] as PackedStringArray)[0], "Rotto")
	assert_eq((t[1][1] as PackedStringArray)[0], "X")
	assert_eq((t[2][1] as PackedStringArray)[0], "senza", "fine file = fine tag")


func test_testo_spazzatura() -> void:
	assert_eq(SmLexer.tokenize("").size(), 0)
	assert_eq(SmLexer.tokenize("niente di niente").size(), 0)
	assert_eq(SmLexer.tokenize("#senzadueputi\nresto").size(), 0)
