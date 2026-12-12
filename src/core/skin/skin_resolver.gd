## Trova i file di ogni elemento della skin in un indice dei file (logica pura: lavora su un
## dizionario "percorso relativo minuscolo -> percorso reale", nessun accesso al disco).
##
## Regole (da ppy/osu osu.Game/Skinning/LegacySkinExtensions.cs e dalla wiki, con parole nostre):
## - i nomi non distinguono maiuscole/minuscole e accettano "\" o "/" come separatore;
## - per ogni nome si preferisce la versione @2x (scala 0,5), poi quella normale; PNG e poi JPG;
## - elementi animabili: prima nome<sep>0, nome<sep>1, ... finché ne manca uno (ogni fotogramma
##   sceglie da solo fra @2x e normale); se nome<sep>0 non c'è, l'immagine singola;
## - elementi non animabili: l'immagine singola, e come ultimo ripiego il fotogramma 0;
## - i nomi dell'elemento si provano in ordine (nome da skin.ini, poi nome predefinito);
##   per gli elementi opzionali con chiave esplicita (def.explicit_only) solo il nome di skin.ini.
class_name SkinResolver
extends RefCounted

const EXTENSIONS: Array[String] = ["png", "jpg", "jpeg"]


## Normalizza un nome di skin.ini: separatori "/", minuscolo, senza estensione immagine.
static func normalize(name: String) -> String:
	var n: String = name.strip_edges().replace("\\", "/").to_lower()
	while n.begins_with("/"):
		n = n.substr(1)
	for ext in EXTENSIONS:
		if n.ends_with("." + ext):
			return n.get_basename()
	return n


## Cerca un'immagine singola: { "path", "rel", "hd" } oppure {}.
static func find_image(index: Dictionary, base: String) -> Dictionary:
	var n: String = normalize(base)
	if n == "":
		return {}
	for ext in EXTENSIONS:
		var hd: String = n + "@2x." + ext
		if index.has(hd):
			return {"path": index[hd], "rel": hd, "hd": true}
		var sd: String = n + "." + ext
		if index.has(sd):
			return {"path": index[sd], "rel": sd, "hd": false}
	return {}


## Risolve un elemento: { "frames": Array[Dictionary] (vedi find_image), "name": String,
## "level": int (indice del nome usato) } oppure {} se nessun file corrisponde.
static func resolve(def: SkinElementDef, index: Dictionary) -> Dictionary:
	for level in def.names.size():
		var name: String = def.names[level]
		var frames: Array[Dictionary] = []
		if def.animatable:
			for i in def.max_frames:
				var f: Dictionary = find_image(index, name + def.separator + str(i))
				if f.is_empty():
					break
				frames.append(f)
		if frames.is_empty():
			var single: Dictionary = find_image(index, name)
			if single.is_empty() and not def.animatable:
				single = find_image(index, name + def.separator + "0")
			if not single.is_empty():
				frames.append(single)
		if not frames.is_empty():
			return {"frames": frames, "name": normalize(name), "level": level}
		if def.explicit_only:
			return {}  # chiave esplicita con file mancante: elemento soppresso, niente predefinito
	return {}
