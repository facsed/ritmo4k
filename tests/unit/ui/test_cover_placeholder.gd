extends TestCase

const Placeholder := preload("res://src/ui/logic/cover_placeholder.gd")
const MapBackground := preload("res://src/gameplay/map_background.gd")


func _info(folder: String, version: String) -> BeatmapInfo:
	var b := BeatmapInfo.new()
	b.title = "Prova"
	b.folder_path = folder
	b.osu_path = folder.path_join(version + ".osu")
	b.mode = BeatmapData.Mode.MANIA
	b.key_count = 4
	return b


func test_stesso_set_stessa_copertina() -> void:
	var a := _info("user://songs/set_a", "facile")
	var b := _info("user://songs/set_a", "difficile")
	assert_eq(Placeholder.region(a), Placeholder.region(b), "le difficoltà di un set condividono il riquadro")
	assert_eq(Placeholder.tint(a), Placeholder.tint(b))


func test_riquadro_dentro_l_atlante() -> void:
	var atlas := Rect2(Vector2.ZERO, Vector2(Placeholder.ATLAS.get_size()))
	var cell := atlas.size * 0.5
	for i in 40:
		var r := Placeholder.region(_info("user://songs/set_%d" % i, "v"))
		assert_true(atlas.encloses(r), "riquadro %s fuori dall'atlante" % r)
		assert_eq(r.size, cell - Vector2.ONE * 6)


func test_luce_scurisce_senza_cambiare_tinta() -> void:
	var info := _info("user://songs/set_luce", "v")
	var full := Placeholder.tint(info)
	var dim := Placeholder.tint(info, 0.73)
	assert_true(dim.v < full.v, "la copertina laterale deve essere più scura")
	assert_true(absf(dim.h - full.h) < 0.02, "la tinta deve restare la stessa")


func test_partita_senza_sfondo_usa_la_copertina_del_set() -> void:
	var info := _info("user://songs/set_partita", "v")
	var map := BeatmapData.new()
	map.folder_path = info.folder_path
	map.osu_path = info.osu_path
	var bg: Dictionary = MapBackground.resolve(map, info)
	assert_true(bg.texture is AtlasTexture, "serve un ripiego quando la mappa non ha sfondo")
	assert_eq((bg.texture as AtlasTexture).region, Placeholder.region(info))
	assert_eq(bg.modulate, Placeholder.tint(info))
	# Senza informazioni sul set nessuna immagine inventata.
	assert_true(MapBackground.resolve(map, null).texture == null)
	var other := _info("user://songs/altro", "v")
	assert_true(MapBackground.resolve(map, other).texture == null, "info di un'altra mappa ignorata")
