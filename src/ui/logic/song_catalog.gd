## Una copia dell'elenco per revisione. I metadati pubblicati sono di sola
## lettura. Un solo Query alla volta prepara gli indici senza accedere a nodi.
extends RefCounted

const Search := preload("res://src/runtime/beatmap_library.gd")
const HEADER_H := 62.0
const DIFF_H := 54.0
const ROW_GAP := 6.0
const GROUP_GAP := 14.0
const ASYNC_THRESHOLD := 256

var infos: Array[BeatmapInfo]
var targets := PackedStringArray()
var packs: Dictionary = {}
var modes: Dictionary = {}
var sets: Dictionary = {}
var covers: Dictionary = {}
var _indexed := false
var _full_layout: Layout
var _full_mode: int
var _full_order: String


func _init(source: Array[BeatmapInfo]) -> void:
	infos = source.duplicate()


func _index() -> void:
	if _indexed:
		return
	targets = Search.search_targets(infos)
	for i in infos.size():
		var info := infos[i]
		var folder: String = SongListLogic.set_key(info)
		if info.background_path != "" and (not covers.has(folder) or info.background_path < String(covers[folder])):
			covers[folder] = info.background_path
		var pack := Layout.pack_id(info)
		packs.get_or_add(pack, []).append(i)
		modes.get_or_add(info.mode, []).append(i)
		sets.get_or_add(folder, []).append(i)
	_indexed = true


func prepare(query: String, mode: int, order: String) -> Query:
	var job := Query.new()
	job.catalog = self
	job.text = query
	job.mode = mode
	job.order = order
	return job


# Una sola vista completa, condivisa anche da query che trovano tutto.
# Search.search con keep_order conserva l'ordine originale.
func build_layout(query: String, mode: int, order: String, band: int = 0) -> Layout:
	_index()
	var found := infos if infos.is_empty() else Search.search(infos, query, true, targets)
	if band != 0:
		found = found.filter(func(info: BeatmapInfo) -> bool:
			var nps := SongListLogic.nps_of(info)
			return (band == 1 and nps < 5) or (band == 2 and nps >= 5 and nps < 10) or (band == 3 and nps >= 10))
	var complete := band == 0 and found.size() == infos.size()
	if complete and _full_layout != null and mode == _full_mode and order == _full_order:
		return _full_layout
	var result := Layout.new(SongListLogic.build_from_search(found, mode, order), true, covers)
	if complete:
		_full_layout = result
		_full_mode = mode
		_full_order = order
	return result


class Query extends RefCounted:
	var catalog: RefCounted
	var text: String
	var mode: int
	var order: String
	var band := 0
	var layout: Layout
	var task := -1

	func start() -> void:
		if catalog.infos.size() < ASYNC_THRESHOLD:
			run()
		else:
			task = WorkerThreadPool.add_task(run, false, "Indice brani")

	func run() -> void:
		layout = catalog.build_layout(text, mode, order, band)

	func is_done() -> bool:
		return task < 0 or WorkerThreadPool.is_task_completed(task)

	func collect() -> void:
		if task >= 0:
			WorkerThreadPool.wait_for_task_completion(task)
			task = -1


## Geometria compatta calcolata prima della pubblicazione. Le intestazioni
## hanno indice negativo, le altre righe puntano alle chart nell'ordine UI.
class Geometry extends RefCounted:
	var rows := PackedInt32Array()
	var offsets := PackedFloat32Array()
	var chart_rows := PackedInt32Array()
	var height := 0.0

	func add_group(i: int, count: int, closed: bool) -> void:
		var header := rows.size()
		offsets.append(height)
		rows.append(-1 - i)
		height += HEADER_H + ROW_GAP
		for j in count:
			if closed:
				chart_rows.append(header)
			else:
				rows.append(chart_rows.size())
				chart_rows.append(rows.size() - 1)
				offsets.append(height)
				height += DIFF_H + ROW_GAP
		height += GROUP_GAP

	# Le espansioni sono inserimenti virtuali. Gli array del catalogo restano
	# condivisi anche su pack grandi. Le chart di un set sono consecutive.
	var inserted_rows := PackedInt32Array()
	var inserted_charts := PackedInt32Array()

	func row_count() -> int:
		return rows.size() + inserted_rows.size()

	func chart_row(chart: int) -> int:
		var k := inserted_charts.bsearch(chart)
		if k < inserted_charts.size() and inserted_charts[k] == chart:
			return inserted_rows[k]
		return chart_rows[chart] + k

	func entry(row: int) -> int:
		var k := inserted_rows.bsearch(row)
		if k < inserted_rows.size() and inserted_rows[k] == row:
			return inserted_charts[k]
		return rows[row - k]

	func offset(row: int) -> float:
		var k := inserted_rows.bsearch(row)
		var shift := k * (DIFF_H + ROW_GAP)
		if k < inserted_rows.size() and inserted_rows[k] == row:
			return offsets[row - k - 1] + HEADER_H + ROW_GAP + shift
		return offsets[row - k] + shift

	func row_height(i: int) -> float:
		return HEADER_H if entry(i) < 0 else DIFF_H


class Layout extends Geometry:
	var groups: Array[Dictionary]
	var charts: Array[BeatmapInfo] = []
	var index: Dictionary = {}
	# Il cursore avanza per brano Etterna o per singola chart osu!.
	var slots: Array[BeatmapInfo] = []
	var slot_of := PackedInt32Array()
	var has_etterna := false
	var artwork: Dictionary = {}
	var pack_keys: Array[String] = [""]
	var pack_names: Array[String] = ["Tutti i pack"]
	var pack_views: Dictionary = {}
	var by_folder: Dictionary = {}

	static func pack_id(info: BeatmapInfo) -> String:
		var folder := info.folder_path if info.folder_path != "" else info.osu_path.get_base_dir()
		if not info.pack_name.is_empty():
			return folder.get_base_dir()
		return info.osu_path.get_slice("://", 0) + "://"

	func view(key: String) -> Layout:
		return pack_views.get(key, self)

	func _init(source: Array[Dictionary], partition: bool = true, covers: Dictionary = {}) -> void:
		artwork = covers
		groups = source
		var partitions: Dictionary = {}
		for i in groups.size():
			var set_infos: Array[BeatmapInfo] = groups[i]["infos"]
			by_folder[groups[i]["key"]] = set_infos
			if partition and not set_infos.is_empty():
				var first := set_infos[0]
				var key := pack_id(first)
				if not partitions.has(key):
					var subset: Array[Dictionary] = []
					partitions[key] = subset
					pack_keys.append(key)
					pack_names.append(first.pack_name if first.pack_name != "" else ("Brani inclusi" if key == "res://" else ("Senza pack" if SongListLogic.is_etterna(first) else "osu")))
				partitions[key].append(groups[i])
			var compact := bool(groups[i].get("etterna", false))
			has_etterna = has_etterna or compact
			add_group(i, set_infos.size(), true)
			for info in set_infos:
				index[info.osu_path] = charts.size()
				if info == set_infos[0]:
					slots.append(info)
				slot_of.append(slots.size() - 1)
				charts.append(info)
		if partitions.size() > 1:
			for key in partitions:
				pack_views[key] = Layout.new(partitions[key], false, covers)

	func project(open: Dictionary) -> Geometry:
		if open.is_empty():
			return self
		var result := Geometry.new()
		result.rows = rows
		result.chart_rows = chart_rows
		result.offsets = offsets
		var ids := PackedInt32Array()
		for key in open:
			if not by_folder.has(key):
				continue
			var variants: Array[BeatmapInfo] = by_folder[key]
			if variants.is_empty():
				continue
			var first: int = index[variants[0].osu_path]
			for i in variants.size():
				ids.append(first + i)
		ids.sort()
		result.inserted_charts = ids
		for i in ids.size():
			result.inserted_rows.append(chart_rows[ids[i]] + 1 + i)
		result.height = height + ids.size() * (DIFF_H + ROW_GAP)
		return result

	func preferred(slot: int, memory: Dictionary) -> BeatmapInfo:
		var first := slots[slot]
		if not memory.is_empty():
			var i: int = index.get(memory.get(SongListLogic.set_key(first), ""), -1)
			if i >= 0 and slot_of[i] == slot:
				return charts[i]
		return first
