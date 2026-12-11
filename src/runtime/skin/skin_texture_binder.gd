## Trasforma una skin compilata (SkinManifest + immagini delle pagine) in uno SkinConfig usabile
## dal gioco: carica le pagine sulla GPU (solo dal thread principale) e prepara, per
## compatibilità con i playfield attuali, una AtlasTexture per ogni fotogramma.
class_name SkinTextureBinder
extends RefCounted


## SkinConfig con tutti i valori di skin.ini ma ancora senza texture.
static func make_config(folder: String, manifest: SkinManifest) -> SkinConfig:
	var spec: SkinSpec = SkinSpec.from_raw(manifest.raw_ini, manifest.has_ini)
	var cfg := SkinConfig.new()
	cfg.folder_path = folder
	cfg.skin_name = spec.name if spec.name != "" else folder.trim_suffix("/").get_file()
	cfg.author = spec.author
	cfg.version = spec.version_text if spec.version_text != "" else str(spec.version)
	cfg.spec = spec
	cfg.manifest = manifest
	apply_spec(cfg, spec)
	cfg.raw = manifest.raw_ini.duplicate(true)
	var hd: Dictionary = {}
	var meta: Dictionary = {}
	for key in manifest.elements:
		var f: SkinFrame = (manifest.elements[key] as SkinElement).first_frame()
		hd[key] = f.hd
		if not f.percy.is_empty():
			meta[key] = f.percy.duplicate()
	cfg.raw["_hd"] = hd
	cfg.raw["_ln_meta"] = meta
	return cfg


## Copia i valori della specifica nei campi "storici" di SkinConfig letti dai playfield attuali.
static func apply_spec(cfg: SkinConfig, spec: SkinSpec) -> void:
	var m: ManiaSkinSpec = spec.mania
	cfg.column_start = m.column_start
	cfg.column_width = m.column_width.duplicate()
	cfg.column_spacing = m.column_spacing.duplicate()
	cfg.column_line_width = m.column_line_width.duplicate()
	cfg.colour_column_line = m.colour_column_line
	cfg.hit_position = m.hit_position
	cfg.score_position = m.score_position
	cfg.combo_position = m.combo_position
	cfg.upside_down = m.upside_down
	cfg.keys_under_notes = m.keys_under_notes
	cfg.judgement_line = m.judgement_line
	cfg.note_body_style = m.note_body_style


## Carica un'immagine di pagina sulla GPU. Da chiamare SOLO dal thread principale.
static func upload_page(img: Image) -> Texture2D:
	return ImageTexture.create_from_image(img)


## Collega le pagine già caricate: crea le AtlasTexture di ogni fotogramma e riempie
## cfg.textures (fotogramma 0) e cfg.frames (tutti).
static func bind(cfg: SkinConfig, pages: Array[Texture2D]) -> void:
	cfg.pages = pages
	cfg.textures.clear()
	cfg.frames.clear()
	if cfg.manifest == null:
		return
	for key in cfg.manifest.elements:
		var e: SkinElement = cfg.manifest.elements[key]
		var list: Array[Texture2D] = []
		for f in e.frames:
			if f.page < 0 or f.page >= pages.size() or pages[f.page] == null:
				continue
			list.append(atlas_texture(pages[f.page], f))
		if list.is_empty():
			continue
		cfg.textures[key] = list[0]
		cfg.frames[key] = list


## AtlasTexture di un fotogramma: regione nella pagina + margine per i bordi rifilati, così
## get_width()/get_height() restituiscono la dimensione dell'immagine originale.
static func atlas_texture(page: Texture2D, f: SkinFrame) -> AtlasTexture:
	var at := AtlasTexture.new()
	at.atlas = page
	at.region = Rect2(f.region)
	var extra: Vector2i = f.source_size - f.region.size
	if f.offset != Vector2i.ZERO or extra != Vector2i.ZERO:
		at.margin = Rect2(Vector2(f.offset), Vector2(extra))
	at.filter_clip = true
	return at
