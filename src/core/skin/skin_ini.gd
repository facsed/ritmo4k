## Lettura del file skin.ini (formato "legacy" v1.0..2.7): sezioni, chiavi, colori, liste di numeri.
## Logica pura, nessun accesso a file: riceve il testo e restituisce dizionari.
##
## Regole (riscritte con parole nostre dal decoder pubblico di ppy/osu,
## osu.Game/Skinning/LegacyManiaSkinDecoder.cs e LegacySkinDecoder.cs, licenza MIT):
## - le righe vuote e i commenti "//" sono ignorati;
## - ogni sezione [Mania] vale per un numero di tasti (chiave "Keys"): qui diventa "Mania<Keys>"
##   (es. "Mania4"). Se due sezioni dichiarano lo stesso Keys vince la PRIMA (il decoder di
##   riferimento ignora in silenzio i duplicati);
## - nelle liste "a,b,c" un valore non numerico vale 0 e i valori mancanti restano al default;
## - i colori sono "r,g,b" o "r,g,b,a" con componenti 0..255.
class_name SkinIni
extends RefCounted


## Testo di skin.ini -> { sezione -> { chiave -> valore stringa } }.
## Le chiavi conservano le maiuscole originali; per leggerle senza distinguerle usa value().
static func parse(text: String) -> Dictionary:
	var out: Dictionary = {}
	var section: String = ""
	var current: Dictionary = {}
	if text.begins_with("﻿"):
		text = text.substr(1)  # BOM UTF-8 lasciato da alcuni editor di Windows
	for raw_line in text.split("\n"):
		var line: String = raw_line.strip_edges()
		var comment: int = line.find("//")
		if comment >= 0:
			line = line.substr(0, comment).strip_edges()
		if line.is_empty():
			continue
		if line.begins_with("[") and line.ends_with("]"):
			_store_section(out, section, current)
			section = line.substr(1, line.length() - 2).strip_edges()
			current = {}
			continue
		var p: int = line.find(":")
		if p <= 0:
			continue
		current[line.substr(0, p).strip_edges()] = line.substr(p + 1).strip_edges()
	_store_section(out, section, current)
	return out


static func _store_section(out: Dictionary, section: String, values: Dictionary) -> void:
	if section == "":
		return
	var key: String = section
	if section.to_lower() == "mania":
		key = "Mania" + str(value(values, "Keys", "0").to_int())
		if out.has(key):
			return  # stesso numero di tasti già definito: vince la prima sezione
	if out.has(key):
		(out[key] as Dictionary).merge(values, true)
	else:
		out[key] = values


## Valore di una chiave senza distinguere maiuscole e minuscole ("" se manca).
static func value(section: Dictionary, key: String, default: String = "") -> String:
	if section.has(key):
		return str(section[key])
	var low: String = key.to_lower()
	for k in section:
		if str(k).to_lower() == low:
			return str(section[k])
	return default


## True se la chiave è presente (senza distinguere maiuscole e minuscole).
static func has(section: Dictionary, key: String) -> bool:
	if section.has(key):
		return true
	var low: String = key.to_lower()
	for k in section:
		if str(k).to_lower() == low:
			return true
	return false


## "r,g,b[,a]" (0..255) -> Color. Testo non valido = default.
static func parse_colour(text: String, default: Color) -> Color:
	var p: PackedStringArray = text.split(",", false)
	if p.size() < 3:
		return default
	var a: float = clampf(p[3].strip_edges().to_float() / 255.0, 0.0, 1.0) if p.size() > 3 else 1.0
	return Color(clampf(p[0].strip_edges().to_float() / 255.0, 0.0, 1.0),
			clampf(p[1].strip_edges().to_float() / 255.0, 0.0, 1.0),
			clampf(p[2].strip_edges().to_float() / 255.0, 0.0, 1.0), a)


## "30,30,30,30" -> n valori. Un valore non numerico vale 0 (come il riferimento),
## quelli mancanti restano al default.
static func parse_float_list(text: String, defaults: PackedFloat32Array, n: int) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(n)
	for i in n:
		out[i] = defaults[i] if i < defaults.size() else 0.0
	if text.strip_edges() == "":
		return out
	var parts: PackedStringArray = text.split(",")
	for i in mini(n, parts.size()):
		var s: String = parts[i].strip_edges()
		out[i] = s.to_float() if s.is_valid_float() else 0.0
	return out


## "0"/"1" -> bool. Stringa vuota = default.
static func parse_flag(text: String, default: bool) -> bool:
	var t: String = text.strip_edges()
	if t == "":
		return default
	return t.to_int() != 0


## Numero (float) con default se il testo non è valido.
static func parse_float(text: String, default: float) -> float:
	var t: String = text.strip_edges()
	return t.to_float() if t.is_valid_float() else default


## Intero con default se il testo non è valido.
static func parse_int(text: String, default: int) -> int:
	var t: String = text.strip_edges()
	if t.is_valid_int():
		return t.to_int()
	if t.is_valid_float():
		return int(t.to_float())
	return default
