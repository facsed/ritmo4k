## Carica le skin importate dall'utente (.osk estratti in user://skins/<nome>/).
##
## Dalla Wave 1 una skin viene COMPILATA una volta sola in pagine atlas (src/runtime/skin/):
## specifica completa di skin.ini (SkinSpec), decodifica parallela, taglio Percy prima della GPU,
## atlas MaxRects con bordi estrusi, mipmap, compressione opzionale, cache su disco in
## user://skin_cache/<id>_v1/. Le aperture successive leggono la cache (decine di ms).
## Per i playfield attuali SkinConfig.texture(key) continua a funzionare (AtlasTexture sul
## fotogramma 0); la Wave 2 può disegnare direttamente dalle pagine (SkinConfig.frame_region).
##
## API pubbliche (CONGELATE, usate da UI e gameplay): builtin(), load_by_name(), load_skin_dir(),
## list_skins(), import_osk(). Nuove: import_osk_async(), load_by_name_async(), compile_or_load().
class_name SkinLoader
extends RefCounted

const SKINS_ROOT := "user://skins"
## Altezza massima usata dal vecchio scaler safe_scale_tall_image (mantenuto per compatibilità).
## La pipeline nuova taglia code/corpi LN a SkinBuildOptions.max_ln_height (2048).
const SAFE_TEXTURE_HEIGHT := 4096

## Nomi file predefiniti degli elementi 4K (senza estensione). Per 4 tasti lo schema è 1-2-2-1.
## (Storici: l'elenco completo e aggiornato è SkinSpec.element_defs().)
const MANIA_NOTE_DEFAULT: Array[String] = ["mania-note1", "mania-note2", "mania-note2", "mania-note1"]
const MANIA_KEY_DEFAULT: Array[String] = ["mania-key1", "mania-key2", "mania-key2", "mania-key1"]
const MANIA_SINGLE: Dictionary = {
	"stage_left": ["StageLeft", "mania-stage-left"],
	"stage_right": ["StageRight", "mania-stage-right"],
	"stage_hint": ["StageHint", "mania-stage-hint"],
	"lighting_n": ["LightingN", "lightingN"],
	"lighting_l": ["LightingL", "lightingL"],
	"hit0": ["Hit0", "mania-hit0"],
	"hit50": ["Hit50", "mania-hit50"],
	"hit100": ["Hit100", "mania-hit100"],
	"hit200": ["Hit200", "mania-hit200"],
	"hit300": ["Hit300", "mania-hit300"],
	"hit300g": ["Hit300g", "mania-hit300g"],
}
const TAIKO_FILES: Dictionary = {
	"taiko_bar_left": "taiko-bar-left",
	"taiko_bar_right": "taiko-bar-right",
	"taiko_bar_right_glow": "taiko-bar-right-glow",
	"taiko_drum_inner": "taiko-drum-inner",
	"taiko_drum_outer": "taiko-drum-outer",
	"taiko_barline": "taiko-barline",
	"taiko_hitcircle": "taikohitcircle",
	"taiko_hitcircle_overlay": "taikohitcircleoverlay",
	"taiko_bigcircle": "taikobigcircle",
	"taiko_bigcircle_overlay": "taikobigcircleoverlay",
	"taiko_roll_middle": "taiko-roll-middle",
	"taiko_roll_end": "taiko-roll-end",
	"slider_score_point": "sliderscorepoint",
}

## Opzioni di compilazione (null = consigliate per la piattaforma). La UI può cambiarle, es.
## SkinLoader.build_options.high_fidelity = true per "Alta fedeltà".
static var build_options: SkinBuildOptions = null
## Tempi e provenienza dell'ultimo caricamento sincrono (per diagnostica e test).
static var last_stats: Dictionary = {}
## Lavori in background ancora vivi (li teniamo referenziati finché non finiscono).
static var _jobs: Array[SkinJob] = []


static func options() -> SkinBuildOptions:
	if build_options == null:
		build_options = SkinBuildOptions.for_platform()
	return build_options


## Skin integrata procedurale (nessuna texture: il playfield disegna da solo).
static func builtin() -> SkinConfig:
	return SkinConfig.new()


## Skin indicata da Settings.skin_name (o integrata). Usa la cache su disco.
static func load_by_name(skin_name: String) -> SkinConfig:
	if skin_name == "":
		return builtin()
	return load_skin_dir(SKINS_ROOT.path_join(skin_name))


## Carica la skin contenuta in folder (cache se valida, altrimenti compilazione + cache).
## Se la cartella non esiste restituisce la skin integrata. Sincrono: carica sulla GPU tutte le
## pagine subito (per non bloccare i frame usa load_by_name_async).
static func load_skin_dir(folder: String) -> SkinConfig:
	if folder == "" or not DirAccess.dir_exists_absolute(folder):
		return builtin()
	var root: String = SkinFiles.find_skin_root(folder)
	var r: Dictionary = compile_or_load(root, options())
	var m: SkinManifest = r.get("manifest")
	if m == null:
		return builtin()
	var t0: int = Time.get_ticks_usec()
	var cfg: SkinConfig = SkinTextureBinder.make_config(root, m)
	var pages: Array[Texture2D] = []
	for img in r.get("images", []):
		pages.append(SkinTextureBinder.upload_page(img))
	SkinTextureBinder.bind(cfg, pages)
	last_stats = r.get("stats", {})
	last_stats["upload_ms"] = (Time.get_ticks_usec() - t0) / 1000.0
	last_stats["total_ms"] = float(last_stats.get("open_ms", 0.0)) + float(last_stats["upload_ms"])
	return cfg


## Nomi delle skin installate (cartelle in user://skins).
static func list_skins() -> PackedStringArray:
	if not DirAccess.dir_exists_absolute(SKINS_ROOT):
		return PackedStringArray()
	var out := PackedStringArray()
	for d in DirAccess.get_directories_at(SKINS_ROOT):
		if not d.ends_with(SkinFiles.STAGING_SUFFIX):  # importazione in corso
			out.append(d)
	return out


## Importa un .osk, restituisce il nome della skin ("" se fallisce). Sincrono: estrae soltanto
## (la compilazione avviene al primo caricamento). Per la versione con avanzamento e
## compilazione in background usa import_osk_async.
static func import_osk(path: String) -> String:
	return import_osk_to(path, SKINS_ROOT)


## Come import_osk ma in una cartella a scelta (usato dai test per non toccare user://skins).
static func import_osk_to(path: String, root: String) -> String:
	var name: String = OszImporter.sanitize_name(path.get_file().get_basename())
	if name == "":
		return ""
	return name if SkinFiles.install_osk(path, root.path_join(name)) else ""


## Importa un .osk in background: estrazione, compilazione in atlas e cache.
## Segnali del SkinJob restituito: progress(done, total, phase), completed(skin_name, ok).
static func import_osk_async(path: String, root: String = SKINS_ROOT) -> SkinJob:
	var job: SkinJob = SkinJob.create_import(path, root, options())
	_jobs.append(job)
	job.start()
	return job


## Carica una skin installata in background (cache o compilazione), poi carica sulla GPU una
## pagina per frame. Segnali: progress, loaded(skin), completed(skin_name, ok).
static func load_by_name_async(skin_name: String) -> SkinJob:
	return load_skin_dir_async(SKINS_ROOT.path_join(skin_name))


static func load_skin_dir_async(folder: String) -> SkinJob:
	var job: SkinJob = SkinJob.create_load(folder, options())
	_jobs.append(job)
	job.start()
	return job


static func _forget_job(job: SkinJob) -> void:
	_jobs.erase(job)


## Apre la skin dalla cache se valida, altrimenti la compila (e salva la cache).
## Può girare su qualsiasi thread (nessuna texture viene creata).
## Restituisce { "manifest": SkinManifest|null, "images": Array[Image], "from_cache": bool,
##               "stats": Dictionary }.
static func compile_or_load(folder: String, opts: SkinBuildOptions, pipeline: SkinBuildPipeline = null) -> Dictionary:
	var t0: int = Time.get_ticks_usec()
	var index: Dictionary = SkinFiles.build_index(folder)
	var sig: String = SkinFiles.signature(index)
	var dir: String = SkinCache.dir_for(SkinCache.skin_id(folder))
	var t_index: int = Time.get_ticks_usec()
	var m: SkinManifest = SkinCache.load_manifest(dir)
	if SkinCache.is_valid(m, sig, opts.to_dict(), dir, index):
		var t_manifest: int = Time.get_ticks_usec()
		var images: Array[Image] = load_cached_pages(dir, m)
		if images.size() == m.pages.size():
			var t_end: int = Time.get_ticks_usec()
			return {"manifest": m, "images": images, "from_cache": true,
					"stats": {"from_cache": true, "index_ms": (t_index - t0) / 1000.0,
							"manifest_ms": (t_manifest - t_index) / 1000.0,
							"pages_read_ms": (t_end - t_manifest) / 1000.0,
							"open_ms": (t_end - t0) / 1000.0, "pages": images.size()}}
	# cache assente, vecchia o rovinata: si ricompila da zero
	SkinCache.remove_dir(dir)
	var p: SkinBuildPipeline = pipeline if pipeline != null else SkinBuildPipeline.new()
	p.folder = folder
	p.options = opts
	p.cache_dir = dir
	if not p.build(index, sig):
		return {"manifest": null, "images": [], "from_cache": false, "stats": {}}
	var st: Dictionary = p.manifest.stats.duplicate()
	st["from_cache"] = false
	st["open_ms"] = (Time.get_ticks_usec() - t0) / 1000.0
	return {"manifest": p.manifest, "images": p.page_images, "from_cache": false, "stats": st}


## Legge dalla cache le immagini delle pagine (in parallelo se più di una).
static func load_cached_pages(dir: String, m: SkinManifest) -> Array[Image]:
	var loader := _PageLoader.new()
	for p in m.pages:
		var slot := _PageSlot.new()
		slot.path = dir.path_join(str(p.get("file", "")))
		loader.slots.append(slot)
	if loader.slots.size() > 1:
		var id: int = WorkerThreadPool.add_group_task(loader.load_one, loader.slots.size(), -1, true, "Skin: lettura cache")
		WorkerThreadPool.wait_for_group_task_completion(id)
	elif loader.slots.size() == 1:
		loader.load_one(0)
	var out: Array[Image] = []
	for s in loader.slots:
		if s.image == null:
			return []
		out.append(s.image)
	return out


## Lettore parallelo delle pagine: ogni compito scrive solo nel proprio _PageSlot.
class _PageSlot:
	extends RefCounted
	var path: String = ""
	var image: Image = null


class _PageLoader:
	extends RefCounted
	var slots: Array[_PageSlot] = []

	func load_one(i: int) -> void:
		slots[i].image = SkinCache.load_page(slots[i].path)


# ------------------------------------------------------------------ compatibilità (API storiche)

## Legge skin.ini (vedi SkinIni.parse).
static func parse_skin_ini(text: String) -> Dictionary:
	return SkinIni.parse(text)


## Valore di una chiave senza distinguere maiuscole e minuscole.
static func ini_value(section: Dictionary, key: String, default: String = "") -> String:
	return SkinIni.value(section, key, default)


## Applica a cfg i valori letti ([General] e [Mania] con Keys: 4) usando la specifica completa.
static func apply_ini(cfg: SkinConfig, raw: Dictionary) -> void:
	var spec: SkinSpec = SkinSpec.from_raw(raw, true)
	if spec.name != "":
		cfg.skin_name = spec.name
	cfg.author = spec.author
	if spec.version_text != "":
		cfg.version = spec.version_text
	cfg.spec = spec
	SkinTextureBinder.apply_spec(cfg, spec)


static func build_file_index(folder: String, max_depth: int = 4) -> Dictionary:
	return SkinFiles.build_index(folder, max_depth)


## Cerca l'immagine "name" nell'indice: { "path": String, "hd": bool } oppure {}.
static func resolve_image(index: Dictionary, name: String) -> Dictionary:
	var f: Dictionary = SkinResolver.find_image(index, name)
	if f.is_empty():
		f = SkinResolver.find_image(index, name + "-0")
	if f.is_empty():
		return {}
	return {"path": f["path"], "hd": f["hd"]}


## Vecchio scaler per immagini troppo alte (mantenuto per compatibilità): come
## SkinImageOps.percy_cut ma con "original_size" e soglia predefinita SAFE_TEXTURE_HEIGHT.
static func safe_scale_tall_image(img: Image, max_h: int = SAFE_TEXTURE_HEIGHT) -> Dictionary:
	if img.get_height() > max_h and img.is_compressed():
		img.decompress()
	var r: Dictionary = SkinImageOps.percy_cut(img, max_h)
	return {"image": r["image"], "cut_px": r["cut_px"], "y_scale": r["y_scale"],
			"original_size": Vector2i(int(r["orig_w"]), int(r["orig_h"]))}
