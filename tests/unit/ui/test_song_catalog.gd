extends TestCase

const Catalog := preload("res://src/ui/logic/song_catalog.gd")
const Latest := preload("res://src/ui/logic/latest_job.gd")
const Loader := preload("res://src/ui/logic/preview_loader.gd")


func _fixture(count: int) -> Array[BeatmapInfo]:
	var data: Array[BeatmapInfo] = []
	for i in count:
		var b := BeatmapInfo.new()
		b.title = "Città Tamburi %05d" % (count - i / 2)
		b.artist = "Autore %d" % (i % 7)
		b.pack_name = "Pack"
		b.folder_path = "user://songs/Pack/set%d" % (i / 2)
		b.osu_path = b.folder_path.path_join("song.ssc#%d" % (i % 2))
		b.version = "V%d" % (i % 2)
		b.mode = BeatmapData.Mode.MANIA
		b.bpm_dominant = 120 + i % 12
		b.duration_ms = 90000 + i
		b.object_count = 500 - i % 100
		data.append(b)
	return data


func test_parita_ricerca_e_varianti() -> void:
	var data := _fixture(40)
	var catalog := Catalog.new(data)
	for q in ["", "città 00040", "tamburri", "Autore 3", "zzzzzzzzzz"]:
		for mode in [-1, BeatmapData.Mode.MANIA]:
			for order in SongListLogic.SORT_KEYS:
				var expected := SongListLogic.build(data, q, mode, order)
				assert_eq(catalog.build_layout(q, mode, order).groups, expected)
	var layout := catalog.build_layout("", -1, "title")
	assert_eq(layout.index.size(), 40)
	for b in data:
		var i: int = layout.index[b.osu_path]
		assert_eq(layout.charts[i], b)
		assert_eq(layout.rows[layout.chart_rows[i]], -1 - layout.slot_of[i])
	assert_eq(catalog.sets.size(), 20)
	assert_eq(catalog.packs.size(), 1)
	assert_eq(catalog.modes.size(), 1)


func test_indice_10k_worker() -> void:
	var catalog := Catalog.new(_fixture(10000))
	for query in ["", "09999", "tamburri"]:
		var job := catalog.prepare(query, -1, "title")
		var before := Time.get_ticks_usec()
		job.start()
		job.collect()
		print("    [catalogo] 10k '%s': %d righe chart in %.1f ms" % [
				query, job.layout.charts.size(), (Time.get_ticks_usec() - before) / 1000.0])
		assert_eq(job.layout.charts.size(), 2 if query == "09999" else 10000)


class Stub extends RefCounted:
	var starts := 0
	var done := false
	var collected := 0

	func start() -> void:
		starts += 1

	func is_done() -> bool:
		return done

	func collect() -> void:
		collected += 1


func test_obsoleti_uscita_e_ritorno() -> void:
	var q := Latest.new()
	var a := Stub.new()
	var b := Stub.new()
	var c := Stub.new()
	q.submit(a)
	q.submit(b)
	q.submit(c)
	assert_eq(q.poll(), null)
	a.done = true
	assert_eq(q.poll(), null)
	assert_eq(a.collected, 1)
	assert_eq(b.starts, 0)
	assert_eq(c.starts, 1)
	q.submit(b)
	var retired := q.detach()
	assert_eq(retired, c)
	assert_eq(q.pending, null)
	retired.collect()
	assert_eq(q.poll(), null)
	b.done = true
	q.submit(b)
	assert_eq(q.poll(), b)
	assert_eq(q.poll(), null)


func test_lru_peso_e_identita_audio() -> void:
	var cache := LruCache.new(4, 10)
	cache.put("a", null, 6)
	cache.put("a", null, 4)
	cache.put("b", null, 6)
	cache.get_value("a")
	assert_eq(cache.put("c", null, 5), ["b"])
	assert_eq(cache.bytes_used, 9)
	cache.put("d", null, 100)
	assert_eq(cache.size(), 1)
	cache.clear()
	assert_eq(cache.bytes_used, 0)
	var loader := Loader.new()
	var pair := _fixture(2)
	for info in pair:
		info.audio_path = "shared.ogg"
	loader.maps.put(pair[0].osu_path, null)
	loader.audio.put("shared.ogg", null)
	assert_true(loader.ready(pair[0]))
	assert_true(not loader.ready(pair[1]))
	loader.reset()
	assert_true(not loader.ready(pair[0]))


func test_miniature_worker_e_cache() -> void:
	var cover := preload("res://src/ui/logic/cover_job.gd")
	var path := "user://test_thumb_%d.png" % Time.get_ticks_usec()
	var original := Image.create_empty(720, 360, false, Image.FORMAT_RGBA8)
	original.fill(Color.CORNFLOWER_BLUE)
	assert_eq(original.save_png(path), OK)
	for i in 2:
		var job := cover.new(path, 128)
		job.start()
		job.collect()
		assert_eq(job.image.get_size(), Vector2i(128, 64))
		assert_eq(job.disk_hit, i == 1)
	var other := cover.new(path, 256)
	other.start()
	other.collect()
	assert_eq(other.image.get_size(), Vector2i(256, 128))
	assert_true(not other.disk_hit)
	# Carosello: solo il quadrato centrale, a grandezza piena, anche quando torna dal disco.
	for i in 2:
		var square := cover.new(path, 256, true)
		square.start()
		square.collect()
		assert_eq(square.image.get_size(), Vector2i(256, 256))
		assert_eq(square.image.get_format(), Image.FORMAT_RGBA8, "pronta per la scheda grafica")
		assert_eq(square.disk_hit, i == 1)
	DirAccess.remove_absolute(path)


func test_pack_omonimi_e_fasce() -> void:
	var data := _fixture(6)
	for i in data.size():
		var b := data[i]
		var root := "res://" if i < 2 else "user://"
		b.folder_path = root + "songs/Pack/set%d" % (i / 2)
		b.osu_path = b.folder_path.path_join("song.ssc#%d" % (i % 2))
		b.duration_ms = 100000
		b.object_count = [0,499,500,999,1000,2000][i]
	var c := Catalog.new(data)
	var all := c.build_layout("",-1,"title")
	assert_eq(all.pack_keys.size(),3)
	assert_eq(all.view("res://songs/Pack").charts.size(),2)
	assert_eq(all.view("user://songs/Pack").charts.size(),4)
	for band in [1,2,3]:
		assert_eq(c.build_layout("",-1,"title",band).charts.size(),2)
	assert_eq(c.build_layout("",-1,"title").charts.size(),6)
	assert_eq(Catalog.new([]).build_layout("",-1,"title").charts.size(),0)


func test_titoli_equivalenti_e_catalogo_vuoto() -> void:
	var data := _fixture(4)
	for i in data.size():
		data[i].title_unicode = ["Èco", "èCO", "Alba", "Èco"][i]
		data[i].duration_ms = 100000
		data[i].object_count = [800, 500, 300, 500][i]
		data[i].version = ["A", "B", "C", "A"][i]
	var original := data.duplicate()
	assert_eq(SongListLogic.sorted(data, "title"), [data[2], data[3], data[1], data[0]])
	assert_eq(data, original)
	var empty := Catalog.new([])
	assert_eq(empty.build_layout("tamburri", -1, "title").charts.size(), 0)


func test_etterna_gruppi_e_proiezione() -> void:
	var data := _fixture(800)
	for i in data.size():
		var b := data[i]
		b.title = "Brano %03d" % (i / 8)
		b.folder_path = "user://songs/Luna/%03d" % (i / 8)
		b.osu_path = b.folder_path.path_join("map.ssc#%d" % (i % 8))
		b.audio_path = b.folder_path.path_join("song.ogg")
	var layout := Catalog.new(data).build_layout("", -1, "title")
	assert_eq(layout.rows.size(), 100)
	assert_eq(layout.slots.size(), 100)
	var key := SongListLogic.set_key(layout.slots[1])
	var open := layout.project({key: true})
	assert_eq(open.row_count(), 108)
	assert_eq(layout.rows.size(), 100)
	var b2 := layout.charts[9]
	assert_eq(open.entry(open.chart_row(9)), 9)
	var first_key := SongListLogic.set_key(layout.slots[0])
	var both := layout.project({key: true, first_key: true})
	assert_eq(both.row_count(), 116)
	assert_eq(both.entry(9), -2)
	assert_eq(both.chart_row(9), 11)
	assert_eq(both.offset(9), 562.0)
	assert_eq(both.offset(10), 630.0)
	assert_eq(both.offset(18), 1124.0)
	assert_eq(layout.preferred(1, {key: b2.osu_path}), b2)
	assert_eq(layout.preferred(1, {key: "assente"}), layout.slots[1])
	assert_eq(layout.preferred(2, {key: b2.osu_path}), layout.slots[2])
	data[0].audio_path = "user://altro.ogg"
	data[1].osu_path = "user://songs/Luna/000/a.osu"
	data[2].osu_path = "user://songs/Luna/000/b.osu"
	var mixed := Catalog.new(data).build_layout("", -1, "title")
	assert_eq(mixed.groups.size(), 102)
	assert_eq(mixed.slots.size(), 102)
	assert_eq(mixed.rows.size(), 102)
	var projection := mixed.project({key: true})
	for i in mixed.charts.size():
		var row := projection.chart_row(i)
		var entry := projection.entry(row)
		if entry >= 0:
			assert_eq(entry, i)
		else:
			assert_eq(mixed.groups[-entry-1].key, SongListLogic.set_key(mixed.charts[i]))


func test_mixed_osu_sets_and_etterna() -> void:
	var maps := _fixture(4)
	for i in [2, 3]:
		maps[i].pack_name = "Altro"
		maps[i].folder_path = "user://songs/Altro/set"
		maps[i].osu_path = maps[i].folder_path.path_join("a.sm#%d" % i)
	for i in 6:
		var b := BeatmapInfo.new()
		b.title = "Omonimo"
		b.mode = BeatmapData.Mode.MANIA
		b.folder_path = "user://songs/" + ("a" if i < 5 else "b")
		b.osu_path = b.folder_path.path_join("%d.osu" % i)
		b.background_path = "%d.png" % i
		b.beatmap_set_id = 88 if i < 5 else 89
		b.version = "Livello%d" % i
		maps.append(b)
	var key := SongListLogic.set_key(maps[4])
	var catalog := Catalog.new(maps)
	for order in ["title", "bpm"]:
		var view := catalog.build_layout("", -1, order)
		assert_eq(view.rows.size(), 4)
		assert_eq(view.slots.size(), 4)
		assert_eq(view.by_folder[key].size(), 5)
		var expanded := view.project({key: true})
		assert_eq(expanded.row_count(), 9)
		for info: BeatmapInfo in view.by_folder[key]:
			var index: int = view.index[info.osu_path]
			assert_eq(expanded.entry(expanded.chart_row(index)), index)
			assert_eq(view.preferred(view.slot_of[index], {key: info.osu_path}), info)
		assert_eq(view.project({}).row_count(), 4)
		assert_true(view.pack_names.has("osu"))
	var filtered := catalog.build_layout("Livello4", -1, "title")
	assert_eq(filtered.charts.size(), 1)
	assert_eq(filtered.artwork[key], "0.png")
	for i in range(4, 10):
		maps[i].beatmap_set_id = -1 if i % 2 else 0
	maps.reverse()
	assert_eq(Catalog.new(maps).build_layout("", -1, "title").slots.size(), 4)
	maps[1].mode = BeatmapData.Mode.TAIKO
	assert_false(Catalog.new(maps).build_layout("", -1, "title").index.has(maps[1].osu_path), "modalità non giocabile esclusa")
