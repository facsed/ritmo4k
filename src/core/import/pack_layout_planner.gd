## Piano di copia di un pack StepMania/Etterna (v0.7): logica PURA, senza disco né nodi.
##
## Riceve l'elenco dei file di uno zip (o di una cartella già estratta) e decide dove va ognuno
## dentro user://songs/, nella forma canonica "<pack>/<canzone>/<file>" che lo scanner della
## libreria si aspetta (pack_name = prima cartella sotto songs/).
##
## Perché "dal basso" (bottom-up): gli archivi veri hanno spesso livelli in più. Un rilevamento
## "dall'alto" (1° livello = pack, il resto = canzone) sbaglia con "Grape Cola/Grape Cola 2/Canzone/"
## e prende il wrapper "Grape Cola" per il pack. Qui invece si parte dalle cartelle che contengono
## DIRETTAMENTE un .sm/.ssc (le canzoni) e si risale di UN solo livello per trovare il pack:
## i wrapper sopra non contano più, quanti che siano.
##
## Regole, in ordine:
## 1. Pulizia: "\" diventa "/", "./" sparisce, le cartelle (voci con "/" finale) si saltano.
##    Zip Slip: UNA sola voce con ".." o un percorso assoluto annulla tutto il piano.
##    La spazzatura di sistema (__MACOSX, .git, .DS_Store, Thumbs.db, desktop.ini, "._*") si ignora,
##    in qualunque punto del percorso.
## 2. Cartella-canzone = cartella che contiene direttamente un .sm o .ssc.
## 3. Pack = nome della cartella genitore; se il genitore è la radice o un contenitore generico
##    ("Songs", "Packs", ...) si usa il nome della sorgente (zip o cartella trascinata), e se anche
##    quello è vuoto o generico, "Pacchetto importato". File di chart nella radice: pack e canzone
##    prendono entrambi il nome della sorgente.
## 4. Banner e Pack.ini/group.ini accanto alle canzoni vanno nella radice del pack.
## 5. I file nelle sottocartelle di una canzone (es. "Canzone/Backgrounds/x.png") restano con lei.
## 6. Due cartelle-canzone diverse che finirebbero nello stesso "<pack>/<canzone>" ricevono
##    " (2)", " (3)"... nell'ordine alfabetico dei percorsi d'origine: stesso input, stesso piano,
##    quindi re-importare lo stesso pack sovrascrive gli stessi file invece di duplicarli.
class_name PackLayoutPlanner
extends RefCounted

## Nome di ripiego quando né la cartella genitore né la sorgente danno un nome utile.
const DEFAULT_PACK := "Pacchetto importato"

## Cartelle "contenitore" che non sono mai il nome di un pack (confronto in minuscolo).
const GENERIC_CONTAINERS: PackedStringArray = ["songs", "packs", "etterna", "stepmania", "additionalsongs"]

## Segmenti di percorso di sistema da ignorare (in minuscolo); "._*" si controlla a parte.
const JUNK_SEGMENTS: PackedStringArray = ["__macosx", ".git", ".ds_store", "thumbs.db", "desktop.ini"]

## Estensioni dei file che, accanto alle canzoni, sono asset del pack (banner).
const PACK_IMAGE_EXTENSIONS: PackedStringArray = ["png", "jpg", "jpeg"]

## File di metadati del pack (ITGmania/Simply Love "Pack.ini", StepMania 3.9 "group.ini").
const PACK_INFO_FILES: PackedStringArray = ["pack.ini", "group.ini"]


## Restituisce {"ok": bool, "error": String, "map": {voce: destinazione relativa a songs_root},
## "packs": PackedStringArray (ordinati), "songs": PackedStringArray ("pack/canzone", ordinati)}.
## Le voci assenti da "map" (spazzatura, file fuori da ogni canzone) non si copiano.
static func plan_layout(entries: PackedStringArray, source_name: String) -> Dictionary:
	var plan: Dictionary = {"ok": false, "error": "", "map": {}, "packs": PackedStringArray(), "songs": PackedStringArray()}

	# 1. pulizia. Il controllo di sicurezza vale per TUTTE le voci, anche per la spazzatura:
	# un archivio con un percorso malevolo è sospetto per intero.
	var clean: Dictionary = {}  # voce originale -> percorso relativo pulito
	for e in entries:
		if e.ends_with("/") or e.ends_with("\\"):
			continue
		var rel: String = OszImporter.safe_relative_path(e)
		if rel == "":
			plan["error"] = "Percorso non sicuro nel pacchetto, importazione annullata: " + e
			return plan
		if is_junk_path(rel):
			continue
		clean[e] = rel

	# 2. cartelle-canzone ("" = radice)
	var song_dirs: Dictionary = {}
	for e: String in clean:
		var ext: String = (clean[e] as String).get_extension().to_lower()
		if ext == "sm" or ext == "ssc":
			song_dirs[(clean[e] as String).get_base_dir()] = true
	if song_dirs.is_empty():
		plan["error"] = "Il pacchetto non contiene chart .sm o .ssc"
		return plan

	# 3. pack e nome di ogni canzone. Si lavora in ordine alfabetico così le collisioni
	# e la grafia scelta per i pack sono sempre le stesse (piano deterministico).
	var fallback: String = fallback_pack_name(source_name)
	var sorted_dirs: Array = song_dirs.keys()
	sorted_dirs.sort()
	var pack_spelling: Dictionary = {}  # pack in minuscolo -> prima grafia vista
	var used_targets: Dictionary = {}   # "pack/canzone" in minuscolo -> true
	var dest_of_dir: Dictionary = {}    # cartella-canzone -> "pack/canzone"
	var pack_of_parent: Dictionary = {} # cartella genitore -> pack (per i banner)
	var packs: Dictionary = {}
	var songs: PackedStringArray = PackedStringArray()
	for d: String in sorted_dirs:
		var pack: String = fallback
		var song: String = fallback
		if d != "":
			song = OszImporter.sanitize_name(d.get_file())
			pack = pack_name_for_parent(d.get_base_dir(), fallback)
		# Windows e macOS non distinguono maiuscole: "Pack" e "pack" sarebbero la stessa
		# cartella, quindi si tiene la prima grafia per non spezzare il pack in due.
		var pack_key: String = pack.to_lower()
		if pack_spelling.has(pack_key):
			pack = pack_spelling[pack_key]
		else:
			pack_spelling[pack_key] = pack
		var target: String = _unique_target(pack, song, used_targets)
		dest_of_dir[d] = target
		if d != "":
			pack_of_parent[d.get_base_dir()] = pack
		packs[pack] = true
		songs.append(target)

	# 4-5. destinazione di ogni file
	var map: Dictionary = {}
	var sorted_entries: Array = clean.keys()
	sorted_entries.sort()
	for e: String in sorted_entries:
		var rel2: String = clean[e]
		var d2: String = _deepest_song_dir(rel2.get_base_dir(), song_dirs)
		if d2 != "" or song_dirs.has(""):
			# file di una canzone (anche nelle sue sottocartelle)
			var inner: String = rel2 if d2 == "" else rel2.substr(d2.length() + 1)
			map[e] = String(dest_of_dir[d2]).path_join(inner)
		elif pack_of_parent.has(rel2.get_base_dir()) and is_pack_asset(rel2):
			# banner/Pack.ini accanto alle canzoni: radice del pack
			map[e] = String(pack_of_parent[rel2.get_base_dir()]).path_join(rel2.get_file())
		# altrimenti: file fuori da ogni canzone e non asset del pack, non serve

	var pack_list: PackedStringArray = PackedStringArray(packs.keys())
	pack_list.sort()
	songs.sort()
	plan["ok"] = true
	plan["map"] = map
	plan["packs"] = pack_list
	plan["songs"] = songs
	return plan


## true se il percorso passa per una cartella/file di sistema da ignorare.
static func is_junk_path(rel: String) -> bool:
	for seg: String in rel.split("/", false):
		var low: String = seg.to_lower()
		if low in JUNK_SEGMENTS or low.begins_with("._"):
			return true
	return false


## true per i file che, accanto alle canzoni, descrivono il pack (banner, Pack.ini, group.ini).
static func is_pack_asset(rel: String) -> bool:
	var file: String = rel.get_file().to_lower()
	return file in PACK_INFO_FILES or file.get_extension() in PACK_IMAGE_EXTENSIONS


## true per i contenitori generici ("Songs", "Packs"...) che non sono un nome di pack.
static func is_generic_container(dir_name: String) -> bool:
	return dir_name.strip_edges().to_lower() in GENERIC_CONTAINERS


## Nome della sorgente pulito, o DEFAULT_PACK se è vuoto o è un contenitore generico.
static func fallback_pack_name(source_name: String) -> String:
	# il controllo sul vuoto va fatto prima di sanitize_name, che non restituisce mai ""
	if source_name.strip_edges() == "" or is_generic_container(source_name):
		return DEFAULT_PACK
	var s: String = OszImporter.sanitize_name(source_name)
	return DEFAULT_PACK if is_generic_container(s) else s


## Pack di una canzone la cui cartella genitore è parent_dir.
static func pack_name_for_parent(parent_dir: String, fallback: String) -> String:
	if parent_dir == "":
		return fallback  # "Canzone/*.sm": il pack è la sorgente stessa
	var base: String = parent_dir.get_file()
	if is_generic_container(base):
		return fallback  # "Songs/Canzone/*.sm"
	return OszImporter.sanitize_name(base)


## "pack/canzone" libero: se è già preso aggiunge " (2)", " (3)"... (confronto senza maiuscole).
static func _unique_target(pack: String, song: String, used: Dictionary) -> String:
	var candidate: String = pack.path_join(song)
	var n: int = 2
	while used.has(candidate.to_lower()):
		candidate = pack.path_join("%s (%d)" % [song, n])
		n += 1
	used[candidate.to_lower()] = true
	return candidate


## La cartella-canzone più profonda che contiene dir ("" se è la radice o non ce n'è).
static func _deepest_song_dir(dir: String, song_dirs: Dictionary) -> String:
	var d: String = dir
	while true:
		if song_dirs.has(d):
			return d
		if d == "":
			return ""
		d = d.get_base_dir()
	return ""
