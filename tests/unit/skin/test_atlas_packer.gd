## Test del packer MaxRects, delle operazioni sulle immagini e della risoluzione dei file.
extends TestCase


func test_packing_senza_sovrapposizioni() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var sizes: Array[Vector2i] = []
	for i in 300:
		sizes.append(Vector2i(rng.randi_range(4, 400), rng.randi_range(4, 400)))
	sizes.append(Vector2i(2, 1500))    # corpo LN stretto e alto
	sizes.append(Vector2i(1900, 300))  # barra larga
	var p: AtlasPacker = AtlasPacker.pack(sizes, 2048, 2)
	assert_true(p.page_count >= 1)
	var by_page: Dictionary = {}
	for i in sizes.size():
		assert_false(p.placements[i].is_empty(), "tutti piazzati (%d)" % i)
		var r: Rect2i = p.padded_rect(i, sizes[i])
		var page: int = p.placements[i]["page"]
		assert_true(r.position.x >= 0 and r.position.y >= 0 and r.end.x <= 2048 and r.end.y <= 2048, "dentro la pagina")
		assert_true(r.end.x <= p.page_sizes[page].x and r.end.y <= p.page_sizes[page].y, "dentro la parte usata")
		if not by_page.has(page):
			by_page[page] = []
		(by_page[page] as Array).append(r)
	for page in by_page:
		var rects: Array = by_page[page]
		for a in rects.size():
			for b in range(a + 1, rects.size()):
				assert_false((rects[a] as Rect2i).intersects(rects[b]), "nessuna sovrapposizione (bordi estrusi compresi)")


func test_packing_densita_e_misure() -> void:
	var sizes: Array[Vector2i] = []
	for i in 64:
		sizes.append(Vector2i(124, 124))  # 128 con il padding: 16×4 = 64 in una pagina 2048×512
	var p: AtlasPacker = AtlasPacker.pack(sizes, 2048, 2)
	assert_eq(p.page_count, 1)
	var used: Vector2i = p.page_sizes[0]
	assert_true(used.x * used.y <= 2048 * 2048 / 4 * 3 / 2, "pagina ritagliata alla parte usata (%s)" % used)
	assert_eq(p.placements[0]["position"].x % 128, 2, "posizione dei pixel utili spostata del padding")


func test_packing_troppo_grande() -> void:
	var sizes: Array[Vector2i] = [Vector2i(2046, 10), Vector2i(10, 10)]
	var p: AtlasPacker = AtlasPacker.pack(sizes, 2048, 2)
	assert_true(p.placements[0].is_empty(), "2046 + 4 di padding non entra: lo gestisce il chiamante")
	assert_false(p.placements[1].is_empty())


func test_estrusione_bordi() -> void:
	var src := Image.create_empty(4, 3, false, Image.FORMAT_RGBA8)
	src.fill(Color.BLUE)
	src.set_pixel(0, 0, Color.RED)
	src.set_pixel(3, 2, Color.GREEN)
	var page := Image.create_empty(16, 16, false, Image.FORMAT_RGBA8)
	SkinImageOps.blit_extruded(page, src, Vector2i(5, 5), 2)
	assert_eq(page.get_pixel(5, 5), Color.RED)
	assert_eq(page.get_pixel(3, 3), Color.RED, "angolo in alto a sinistra esteso")
	assert_eq(page.get_pixel(5, 3), Color.RED, "bordo superiore ripetuto")
	assert_eq(page.get_pixel(10, 9), Color.GREEN, "angolo in basso a destra esteso")
	assert_eq(page.get_pixel(7, 9), Color.BLUE, "bordo inferiore ripetuto")
	assert_eq(page.get_pixel(2, 5).a, 0.0, "oltre i 2 px resta trasparente")


func test_rifilatura_e_ritaglio_centrato() -> void:
	var img := Image.create_empty(100, 50, false, Image.FORMAT_RGBA8)
	img.fill_rect(Rect2i(10, 5, 30, 20), Color.WHITE)
	var t: Dictionary = SkinImageOps.trim(img)
	assert_eq((t["image"] as Image).get_size(), Vector2i(30, 20))
	assert_eq(t["offset"], Vector2i(10, 5))
	var empty: Dictionary = SkinImageOps.trim(Image.create_empty(8, 8, false, Image.FORMAT_RGBA8))
	assert_eq((empty["image"] as Image).get_size(), Vector2i(1, 1))
	var c: Image = SkinImageOps.crop_centre(Image.create_empty(400, 100, false, Image.FORMAT_RGBA8), 320, 320)
	assert_eq(c.get_size(), Vector2i(320, 100))


func test_percy_taglio() -> void:
	var img := Image.create_empty(16, 6000, false, Image.FORMAT_RGBA8)
	img.fill_rect(Rect2i(0, 5000, 16, 1000), Color.RED)
	var r: Dictionary = SkinImageOps.percy_cut(img, 2048)
	assert_eq((r["image"] as Image).get_height(), 1000)
	assert_eq(int(r["cut_px"]), 5000)
	var tall := Image.create_empty(8, 9000, false, Image.FORMAT_RGBA8)
	tall.fill_rect(Rect2i(0, 1000, 8, 8000), Color.RED)
	var r2: Dictionary = SkinImageOps.percy_cut(tall, 2048)
	assert_eq((r2["image"] as Image).get_height(), 2048)
	assert_almost(float(r2["y_scale"]), 8000.0 / 2048.0)


func test_resolver_regole() -> void:
	var index: Dictionary = {
		"mania-note1@2x.png": "/a", "mania-note1.png": "/b",
		"lightingn-0@2x.png": "/l0", "lightingn-1.png": "/l1", "lightingn-3.png": "/l3",
		"note/freccia.png": "/f", "mania-hit300g-0.png": "/h",
		"pippidonidle0.png": "/p0", "pippidonidle1.png": "/p1", "taiko-hit0.jpg": "/j",
	}
	assert_eq(SkinResolver.find_image(index, "Mania-Note1")["path"], "/a", "@2x preferita")
	assert_true(SkinResolver.find_image(index, "mania-note1.png")["hd"], "estensione nel nome ignorata")
	assert_eq(SkinResolver.find_image(index, "Note\\FRECCIA")["path"], "/f", "separatore e maiuscole")
	assert_eq(SkinResolver.find_image(index, "taiko-hit0")["path"], "/j", "anche JPG")
	var anim := SkinElementDef.make("lighting_n", "mania", ["lightingN"], SkinElementDef.FrameMode.ONCE)
	var r: Dictionary = SkinResolver.resolve(anim, index)
	assert_eq((r["frames"] as Array).size(), 2, "si ferma al primo indice mancante (2)")
	assert_true(r["frames"][0]["hd"])
	assert_false(r["frames"][1]["hd"], "ogni fotogramma sceglie @2x o normale")
	var stat := SkinElementDef.make("hit300g", "mania", ["mania-hit300g"])
	assert_eq(SkinResolver.resolve(stat, index)["frames"][0]["path"], "/h", "statico: ripiego sul fotogramma 0")
	var fb := SkinElementDef.make("note0", "mania", ["inesistente", "mania-note1"])
	assert_eq(int(SkinResolver.resolve(fb, index)["level"]), 1, "secondo nome")
	var pip := SkinElementDef.make("pippidon_idle", "taiko", ["pippidonidle"], SkinElementDef.FrameMode.BEAT)
	pip.separator = ""
	assert_eq((SkinResolver.resolve(pip, index)["frames"] as Array).size(), 2)
	assert_true(SkinResolver.resolve(SkinElementDef.make("x", "mania", ["nulla"]), index).is_empty())
