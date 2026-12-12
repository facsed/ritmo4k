## Indice di una skin compilata: pagine atlas, elementi con i loro fotogrammi, firma della
## cartella e opzioni usate. È anche il file manifest.json della cache su disco.
class_name SkinManifest
extends RefCounted

## Versione dello schema della cache: cambiarla invalida tutte le cache esistenti.
## 2 (v0.4): ogni fotogramma registra anche "empty" (immagine tutta trasparente).
## 3 (v0.5): nuovi elementi della barra della salute (scorebar-*): le cache vecchie non li hanno.
const SCHEMA := 4  # v0.6: elementi opzionali soppressi (_blank) non ripiegano sul nome predefinito

var schema: int = SCHEMA
## Firma della cartella sorgente (nomi + date di modifica dei file): se cambia si ricompila.
var signature: String = ""
var skin_id: String = ""
var folder: String = ""
## Opzioni di compilazione (compressione, mipmap, dimensione pagina, ...): parte della validità.
var options: Dictionary = {}
## Pagine: { "group": "mania"|"taiko", "size": [w, h], "file": "page_0.res", "format": "rgba8"|"etc2"|"astc",
##           "mipmaps": bool }
var pages: Array[Dictionary] = []
## chiave -> SkinElement
var elements: Dictionary = {}
## Valori grezzi di skin.ini (SkinIni.parse) e se il file esisteva.
var raw_ini: Dictionary = {}
var has_ini: bool = false
## Statistiche della compilazione (tempi in ms, numero immagini, byte stimati in VRAM).
var stats: Dictionary = {}
## Date di modifica dei file immagine usati (percorso relativo -> secondi): se una cambia, la
## cache non vale più.
var file_times: Dictionary = {}


func element(key: String) -> SkinElement:
	return elements.get(key) as SkinElement


func has_element(key: String) -> bool:
	return elements.has(key)


## Dimensioni in pixel SD di tutti gli elementi (per ManiaLayout/TaikoLayout).
func sd_sizes() -> Dictionary:
	var out: Dictionary = {}
	for k in elements:
		out[k] = (elements[k] as SkinElement).logical_size()
	return out


## Byte stimati in VRAM delle pagine (RGBA8 = 4 byte/pixel, compresse = 1, mipmap +1/3).
func estimated_vram_bytes() -> int:
	var total: int = 0
	for p in pages:
		var s: Array = p.get("size", [0, 0])
		var bpp: float = 4.0 if str(p.get("format", "rgba8")) == "rgba8" else 1.0
		var px: float = float(s[0]) * float(s[1]) * bpp
		if bool(p.get("mipmaps", false)):
			px *= 4.0 / 3.0
		total += int(px)
	return total


func to_dict() -> Dictionary:
	var el: Dictionary = {}
	for k in elements:
		el[k] = (elements[k] as SkinElement).to_dict()
	return {
		"schema": schema, "signature": signature, "skin_id": skin_id, "folder": folder,
		"options": options, "pages": pages, "elements": el, "raw_ini": raw_ini,
		"has_ini": has_ini, "stats": stats, "file_times": file_times,
	}


static func from_dict(d: Dictionary) -> SkinManifest:
	var m := SkinManifest.new()
	m.schema = int(d.get("schema", -1))
	m.signature = str(d.get("signature", ""))
	m.skin_id = str(d.get("skin_id", ""))
	m.folder = str(d.get("folder", ""))
	var o: Variant = d.get("options", {})
	m.options = o if o is Dictionary else {}
	for p in d.get("pages", []):
		if p is Dictionary:
			m.pages.append(p)
	var el: Variant = d.get("elements", {})
	if el is Dictionary:
		for k in el:
			m.elements[str(k)] = SkinElement.from_dict(el[k])
	var r: Variant = d.get("raw_ini", {})
	m.raw_ini = r if r is Dictionary else {}
	m.has_ini = bool(d.get("has_ini", false))
	var s: Variant = d.get("stats", {})
	m.stats = s if s is Dictionary else {}
	var ft: Variant = d.get("file_times", {})
	if ft is Dictionary:
		for k in ft:
			m.file_times[str(k)] = int(ft[k])
	return m


func to_json() -> String:
	return JSON.stringify(to_dict())


static func from_json(text: String) -> SkinManifest:
	var parsed: Variant = JSON.parse_string(text)
	if not parsed is Dictionary:
		return null
	return from_dict(parsed)
