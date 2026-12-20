## Compila una cartella di skin in pagine atlas pronte per la GPU (e le salva nella cache).
##
## Stadi (tutti fuori dal thread principale se lanciati da SkinJob):
##  1. indice dei file e lettura di skin.ini -> SkinSpec;
##  2. risoluzione degli elementi (SkinResolver) e de-duplicazione dei file condivisi;
##  3. decodifica PNG/JPG IN PARALLELO su WorkerThreadPool, con ritaglio dei cerchi e taglio
##     Percy delle LN PRIMA di creare qualsiasi texture (un PNG da 40.000 px non arriva mai alla GPU);
##  4. se la memoria stimata supera il tetto, dimezza le immagini @2x; rifilatura dei bordi
##     trasparenti; le immagini più grandi di una pagina vanno in una texture dedicata;
##  5. bin packing MaxRects (AtlasPacker) separato per 4K e Tamburo;
##  6. costruzione delle pagine in parallelo: copia con bordi estrusi, mipmap, compressione
##     opzionale, salvataggio in cache.
## Il caricamento sulla GPU (ImageTexture) NON avviene qui: lo fa il thread principale
## (SkinTextureBinder / SkinJob, una pagina per frame).
class_name SkinBuildPipeline
extends RefCounted


## Un file immagine da decodificare (condiviso fra gli elementi che lo usano).
class SourceImage:
	extends RefCounted
	var path: String = ""
	var rel: String = ""
	var hd: bool = false
	var group: String = "mania"
	var percy: bool = false
	var trim: bool = true
	var max_logical: float = 0.0
	var ok: bool = false
	var mtime: int = 0
	var image: Image = null
	var texel_scale: float = 1.0
	var full_size: Vector2i = Vector2i.ZERO
	var offset: Vector2i = Vector2i.ZERO
	var empty: bool = false
	var percy_meta: Dictionary = {}
	var dedicated: bool = false
	var page: int = -1
	var position: Vector2i = Vector2i.ZERO


## Una pagina in costruzione.
class PageJob:
	extends RefCounted
	var group: String = "mania"
	var size: Vector2i = Vector2i.ZERO
	var sources: Array[int] = []
	var dedicated: bool = false
	var image: Image = null
	var format: String = "rgba8"


var folder: String = ""
var options: SkinBuildOptions = SkinBuildOptions.new()
## Cartella della cache in cui salvare ("" = non salvare).
var cache_dir: String = ""
## Risultati
var manifest: SkinManifest = null
var spec: SkinSpec = null
var page_images: Array[Image] = []
var error: String = ""

var _index: Dictionary = {}
var _sources: Array[SourceImage] = []
var _pages: Array[PageJob] = []
var _downscale_hd: bool = false
var _mutex := Mutex.new()
var _done: int = 0
var _total: int = 1
var _phase: String = ""


static func create(p_folder: String, p_options: SkinBuildOptions, p_cache_dir: String) -> SkinBuildPipeline:
	var p := SkinBuildPipeline.new()
	p.folder = p_folder
	p.options = p_options if p_options != null else SkinBuildOptions.new()
	p.cache_dir = p_cache_dir
	return p


## Avanzamento attuale: { "done": int, "total": int, "phase": String } (sicuro da altri thread).
func get_progress() -> Dictionary:
	_mutex.lock()
	var d: Dictionary = {"done": _done, "total": _total, "phase": _phase}
	_mutex.unlock()
	return d


func _set_phase(phase: String, total: int) -> void:
	_mutex.lock()
	_phase = phase
	_total = maxi(1, total)
	_done = 0
	_mutex.unlock()


func _tick() -> void:
	_mutex.lock()
	_done += 1
	_mutex.unlock()


## Esegue tutti gli stadi. Blocca il thread chiamante (usa i thread del pool per il lavoro pesante).
## index: indice dei file già calcolato (opzionale). signature: firma della cartella da salvare.
func build(index: Dictionary = {}, signature: String = "") -> bool:
	var t0: int = Time.get_ticks_usec()
	_set_phase("indice", 1)
	_index = index if not index.is_empty() else SkinFiles.build_index(folder)
	var has_ini: bool = _index.has("skin.ini")
	var raw: Dictionary = SkinIni.parse(FileAccess.get_file_as_string(_index["skin.ini"])) if has_ini else {}
	spec = SkinSpec.from_raw(raw, has_ini)
	manifest = SkinManifest.new()
	manifest.folder = folder
	manifest.signature = signature
	manifest.skin_id = SkinCache.skin_id(folder)
	manifest.options = options.to_dict()
	manifest.raw_ini = raw
	manifest.has_ini = has_ini

	# 2. risoluzione degli elementi e de-duplicazione dei file
	var defs: Array[SkinElementDef] = spec.element_defs()
	var refs: Array[Dictionary] = []  # { def, name, level, sources: Array[int] }
	var by_key: Dictionary = {}       # chiave di trattamento -> indice in _sources
	for def in defs:
		var r: Dictionary = SkinResolver.resolve(def, _index)
		if r.is_empty():
			continue
		var src_ids: Array[int] = []
		for f in r["frames"]:
			var fd: Dictionary = f
			var k: String = "%s|%s|%d|%d|%f" % [fd["path"], def.group, int(def.percy), int(def.trim), def.max_logical]
			if not by_key.has(k):
				var s := SourceImage.new()
				s.path = fd["path"]
				s.rel = fd["rel"]
				s.hd = fd["hd"]
				s.group = def.group
				s.percy = def.percy
				s.trim = def.trim
				s.max_logical = def.max_logical
				by_key[k] = _sources.size()
				_sources.append(s)
			src_ids.append(int(by_key[k]))
		refs.append({"def": def, "name": r["name"], "level": r["level"], "sources": src_ids})
	var t_resolve: int = Time.get_ticks_usec()

	# 3. decodifica in parallelo
	_set_phase("decodifica", _sources.size())
	_run_group(_decode_task, _sources.size(), "Skin: decodifica immagini")
	var t_decode: int = Time.get_ticks_usec()

	# 4. tetto di memoria, rifilatura, immagini fuori misura
	_downscale_hd = _estimated_bytes() > options.vram_budget_mb * 1024.0 * 1024.0
	_set_phase("preparazione", _sources.size())
	_run_group(_prepare_task, _sources.size(), "Skin: preparazione immagini")

	# 5. packing per gruppo
	_set_phase("packing", 1)
	_pack()
	var t_pack: int = Time.get_ticks_usec()

	# 6. pagine in parallelo (+ salvataggio in cache)
	_set_phase("pagine", _pages.size())
	_run_group(_page_task, _pages.size(), "Skin: pagine atlas")
	var t_pages: int = Time.get_ticks_usec()

	# manifest
	for i in _pages.size():
		var pj: PageJob = _pages[i]
		page_images.append(pj.image)
		manifest.pages.append({
			"group": pj.group, "size": [pj.image.get_width(), pj.image.get_height()],
			"file": "page_%d.bin" % i, "format": pj.format, "mipmaps": pj.image.has_mipmaps(),
			"dedicated": pj.dedicated,
		})
	for s in _sources:
		manifest.file_times[s.rel] = s.mtime
	for ref in refs:
		var e: SkinElement = _make_element(ref)
		if e != null:
			manifest.elements[e.key] = e
	manifest.stats = {
		"images": _sources.size(),
		"pages": _pages.size(),
		"downscaled_hd": _downscale_hd,
		"resolve_ms": (t_resolve - t0) / 1000.0,
		"decode_ms": (t_decode - t_resolve) / 1000.0,
		"pack_ms": (t_pack - t_decode) / 1000.0,
		"pages_ms": (t_pages - t_pack) / 1000.0,
		"vram_bytes": manifest.estimated_vram_bytes(),
	}
	if cache_dir != "":
		SkinCache.save_manifest(cache_dir, manifest)
	manifest.stats["total_ms"] = (Time.get_ticks_usec() - t0) / 1000.0
	# le immagini sorgente non servono più: liberiamo la RAM subito
	for s in _sources:
		s.image = null
	_set_phase("fatto", 1)
	return true


func _run_group(task: Callable, count: int, description: String) -> void:
	if count <= 0:
		return
	if not options.parallel or count == 1:
		for i in count:
			task.call(i)
		return
	var id: int = WorkerThreadPool.add_group_task(task, count, -1, true, description)
	WorkerThreadPool.wait_for_group_task_completion(id)


# ------------------------------------------------------------------ stadi per immagine

## Decodifica il file i, ritaglia i cerchi troppo grandi e applica il taglio Percy.
func _decode_task(i: int) -> void:
	var s: SourceImage = _sources[i]
	s.mtime = FileAccess.get_modified_time(s.path)
	var img: Image = SkinImageOps.decode(FileAccess.get_file_as_bytes(s.path), s.path)
	if img == null:
		push_warning("[Skin] immagine illeggibile: " + s.path)
		_tick()
		return
	SkinImageOps.to_rgba8(img)
	s.texel_scale = 0.5 if s.hd else 1.0
	if s.max_logical > 0.0:
		var max_px: int = ceili(s.max_logical / s.texel_scale)
		img = SkinImageOps.crop_centre(img, max_px, max_px)
	if s.percy and img.get_height() > options.max_ln_height:
		var r: Dictionary
		if not s.trim and SkinImageOps.uniform_body_end(img, options.max_ln_height):
			# La coda può essere parte del corpo. Conserva il margine originale
			# separatamente per ancorare il primo pixel visibile al rilascio.
			s.percy_meta["tip"] = img.get_used_rect().position.y
			r = {"image": img.get_region(Rect2i(0, 0, img.get_width(), options.max_ln_height)),
				"cut_px": 0, "y_scale": 1.0, "orig_w": img.get_width(), "orig_h": img.get_height(), "flat": true}
		else:
			r = SkinImageOps.percy_cut(img, options.max_ln_height)
		img = r["image"]
		s.percy_meta.merge({"cut_px": r["cut_px"], "y_scale": r["y_scale"], "orig_w": r["orig_w"], "orig_h": r["orig_h"]})
		if r.has("flat"):
			s.percy_meta["flat"] = true
			img.fix_alpha_edges()
	s.image = img
	s.ok = true
	_tick()


## Memoria video stimata se tutto restasse com'è (RGBA8, mipmap, 15% di spreco di packing).
func _estimated_bytes() -> float:
	var px: float = 0.0
	for s in _sources:
		if s.ok:
			px += float(s.image.get_width()) * float(s.image.get_height())
	var bytes: float = px * 4.0 * 1.15
	if options.mipmaps:
		bytes *= 4.0 / 3.0
	return bytes


## Dimezza le @2x se serve, rifila i bordi, gestisce le immagini più grandi di una pagina.
func _prepare_task(i: int) -> void:
	var s: SourceImage = _sources[i]
	if not s.ok:
		_tick()
		return
	var img: Image = s.image
	if _downscale_hd and s.hd:
		img = SkinImageOps.downscale(img, 0.5)
		s.texel_scale = 1.0
		if not s.percy_meta.is_empty():
			s.percy_meta["y_scale"] = float(s.percy_meta["y_scale"]) * 2.0
	s.full_size = img.get_size()
	s.offset = Vector2i.ZERO
	if s.trim:
		var t: Dictionary = SkinImageOps.trim(img)
		img = t["image"]
		s.offset = t["offset"]
		s.empty = bool(t.get("empty", false))
	var limit: int = options.page_size - options.extrude * 2
	if img.get_width() > limit or img.get_height() > limit:
		s.dedicated = true
		var mx: int = options.max_texture_size
		if img.get_width() > mx or img.get_height() > mx:
			var f: float = minf(float(mx) / img.get_width(), float(mx) / img.get_height())
			img = SkinImageOps.downscale(img, f)
			s.full_size = Vector2i(roundi(s.full_size.x * f), roundi(s.full_size.y * f))
			s.offset = Vector2i(roundi(s.offset.x * f), roundi(s.offset.y * f))
			s.texel_scale /= f
			if not s.percy_meta.is_empty():
				s.percy_meta["y_scale"] = float(s.percy_meta["y_scale"]) / f
	s.image = img
	_tick()


# ------------------------------------------------------------------ packing e pagine

func _pack() -> void:
	for group in ["mania", "taiko"]:
		var ids: Array[int] = []
		var sizes: Array[Vector2i] = []
		for i in _sources.size():
			var s: SourceImage = _sources[i]
			if s.ok and s.group == group and not s.dedicated:
				ids.append(i)
				sizes.append(s.image.get_size())
		if ids.is_empty():
			continue
		var packer: AtlasPacker = AtlasPacker.pack(sizes, options.page_size, options.extrude)
		var first_page: int = _pages.size()
		for p in packer.page_count:
			var pj := PageJob.new()
			pj.group = group
			pj.size = packer.page_sizes[p]
			_pages.append(pj)
		for n in ids.size():
			var pl: Dictionary = packer.placements[n]
			var s2: SourceImage = _sources[ids[n]]
			if pl.is_empty():
				s2.dedicated = true  # non dovrebbe succedere: limite già controllato
				continue
			s2.page = first_page + int(pl["page"])
			s2.position = pl["position"]
			_pages[s2.page].sources.append(ids[n])
	# immagini fuori misura: una pagina ciascuna
	for i in _sources.size():
		var s3: SourceImage = _sources[i]
		if s3.ok and s3.dedicated:
			var pj2 := PageJob.new()
			pj2.group = s3.group
			pj2.size = s3.image.get_size()
			pj2.dedicated = true
			pj2.sources.append(i)
			s3.page = _pages.size()
			s3.position = Vector2i.ZERO
			_pages.append(pj2)


## Costruisce la pagina i: copia con bordi estrusi, mipmap, compressione, salvataggio.
func _page_task(i: int) -> void:
	var pj: PageJob = _pages[i]
	var img: Image
	if pj.dedicated:
		img = (_sources[pj.sources[0]].image as Image).duplicate() as Image
	else:
		img = Image.create_empty(pj.size.x, pj.size.y, false, Image.FORMAT_RGBA8)
		for sid in pj.sources:
			var s: SourceImage = _sources[sid]
			SkinImageOps.blit_extruded(img, s.image, s.position, options.extrude)
	if options.mipmaps:
		img.generate_mipmaps()
	pj.format = "rgba8"
	var comp: int = options.resolved_compression()
	if comp == SkinBuildOptions.Compression.ETC2 or comp == SkinBuildOptions.Compression.ASTC:
		var mode: int = Image.COMPRESS_ETC2 if comp == SkinBuildOptions.Compression.ETC2 else Image.COMPRESS_ASTC
		var copy: Image = img.duplicate() as Image
		# Nei template di esportazione gli encoder possono mancare: se fallisce si resta in RGBA8.
		# Profilo "massima qualità" (per ASTC = blocchi 4×4, 8 bit per pixel; sotto si vedono
		# artefatti sulle linee sottili, vedi docs/RICERCA.md §3).
		if copy.compress(mode as Image.CompressMode, Image.COMPRESS_SOURCE_GENERIC, Image.COMPRESS_PROFILE_MAX_QUALITY) == OK and copy.is_compressed():
			img = copy
			pj.format = "etc2" if comp == SkinBuildOptions.Compression.ETC2 else "astc"
	pj.image = img
	if cache_dir != "":
		SkinCache.save_page(cache_dir.path_join("page_%d.bin" % i), img)
	_tick()


func _make_element(ref: Dictionary) -> SkinElement:
	var def: SkinElementDef = ref["def"]
	var e := SkinElement.new()
	e.key = def.key
	e.group = def.group
	e.source_name = ref["name"]
	e.fallback_level = ref["level"]
	e.mode = def.mode
	for sid in ref["sources"]:
		var s: SourceImage = _sources[int(sid)]
		if not s.ok or s.page < 0:
			continue
		var f := SkinFrame.new()
		f.page = s.page
		f.region = Rect2i(s.position, s.image.get_size()) if s.image != null else Rect2i()
		f.offset = s.offset
		f.source_size = s.full_size
		f.empty = s.empty
		f.texel_scale = s.texel_scale
		f.hd = s.hd
		f.file = s.rel
		f.percy = s.percy_meta.duplicate()
		e.frames.append(f)
	if e.frames.is_empty():
		return null
	e.frame_ms = def.resolve_frame_ms(e.frames.size(), spec.animation_framerate)
	e.sequence = def.sequence
	return e
