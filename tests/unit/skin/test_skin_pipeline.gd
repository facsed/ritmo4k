## Test della pipeline di importazione su skin sintetiche generate da codice:
## (a) 4K v2.7 @2x/SD misti, (b) WidthForNoteHeightScale, (c) UpsideDown + KeysUnderNotes +
## NoteBodyStyle, (d) Percy 128×40000, (e) animazioni, (f) Tamburo completo; più cache,
## fallback, importazione asincrona e misure dei tempi.
extends TestCase

const F := preload("res://tests/unit/skin/skin_fixtures.gd")
const CACHE := "user://_test_skin_cache"

var _old_root: String = ""


func before_each() -> void:
	_old_root = SkinCache.root
	SkinCache.root = CACHE
	SkinCache.remove_dir(CACHE)
	SkinLoader.build_options = SkinBuildOptions.new()


func _restore() -> void:
	SkinCache.root = _old_root
	SkinLoader.build_options = null


## Controlla che i fotogrammi di tutte le pagine non si sovrappongano (bordi estrusi compresi).
func _check_no_overlap(m: SkinManifest, extrude: int) -> void:
	var by_page: Dictionary = {}
	var seen: Dictionary = {}
	for k in m.elements:
		for f in (m.elements[k] as SkinElement).frames:
			var r := Rect2i(f.region.position - Vector2i(extrude, extrude), f.region.size + Vector2i(extrude * 2, extrude * 2))
			var id: String = "%d|%s" % [f.page, r]
			if seen.has(id):
				continue  # stesso file condiviso da due elementi
			seen[id] = true
			if bool(m.pages[f.page].get("dedicated", false)):
				continue
			if not by_page.has(f.page):
				by_page[f.page] = []
			(by_page[f.page] as Array).append(r)
	for p in by_page:
		var rects: Array = by_page[p]
		for a in rects.size():
			for b in range(a + 1, rects.size()):
				assert_false((rects[a] as Rect2i).intersects(rects[b]), "sovrapposizione in pagina %d" % p)


func test_a_4k_misto_hd_sd() -> void:
	var dir: String = F.skin_4k_mixed()
	var s: SkinConfig = SkinLoader.load_skin_dir(dir)
	assert_eq(s.skin_name, "Prova A")
	assert_true(s.has_texture("note0") and s.has_texture("note1"))
	var e0: SkinElement = s.element("note0")
	var e1: SkinElement = s.element("note1")
	assert_true(e0.first_frame().hd)
	assert_false(e1.first_frame().hd)
	assert_eq(e0.logical_size(), Vector2(50, 25), "@2x a scala 0,5")
	assert_eq(e1.logical_size(), Vector2(50, 25))
	assert_eq(s.texture("note0").get_width(), 100, "texture() restituisce la dimensione in pixel dell'originale")
	assert_true(s.texture("note0") is AtlasTexture)
	# tasto con bordo trasparente rifilato: la AtlasTexture conserva la dimensione originale
	var key: Texture2D = s.texture("key0")
	assert_eq(Vector2i(key.get_width(), key.get_height()), Vector2i(100, 300))
	var kf: SkinFrame = s.element("key0").first_frame()
	assert_eq(kf.region.size, Vector2i(92, 292), "4 px trasparenti tolti per lato")
	assert_eq(kf.offset, Vector2i(4, 4))
	assert_eq(s.element("note2").first_frame().region, e1.first_frame().region, "stesso file condiviso fra colonne")
	_check_no_overlap(s.manifest, 2)
	var L: ManiaLayout = ManiaLayout.compute(s.spec, Vector2(960, 480), s.manifest.sd_sizes())
	assert_almost(L.note_item(0, 300).rect.size.y, L.note_item(1, 300).rect.size.y, 0.001, "@2x e SD alti uguali")
	var reg: Dictionary = s.frame_region("note0")
	assert_true(reg["texture"] is Texture2D)
	assert_eq(reg["region"], Rect2(e0.first_frame().region))
	assert_eq(s.manifest.pages[0]["group"], "mania")
	assert_true(bool(s.manifest.pages[0]["mipmaps"]), "mipmap generate")
	_restore()


func test_b_width_for_note_height() -> void:
	var s: SkinConfig = SkinLoader.load_skin_dir(F.skin_width_for_note_height())
	assert_almost(s.spec.mania.width_for_note_height_scale, 20.0)
	var L: ManiaLayout = ManiaLayout.compute(s.spec, Vector2(960, 480), s.manifest.sd_sizes())
	assert_almost(L.note_item(0, 200).rect.size.y, 10.0, 0.001)
	assert_almost(L.note_item(1, 200).rect.size.y, 10.0, 0.001, "colonna larga 50, stessa altezza")
	_restore()


func test_c_capovolta() -> void:
	var s: SkinConfig = SkinLoader.load_skin_dir(F.skin_upside_down())
	assert_true(s.upside_down, "campo storico aggiornato")
	assert_true(s.keys_under_notes)
	assert_eq(s.note_body_style, 1)
	assert_eq(s.spec.mania.body_style(1), 2)
	assert_false(s.spec.mania.note_flip_column[2])
	assert_false(s.spec.mania.key_flip_column_down[3])
	var L: ManiaLayout = ManiaLayout.compute(s.spec, Vector2(960, 480), s.manifest.sd_sizes())
	assert_true(L.upscroll)
	assert_eq(L.key_item(0, false).z, 50)
	assert_eq(s.element("noteL0").mode, SkinElementDef.FrameMode.HOLD_LOOP)
	_restore()


func test_d_percy_40000() -> void:
	var dir: String = F.skin_percy()
	var t0: int = Time.get_ticks_usec()
	var s: SkinConfig = SkinLoader.load_skin_dir(dir)
	var ms: float = (Time.get_ticks_usec() - t0) / 1000.0
	assert_true(s.has_texture("noteL0"), "nessun errore di memoria: il corpo esiste")
	var f: SkinFrame = s.element("noteL0").first_frame()
	assert_true(f.region.size.y <= 2048, "altezza nell'atlas <= 2048")
	assert_eq(f.region.size, Vector2i(128, 500), "restano solo i 500 px opachi")
	assert_eq(int(f.percy["cut_px"]), 39500)
	assert_eq(int(f.percy["orig_h"]), 40000)
	assert_eq(s.texture("noteL0").get_height(), 500)
	var meta: Dictionary = s.raw["_ln_meta"]["noteL0"]
	assert_eq(int(meta["cut_px"]), 39500, "metadati compatibili col playfield attuale")
	for p in s.manifest.pages:
		var sz: Array = p["size"]
		assert_true(int(sz[1]) <= 2048, "nessuna pagina più alta di 2048")
	print("    [misura] Percy 128x40000: compilazione %.1f ms" % ms)
	_restore()


func test_e_animazioni() -> void:
	var s: SkinConfig = SkinLoader.load_skin_dir(F.skin_animations())
	var ln: SkinElement = s.element("lighting_n")
	assert_eq(ln.frame_count(), 8)
	assert_eq(s.frame_count("lighting_n"), 8)
	assert_true(ln.frames[3].hd)
	assert_almost(ln.frame_ms, 170.0 / 8.0, 0.001)
	assert_eq(ln.frame_index_at(0.0), 0)
	assert_eq(ln.frame_index_at(170.0 / 8.0 * 3.5), 3)
	assert_eq(ln.frame_index_at(10000.0), 7, "ONCE si ferma sull'ultimo")
	assert_true(ln.is_finished(170.0))
	var hit: SkinElement = s.element("hit300g")
	assert_eq(hit.frame_count(), 12)
	assert_almost(hit.frame_ms, 50.0, 0.001, "20 fps")
	assert_eq(s.animated_texture("hit300g", 125.0), s.frame_texture("hit300g", 2))
	assert_eq(s.element("lighting_l").frame_count(), 1, "immagine singola")
	var light: SkinElement = s.element("stage_light")
	assert_eq(light.frame_count(), 2)
	assert_almost(light.frame_ms, 1000.0 / 30.0, 0.001, "LightFramePerSecond")
	assert_eq(light.frame_index_at(1000.0 / 30.0 * 3.0), 1, "LOOP riparte")
	# AnimationFramerate della skin
	var s2: SkinConfig = SkinLoader.load_skin_dir(F.skin_animations(30))
	assert_almost(s2.element("hit300g").frame_ms, 1000.0 / 30.0, 0.001)
	assert_almost(s2.element("lighting_n").frame_ms, 170.0 / 8.0, 0.001, "lighting non segue AnimationFramerate")
	_restore()


func test_f_tamburo_completo() -> void:
	var s: SkinConfig = SkinLoader.load_skin_dir(F.skin_taiko())
	for key in ["taiko_bar_left", "taiko_bar_right", "taiko_bar_right_glow", "taiko_drum_inner", "taiko_drum_outer",
			"taiko_barline", "taiko_hitcircle", "taiko_hitcircle_overlay", "taiko_roll_middle", "taiko_roll_end",
			"slider_score_point", "taiko_glow", "approachcircle", "taiko_hit0", "taiko_hit100", "taiko_hit300",
			"taiko_hit300k", "taiko_flower_group", "taiko_slider", "spinner_circle", "spinner_approachcircle",
			"spinner_warning", "pippidon_clear", "pippidon_idle"]:
		assert_true(s.has_texture(key), "elemento " + key)
	assert_false(s.has_texture("taiko_bigcircle"), "non fornito: ripiego nel layout")
	for p in s.manifest.pages:
		assert_eq(p["group"], "taiko", "pagine separate per il Tamburo")
	var ov: SkinElement = s.element("taiko_hitcircle_overlay")
	assert_eq(ov.frame_count(), 2)
	assert_eq(ov.mode, SkinElementDef.FrameMode.BEAT)
	assert_eq(ov.frame_for_step(3), 1)
	var clear: SkinElement = s.element("pippidon_clear")
	assert_eq(clear.frame_count(), 7)
	assert_eq(clear.frame_for_step(8), 6, "ordine 0 1 2 3 4 5 6 5 6 ...")
	assert_eq(clear.frame_for_step(14), 0)
	assert_eq(s.element("taiko_flower_group").frame_count(), 2)
	assert_eq(s.element("taiko_hit300").frame_count(), 3)
	var circle: SkinElement = s.element("taiko_hitcircle")
	assert_eq(circle.logical_size(), Vector2(118, 118))
	var L: TaikoLayout = TaikoLayout.compute(s.spec, Rect2(0, 0, 1280, 200), s.manifest.sd_sizes())
	var big: Array[SkinDrawItem] = L.note_items(600.0, true, false)
	assert_eq(big[0].key, "taiko_hitcircle")
	assert_eq(big[0].colour, s.spec.taiko.colour_don)
	assert_eq(big[1].key, "taiko_hitcircle_overlay")
	assert_eq(big[1].colour, Color.WHITE, "overlay non tinto")
	assert_almost(L.explosion_item("taiko_hit100k").rect.size.x, 150.0, 0.001, "100k mancante: ripiego su 100")
	_check_no_overlap(s.manifest, 2)
	_restore()


func test_cache_seconda_apertura_e_invalidazione() -> void:
	var dir: String = F.skin_4k_mixed()
	var opts := SkinBuildOptions.new()
	var r1: Dictionary = SkinLoader.compile_or_load(dir, opts)
	assert_false(bool(r1["from_cache"]))
	var cdir: String = SkinCache.dir_for(SkinCache.skin_id(dir))
	assert_true(FileAccess.file_exists(cdir.path_join("manifest.json")), "manifest salvato")
	assert_true(FileAccess.file_exists(cdir.path_join("page_0.bin")), "pagina salvata")
	var r2: Dictionary = SkinLoader.compile_or_load(dir, opts)
	assert_true(bool(r2["from_cache"]), "seconda apertura dalla cache")
	var m1: SkinManifest = r1["manifest"]
	var m2: SkinManifest = r2["manifest"]
	assert_eq(m2.elements.keys().size(), m1.elements.keys().size())
	assert_eq(m2.element("key0").first_frame().region, m1.element("key0").first_frame().region)
	var img1: Image = (r1["images"] as Array)[0]
	var img2: Image = (r2["images"] as Array)[0]
	assert_eq(img2.get_size(), img1.get_size())
	assert_eq(img2.get_data(), img1.get_data(), "pagina identica dopo il giro su disco (mipmap comprese)")
	# immagine usata modificata (data diversa da quella registrata): ricompilata
	var saved: SkinManifest = SkinCache.load_manifest(cdir)
	assert_true(saved.file_times.has("mania-key1@2x.png"), "date dei file usati nel manifest")
	saved.file_times["mania-key1@2x.png"] = 1
	SkinCache.save_manifest(cdir, saved)
	assert_false(bool(SkinLoader.compile_or_load(dir, opts)["from_cache"]), "immagine cambiata: ricompilata")
	assert_true(bool(SkinLoader.compile_or_load(dir, opts)["from_cache"]))
	# un file in più cambia la firma
	F.png(dir, "mania-stage-bottom.png", 100, 20)
	var r3: Dictionary = SkinLoader.compile_or_load(dir, opts)
	assert_false(bool(r3["from_cache"]), "cartella cambiata: ricompilata")
	assert_true((r3["manifest"] as SkinManifest).has_element("stage_bottom"))
	# opzioni diverse invalidano
	var opts2 := SkinBuildOptions.new()
	opts2.mipmaps = false
	assert_false(bool(SkinLoader.compile_or_load(dir, opts2)["from_cache"]), "opzioni cambiate: ricompilata")
	# cache rovinata: si ricompila senza errori
	var f := FileAccess.open(cdir.path_join("page_0.bin"), FileAccess.WRITE)
	f.store_string("rotto")
	f.close()
	var r4: Dictionary = SkinLoader.compile_or_load(dir, opts2)
	assert_false(bool(r4["from_cache"]))
	assert_not_null(r4["manifest"])
	_restore()


func test_load_by_name_usa_la_cache() -> void:
	var dir: String = F.skin_4k_mixed()
	var s1: SkinConfig = SkinLoader.load_skin_dir(dir)
	assert_false(bool(SkinLoader.last_stats.get("from_cache", true)))
	var s2: SkinConfig = SkinLoader.load_skin_dir(dir)
	assert_true(bool(SkinLoader.last_stats.get("from_cache", false)))
	assert_eq(s2.textures.keys().size(), s1.textures.keys().size())
	assert_eq(s2.texture("key0").get_width(), 100)
	_restore()


func test_fallback_fino_al_procedurale() -> void:
	var dir: String = F.fresh_dir("fallback")
	F.write_text(dir.path_join("skin.ini"), "[General]\nVersion: 2.7\n[Mania]\nKeys: 4\nNoteImage0: mie/nota\nNoteImage1: inesistente\n")
	F.png(dir, "mie/Nota@2x.png", 100, 50)
	F.png(dir, "mania-note2.png", 50, 25)
	F.png(dir, "mania-note1H.png", 50, 20)
	var s: SkinConfig = SkinLoader.load_skin_dir(dir)
	assert_eq(s.element("note0").source_name, "mie/nota", "nome scelto in skin.ini")
	assert_eq(s.element("note0").fallback_level, 0)
	assert_eq(s.element("note1").fallback_level, 1, "nome di skin.ini mancante: nome predefinito")
	assert_eq(s.resolve_key(["noteT0", "noteH0", "note0"]), "noteH0", "coda -> testa")
	assert_eq(s.resolve_key(["noteT1", "noteH1", "note1"]), "note1", "coda -> testa -> nota")
	assert_eq(s.resolve_key(["noteL0"]), "", "corpo mancante: disegno procedurale")
	assert_null(s.texture("stage_left"))
	assert_null(s.element("lighting_n"))
	var b: SkinConfig = SkinLoader.builtin()
	assert_true(b.is_builtin())
	assert_null(b.element("note0"))
	_restore()


func test_skin_senza_ini_e_sottocartella() -> void:
	var dir: String = F.fresh_dir("annidata")
	F.write_text(dir.path_join("Dentro/skin.ini"), "[General]\nName: Annidata\n")
	F.png(dir, "Dentro/mania-note1.png", 50, 25)
	var s: SkinConfig = SkinLoader.load_skin_dir(dir)
	assert_eq(s.skin_name, "Annidata", "scende nell'unica sottocartella")
	assert_almost(s.spec.version, 1.0, 0.001, "skin.ini senza Version = 1.0")
	assert_eq(s.note_body_style, 0, "versione vecchia: corpo stirato")
	var bare: String = F.fresh_dir("senza_ini")
	F.png(bare, "mania-note1.png", 50, 25)
	var s2: SkinConfig = SkinLoader.load_skin_dir(bare)
	assert_almost(s2.spec.version, 2.7, 0.001, "senza skin.ini = latest")
	assert_true(s2.has_texture("note0"))
	_restore()


func test_import_asincrono() -> void:
	var src: String = F.skin_animations()
	var zip_path: String = F.ROOT.path_join("Mia Skin.osk")
	var z := ZIPPacker.new()
	assert_eq(z.open(zip_path), OK)
	for f in DirAccess.get_files_at(src):
		z.start_file(f)
		z.write_file(FileAccess.get_file_as_bytes(src.path_join(f)))
		z.close_file()
	z.start_file("../fuori.txt")  # percorso pericoloso: va ignorato
	z.write_file("x".to_utf8_buffer())
	z.close_file()
	z.close()
	var root: String = F.ROOT.path_join("installate")
	F.remove_dir(root)
	var events: Array = []
	var job: SkinJob = SkinLoader.import_osk_async(zip_path, root)
	job.progress.connect(func(d: int, t: int, ph: String) -> void: events.append(ph))
	job.completed.connect(func(n: String, ok: bool) -> void: events.append("fine:%s:%s" % [n, ok]))
	job.wait()
	assert_true(job.ok, job.error)
	assert_eq(job.skin_name, "Mia Skin")
	assert_true(events.has("fine:Mia Skin:true"), "segnale completed")
	assert_false(FileAccess.file_exists(F.ROOT.path_join("fuori.txt")), "zip-slip bloccato")
	# caricamento asincrono dalla cache appena creata
	var job2: SkinJob = SkinLoader.load_skin_dir_async(root.path_join("Mia Skin"))
	var got: Array = []
	job2.loaded.connect(func(sk: SkinConfig) -> void: got.append(sk))
	job2.wait()
	assert_eq(got.size(), 1, "segnale loaded")
	assert_true(bool(job2.stats.get("from_cache", false)), "l'importazione ha già preparato la cache")
	assert_eq((got[0] as SkinConfig).frame_count("lighting_n"), 8)
	_restore()


func test_misure_tempi() -> void:
	var dir: String = F.skin_large()
	var n: int = F.count_png(dir)
	assert_true(n >= 80, "skin grande: %d PNG" % n)
	var opts := SkinBuildOptions.new()
	var t0: int = Time.get_ticks_usec()
	var r1: Dictionary = SkinLoader.compile_or_load(dir, opts)
	var t_import: float = (Time.get_ticks_usec() - t0) / 1000.0
	var t1: int = Time.get_ticks_usec()
	var s: SkinConfig = SkinLoader.load_skin_dir(dir)
	var t_cache: float = (Time.get_ticks_usec() - t1) / 1000.0
	assert_true(bool(SkinLoader.last_stats.get("from_cache", false)))
	var st: Dictionary = (r1["manifest"] as SkinManifest).stats
	print("    [misura] skin grande: %d PNG @2x, %d pagine, VRAM stimata %.1f MB" % [n, int(st["pages"]), float(st["vram_bytes"]) / 1048576.0])
	print("    [misura] importazione (compilazione + cache): %.1f ms  (decodifica %.1f, packing %.1f, pagine+cache %.1f)" % [t_import, float(st["decode_ms"]), float(st["pack_ms"]), float(st["pages_ms"])])
	var ls: Dictionary = SkinLoader.last_stats
	print("    [misura] apertura dalla cache: %.1f ms (indice+firma %.1f, manifest %.1f, pagine %.1f, GPU e AtlasTexture %.1f)" % [t_cache, float(ls["index_ms"]), float(ls["manifest_ms"]), float(ls["pages_read_ms"]), float(ls["upload_ms"])])
	assert_true(s.textures.size() > 40)
	_check_no_overlap(s.manifest, 2)
	_restore()


func _osk(path: String, files: Dictionary) -> void:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var z := ZIPPacker.new()
	assert_eq(z.open(path), OK)
	for name: String in files:
		z.start_file(name)
		z.write_file((files[name] as String).to_utf8_buffer())
		z.close_file()
	z.close()


## Codex: reimportare una skin con lo stesso nome estraeva sopra la cartella vecchia. Con
## skin.ini prima alla radice e poi in una sottocartella, restava scelta la configurazione vecchia.
func test_reimport_con_lo_stesso_nome_sostituisce_la_skin() -> void:
	var root: String = F.ROOT.path_join("installate_due")
	F.remove_dir(root)
	var first: String = F.ROOT.path_join("a/Blu.osk")
	var second: String = F.ROOT.path_join("b/Blu.osk")
	_osk(first, {"skin.ini": "[General]\nName: Vecchia\n", "vecchia.txt": "x"})
	_osk(second, {"Blu Nuova/skin.ini": "[General]\nName: Nuova\n"})
	var job: SkinJob = SkinLoader.import_osk_async(first, root)
	job.wait()
	var job2: SkinJob = SkinLoader.import_osk_async(second, root)
	job2.wait()
	assert_eq(job2.folder.get_file(), "Blu Nuova", "configurazione della skin nuova")
	assert_false(FileAccess.file_exists(root.path_join("Blu/vecchia.txt")), "niente file della skin vecchia")
	assert_eq(DirAccess.get_directories_at(SkinFiles.staging_root(root)).size(), 0, "niente cartelle temporanee")
	assert_eq(DirAccess.get_directories_at(root).size(), 1, "una sola skin installata")
	_restore()


## Codex: la cartella temporanea «Nome.import» poteva cancellare una skin installata con quel nome.
func test_reimport_non_tocca_una_skin_dal_nome_simile() -> void:
	var root: String = F.ROOT.path_join("installate_tre")
	F.remove_dir(root)
	var other: String = root.path_join("Blu.import")
	DirAccess.make_dir_recursive_absolute(other)
	var f := FileAccess.open(other.path_join("skin.ini"), FileAccess.WRITE)
	f.store_string("[General]\nName: Altra\n")
	f.close()
	var osk: String = F.ROOT.path_join("c/Blu.osk")
	_osk(osk, {"skin.ini": "[General]\nName: Blu\n"})
	var job: SkinJob = SkinLoader.import_osk_async(osk, root)
	job.wait()
	assert_true(job.ok, job.error)
	assert_true(FileAccess.file_exists(other.path_join("skin.ini")), "l'altra skin resta")
	_restore()
