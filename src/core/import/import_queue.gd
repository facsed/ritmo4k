## Coda di importazione (v0.6, piano 3.3): logica PURA, senza nodi né disco.
##
## La usa l'autoload ImportService (src/app/import_service.gd), che fa il lavoro vero (copia,
## estrazione, skin) e riferisce qui l'esito di ogni file. Qui si decide:
##  - che tipo di file è (dall'estensione; per gli URI content:// di Android senza estensione
##    il tipo si scopre dopo, dal contenuto: kind_from_archive_entries);
##  - se è un doppione: stesso (percorso, dimensione, data) già in coda, oppure stesso SHA-256
##    già visto in questo gruppo di file;
##  - lo stato di ogni file e il riepilogo ("10 importati · 1 duplicato · 1 errore");
##  - quali file sono falliti, salvabili in JSON per "Riprova falliti".
## Un errore su un file non ferma i successivi.
class_name ImportQueue
extends RefCounted

enum Kind { BEATMAP_OSZ, SKIN_OSK, PACK_ZIP, CHART_FILE, FOLDER, UNKNOWN_URI, UNSUPPORTED }
enum Status { PENDING, RUNNING, DONE, DUPLICATE, FAILED, SKIPPED }


## Un file (o cartella) da importare.
class ImportJob:
	extends RefCounted
	var path: String = ""
	var kind: int = Kind.UNSUPPORTED
	var status: int = Status.PENDING
	## Messaggio per il giocatore (motivo dell'errore, "3 mappe", nome della skin...).
	var message: String = ""
	var size: int = -1
	var mtime: int = -1
	var sha256: String = ""
	## Esito: mappe aggiunte e, per le skin, il nome installato.
	var maps_added: int = 0
	var skin_name: String = ""

	func display_name() -> String:
		var n: String = path.get_file()
		return n if n != "" else path


## Riepilogo di un gruppo di file.
class ImportBatchSummary:
	extends RefCounted
	var total: int = 0
	var imported: int = 0
	var duplicates: int = 0
	var failed: int = 0
	var skipped: int = 0
	var maps: int = 0
	var skins: PackedStringArray = PackedStringArray()

	## Testo breve per il toast: "10 importati · 1 duplicato · 1 errore".
	func text() -> String:
		var parts: PackedStringArray = []
		parts.append("%d %s" % [imported, "importato" if imported == 1 else "importati"])
		if duplicates > 0:
			parts.append("%d %s" % [duplicates, "duplicato" if duplicates == 1 else "duplicati"])
		if failed > 0:
			parts.append("%d %s" % [failed, "errore" if failed == 1 else "errori"])
		if skipped > 0:
			parts.append("%d %s" % [skipped, "ignorato" if skipped == 1 else "ignorati"])
		return " · ".join(parts)


var jobs: Array[ImportJob] = []
var _keys: Dictionary = {}      # chiave (percorso, dimensione, data) -> true
var _hashes: Dictionary = {}    # sha256 -> true (solo per il gruppo corrente)


## Tipo dal percorso. is_dir: il percorso è una cartella (pack già estratto).
static func classify(path: String, is_dir: bool = false) -> int:
	if is_dir:
		return Kind.FOLDER
	if path.begins_with("content://"):
		# Android (SAF): l'URI può non avere estensione; se ce l'ha la usiamo, altrimenti si
		# decide dal contenuto dopo averlo copiato.
		var tail: String = path.get_file().uri_decode()
		var e: String = tail.get_extension().to_lower()
		return _kind_from_ext(e) if e in ["osz", "osk", "zip", "osu", "sm", "ssc"] else Kind.UNKNOWN_URI
	return _kind_from_ext(path.get_extension().to_lower())


static func _kind_from_ext(ext: String) -> int:
	match ext:
		"osz": return Kind.BEATMAP_OSZ
		"osk": return Kind.SKIN_OSK
		"zip": return Kind.PACK_ZIP
		"osu", "sm", "ssc": return Kind.CHART_FILE
	return Kind.UNSUPPORTED


## Tipo di un archivio dal suo elenco di file (per gli URI senza estensione).
## skin.ini in cima → skin; altrimenti .osu → mappa; .sm/.ssc → pack StepMania.
static func kind_from_archive_entries(entries: PackedStringArray) -> int:
	var has_osu: bool = false
	var has_sm: bool = false
	for e in entries:
		var low: String = e.to_lower().replace("\\", "/")
		if low.get_file() == "skin.ini" and low.count("/") <= 1:
			return Kind.SKIN_OSK
		if low.ends_with(".osu"):
			has_osu = true
		elif low.ends_with(".sm") or low.ends_with(".ssc"):
			has_sm = true
	if has_osu:
		return Kind.BEATMAP_OSZ
	if has_sm:
		return Kind.PACK_ZIP
	return Kind.UNSUPPORTED


## Estensione da dare alla copia locale di un file di un certo tipo.
static func extension_for(kind: int) -> String:
	match kind:
		Kind.BEATMAP_OSZ: return "osz"
		Kind.SKIN_OSK: return "osk"
		Kind.PACK_ZIP: return "zip"
	return "bin"


## Accoda un file. size/mtime: dal disco (−1 se ignoti). Restituisce il job, oppure null se lo
## stesso file (percorso, dimensione, data) è già in coda.
func enqueue(path: String, size: int = -1, mtime: int = -1, is_dir: bool = false) -> ImportJob:
	var canonical: String = path.strip_edges().replace("\\", "/")
	var key: String = "%s|%d|%d" % [canonical.to_lower(), size, mtime]
	if _keys.has(key):
		return null
	_keys[key] = true
	var j := ImportJob.new()
	j.path = canonical
	j.size = size
	j.mtime = mtime
	j.kind = classify(canonical, is_dir)
	if j.kind == Kind.UNSUPPORTED:
		j.status = Status.SKIPPED
		j.message = "formato non supportato (servono .osz, .osk o .zip)"
	jobs.append(j)
	return j


## Prossimo file da elaborare (PENDING), segnato RUNNING; null se non ce ne sono.
func next_job() -> ImportJob:
	for j in jobs:
		if j.status == Status.PENDING:
			j.status = Status.RUNNING
			return j
	return null


func has_pending() -> bool:
	for j in jobs:
		if j.status == Status.PENDING or j.status == Status.RUNNING:
			return true
	return false


## Registra lo SHA-256 del file. false = stesso contenuto già importato in questo gruppo
## (il job diventa DUPLICATE e non va elaborato).
func register_hash(j: ImportJob, sha256: String) -> bool:
	j.sha256 = sha256
	if sha256 == "":
		return true
	if _hashes.has(sha256):
		j.status = Status.DUPLICATE
		j.message = "già importato in questo gruppo"
		return false
	_hashes[sha256] = true
	return true


## Il tipo è stato scoperto dal contenuto (URI Android senza estensione).
func set_kind(j: ImportJob, kind: int) -> void:
	j.kind = kind
	if kind == Kind.UNSUPPORTED:
		j.status = Status.SKIPPED
		j.message = "formato non riconosciuto"


func complete(j: ImportJob, ok: bool, message: String = "", maps_added: int = 0, skin_name: String = "") -> void:
	j.status = Status.DONE if ok else Status.FAILED
	j.message = message
	j.maps_added = maps_added
	j.skin_name = skin_name


## Riepilogo di tutti i job finora.
func summary() -> ImportBatchSummary:
	var s := ImportBatchSummary.new()
	s.total = jobs.size()
	for j in jobs:
		match j.status:
			Status.DONE:
				s.imported += 1
				s.maps += j.maps_added
				if j.skin_name != "":
					s.skins.append(j.skin_name)
			Status.DUPLICATE: s.duplicates += 1
			Status.FAILED: s.failed += 1
			Status.SKIPPED: s.skipped += 1
	return s


func done_count() -> int:
	var n: int = 0
	for j in jobs:
		if j.status != Status.PENDING and j.status != Status.RUNNING:
			n += 1
	return n


## Percorsi dei file falliti (per "Riprova falliti").
func failed_paths() -> PackedStringArray:
	var out: PackedStringArray = []
	for j in jobs:
		if j.status == Status.FAILED:
			out.append(j.path)
	return out


## Nuovo gruppo: si dimenticano i job finiti e gli hash (i doppioni valgono per gruppo).
func start_new_batch() -> void:
	jobs.clear()
	_keys.clear()
	_hashes.clear()


static func failed_to_json(paths: PackedStringArray) -> String:
	return JSON.stringify({"version": 1, "failed": Array(paths)})


static func failed_from_json(text: String) -> PackedStringArray:
	var out: PackedStringArray = []
	var js := JSON.new()  # istanza: un file rovinato non stampa errori, si ignora e basta
	if text == "" or js.parse(text) != OK:
		return out
	var d: Variant = js.data
	if d is Dictionary and (d as Dictionary).get("failed") is Array:
		for p in (d as Dictionary)["failed"]:
			out.append(str(p))
	return out
