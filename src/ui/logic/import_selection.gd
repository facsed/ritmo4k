## Selezione delle mappe da importare dal PC: filtro, scelte rapide e totali. Logica pura, testata.
## Le voci sono quelle di OsuFolderImporter.find_sets e PackImporter.find_packs.
class_name ImportSelection
extends RefCounted

var items: Array[Dictionary] = []
var query: String = ""
var _on: PackedByteArray = PackedByteArray()
var _texts: PackedStringArray = PackedStringArray()


## Sostituisce le voci di un formato ("osu" o "sm"); le scelte sull'altro restano.
func replace_kind(kind: String, entries: Array[Dictionary]) -> void:
	var kept: Array[Dictionary] = []
	var on: PackedByteArray = PackedByteArray()
	for i in items.size():
		if items[i]["kind"] != kind:
			kept.append(items[i])
			on.append(_on[i])
	for entry in entries:
		kept.append(entry)
		on.append(1 if is_new(entry) else 0)
	items = kept
	_on = on
	_texts = PackedStringArray()
	for entry in items:
		_texts.append(("%s %s %s" % [entry["title"], entry["artist"], entry["name"]]).to_lower())


## Voce mai importata e importabile: senza audio non c'è nessuna chart da copiare.
static func is_new(entry: Dictionary) -> bool:
	return entry["status"] == OsuFolderImporter.Status.NEW and int(entry["charts"]) > 0


func is_on(index: int) -> bool:
	return _on[index] == 1


func set_on(index: int, on: bool) -> void:
	_on[index] = 1 if on else 0


## True se la voce contiene tutte le parole cercate.
func is_visible(index: int) -> bool:
	for word in query.to_lower().split(" ", false):
		if not _texts[index].contains(word):
			return false
	return true


## Indici visibili, eventualmente di un solo formato.
func visible(kind: String = "") -> PackedInt32Array:
	var out: PackedInt32Array = PackedInt32Array()
	for i in items.size():
		if (kind == "" or items[i]["kind"] == kind) and is_visible(i):
			out.append(i)
	return out


## Le scelte rapide toccano solo le voci visibili.
func set_visible(on: bool, kind: String = "") -> void:
	for i in visible(kind):
		set_on(i, on)


func only_new() -> void:
	for i in visible():
		set_on(i, is_new(items[i]))


## Dà alle voci visibili comprese tra due righe lo stato della prima.
func set_range(from: int, to: int) -> void:
	for i in visible():
		if i >= mini(from, to) and i <= maxi(from, to):
			set_on(i, is_on(from))


func chosen(kind: String = "") -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for i in items.size():
		if is_on(i) and (kind == "" or items[i]["kind"] == kind):
			out.append(items[i])
	return out


## Byte da copiare: i file già presenti non contano.
func pending_bytes() -> int:
	var total: int = 0
	for entry in chosen():
		total += int(entry["pending"])
	return total
