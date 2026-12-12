## Lettore del formato testuale dei file .sm / .ssc ("#TAG:valore;").
## Scritto da zero sulla descrizione del formato: niente codice di altri programmi.
##
## Regole:
## - BOM UTF-8 iniziale tolto; fine riga CRLF/CR normalizzate a LF;
## - commento "//" fino a fine riga (ovunque, anche dentro un valore);
## - escape con barra rovesciata: "\:" "\;" "\\" valgono il carattere stesso;
## - il valore termina al ";" non protetto. Se manca (tag non chiuso), il valore termina a una
##   riga che comincia con "#" oppure alla fine del file: così un file malformato non perde
##   tutti i tag che seguono;
## - i parametri si separano con ":" (serve per #NOTES dei .sm, che ne ha sei).
class_name SmLexer
extends RefCounted


## Restituisce l'elenco dei tag nell'ordine del file: ogni voce è [nome_MAIUSCOLO: String,
## parametri: PackedStringArray]. I parametri sono grezzi (non "strip").
static func tokenize(text: String) -> Array:
	var t: String = text
	if t.begins_with(char(0xFEFF)):
		t = t.substr(1)
	t = t.replace("\r\n", "\n").replace("\r", "\n")
	var out: Array = []
	var n: int = t.length()
	var i: int = 0
	while i < n:
		# prossimo '#' che apre un tag; i commenti "//" fuori dai tag si saltano
		var hash: int = t.find("#", i)
		if hash < 0:
			break
		var cmt: int = t.find("//", i)
		if cmt >= 0 and cmt < hash:
			var eol: int = t.find("\n", cmt)
			i = n if eol < 0 else eol
			continue
		i = _read_tag(t, hash + 1, out)
	return out


## Legge un tag che comincia dopo il '#'. Restituisce la posizione da cui riprendere.
static func _read_tag(t: String, start: int, out: Array) -> int:
	var n: int = t.length()
	var colon: int = t.find(":", start)
	var semi: int = t.find(";", start)
	var name_end: int = n
	if colon >= 0:
		name_end = colon
	if semi >= 0 and semi < name_end:
		name_end = semi
	var nl: int = t.find("\n", start)
	if nl >= 0 and nl < name_end:
		# "#qualcosa" senza ':' sulla stessa riga: non è un tag
		return nl
	var name: String = t.substr(start, name_end - start).strip_edges().to_upper()
	var params: PackedStringArray = PackedStringArray()
	if name_end >= n:
		out.append([name, params])
		return n
	if t[name_end] == ";":
		params.append("")
		out.append([name, params])
		return name_end + 1
	# valore: da name_end + 1 fino al ';' non protetto
	var p: int = name_end + 1
	var cur: String = ""
	# Posizioni dei prossimi caratteri speciali; si ricalcolano solo quando le abbiamo superate
	# (altrimenti ogni "//" di un chart lungo rifarebbe cinque ricerche fino a fine file).
	var nxt: Array[int] = [-2, -2, -2, -2, -2]
	var pats: Array[String] = [";", ":", "\\", "//", "\n#"]
	while true:
		for k in 5:
			if nxt[k] == -2 or (nxt[k] >= 0 and nxt[k] < p):
				nxt[k] = t.find(pats[k], p)
		var next_semi: int = nxt[0]
		var next_colon: int = nxt[1]
		var next_esc: int = nxt[2]
		var next_cmt: int = nxt[3]
		var next_hash: int = nxt[4]
		var best: int = n
		for c: int in [next_semi, next_colon, next_esc, next_cmt, next_hash]:
			if c >= 0 and c < best:
				best = c
		cur += t.substr(p, best - p)
		if best >= n:
			params.append(cur)
			out.append([name, params])
			return n
		if best == next_hash and best != next_semi and best != next_colon and best != next_esc and best != next_cmt:
			# tag non chiuso: finisce qui, il '#' della riga dopo apre il tag seguente
			params.append(cur)
			out.append([name, params])
			return best + 1
		if best == next_esc:
			if best + 1 < n:
				cur += t[best + 1]
			p = best + 2
		elif best == next_cmt:
			var eol2: int = t.find("\n", best)
			p = n if eol2 < 0 else eol2
		elif best == next_colon:
			params.append(cur)
			cur = ""
			p = best + 1
		else:  # ';'
			params.append(cur)
			out.append([name, params])
			return best + 1
	return n
