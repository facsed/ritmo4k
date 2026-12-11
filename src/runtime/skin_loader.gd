## Carica le skin: .osk importate in user://skins/<nome>/, skin.ini v2.7 ([General], [Mania] con
## Keys: 4), immagini 4K e Tamburo con nomi case-insensitive e catena @2x → normale → integrata
## (se un'immagine manca, il playfield disegna la grafica procedurale).
## Le immagini sono lette come file (Image.load_from_file), non importate da Godot.
## Scaler sicuro per le code LN "Percy": immagini più alte di SAFE_TEXTURE_HEIGHT vengono
## ritagliate (fascia trasparente in alto) e, se serve, ridimensionate in altezza; quanto è
## stato tolto finisce in SkinConfig.raw["_ln_meta"] così il playfield conserva l'aspetto.
## Interfaccia CONGELATA, proprietario: Agent B.
class_name SkinLoader
extends RefCounted

const SKINS_ROOT := "user://skins"
## Altezza massima sicura per una texture sulle GPU mobili.
const SAFE_TEXTURE_HEIGHT := 4096

## Nomi file predefiniti degli elementi 4K (senza estensione). Per 4 tasti lo schema è 1-2-2-1.
const MANIA_NOTE_DEFAULT: Array[String] = ["mania-note1", "mania-note2", "mania-note2", "mania-note1"]
const MANIA_KEY_DEFAULT: Array[String] = ["mania-key1", "mania-key2", "mania-key2", "mania-key1"]
## chiave di SkinConfig.textures -> [chiave in skin.ini [Mania], nome file predefinito]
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
## chiave di SkinConfig.textures -> nome file canonico del Tamburo.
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


## Skin integrata procedurale (nessuna texture: il playfield disegna da solo).
static func builtin() -> SkinConfig:
	return SkinConfig.new()


## Skin indicata da Settings.skin_name (o integrata).
static func load_by_name(skin_name: String) -> SkinConfig:
	if skin_name == "":
		return builtin()
	return load_skin_dir(SKINS_ROOT.path_join(skin_name))


## Carica la skin contenuta in folder. Se la cartella non esiste restituisce la skin integrata.
static func load_skin_dir(folder: String) -> SkinConfig:
	if folder == "" or not DirAccess.dir_exists_absolute(folder):
		return builtin()
	var index: Dictionary = build_file_index(folder)
	# Alcuni .osk contengono una sola cartella con dentro la skin: scendiamo lì.
	if not index.has("skin.ini"):
		var subs: PackedStringArray = DirAccess.get_directories_at(folder)
		if subs.size() == 1 and FileAccess.file_exists(_find_ci(folder.path_join(subs[0]), "skin.ini")):
			return load_skin_dir(folder.path_join(subs[0]))
	var cfg := SkinConfig.new()
	cfg.folder_path = folder
	cfg.skin_name = folder.get_file()
	if index.has("skin.ini"):
		cfg.raw = parse_skin_ini(FileAccess.get_file_as_string(index["skin.ini"]))
	apply_ini(cfg, cfg.raw)
	_load_textures(cfg, index)
	return cfg


## Nomi delle skin installate (cartelle in user://skins).
static func list_skins() -> PackedStringArray:
	if not DirAccess.dir_exists_absolute(SKINS_ROOT):
		return PackedStringArray()
	return DirAccess.get_directories_at(SKINS_ROOT)


## Importa un .osk, restituisce il nome della skin ("" se fallisce).
static func import_osk(path: String) -> String:
	return import_osk_to(path, SKINS_ROOT)


## Come import_osk ma in una cartella a scelta (usato dai test per non toccare user://skins).
static func import_osk_to(path: String, root: String) -> String:
	var name: String = OszImporter.sanitize_name(path.get_file().get_basename())
	if name == "":
		return ""
	return name if OszImporter.extract_zip(path, root.path_join(name)) else ""


# ------------------------------------------------------------------ skin.ini

## Legge skin.ini: sezione -> { chiave -> valore stringa }. Le sezioni [Mania] diventano
## "Mania<Keys>" (es. "Mania4"). Righe "//" e vuote ignorate; le chiavi mantengono le maiuscole
## originali (la ricerca con ini_value() non le distingue).
static func parse_skin_ini(text: String) -> Dictionary:
	var out: Dictionary = {}
	var section: String = ""
	var current: Dictionary = {}
	if text.begins_with("﻿"):
		text = text.substr(1)
	for raw_line in text.split("\n"):
		var line: String = raw_line.strip_edges()
		var comment: int = line.find("//")
		if comment >= 0:
			line = line.substr(0, comment).strip_edges()
		if line.is_empty():
			continue
		if line.begins_with("[") and line.ends_with("]"):
			_store_section(out, section, current)
			section = line.substr(1, line.length() - 2).strip_edges()
			current = {}
			continue
		var p: int = line.find(":")
		if p <= 0:
			continue
		current[line.substr(0, p).strip_edges()] = line.substr(p + 1).strip_edges()
	_store_section(out, section, current)
	return out


static func _store_section(out: Dictionary, section: String, values: Dictionary) -> void:
	if section == "":
		return
	var key: String = section
	if section.to_lower() == "mania":
		key = "Mania" + str(ini_value(values, "Keys", "0").to_int())
	if out.has(key):
		(out[key] as Dictionary).merge(values, true)
	else:
		out[key] = values


## Valore di una chiave senza distinguere maiuscole e minuscole.
static func ini_value(section: Dictionary, key: String, default: String = "") -> String:
	if section.has(key):
		return str(section[key])
	var low: String = key.to_lower()
	for k in section:
		if str(k).to_lower() == low:
			return str(section[k])
	return default


## Applica a cfg i valori letti ([General] e [Mania] con Keys: 4).
static func apply_ini(cfg: SkinConfig, raw: Dictionary) -> void:
	var g: Dictionary = raw.get("General", {})
	cfg.skin_name = ini_value(g, "Name", cfg.skin_name)
	cfg.author = ini_value(g, "Author", cfg.author)
	cfg.version = ini_value(g, "Version", cfg.version)
	var m: Dictionary = raw.get("Mania4", {})
	if m.is_empty():
		return
	cfg.column_start = ini_value(m, "ColumnStart", str(cfg.column_start)).to_float()
	cfg.column_width = _float_list(ini_value(m, "ColumnWidth"), cfg.column_width, 4)
	cfg.column_spacing = _float_list(ini_value(m, "ColumnSpacing"), cfg.column_spacing, 3)
	cfg.column_line_width = _float_list(ini_value(m, "ColumnLineWidth"), cfg.column_line_width, 5)
	cfg.colour_column_line = _colour(ini_value(m, "ColourColumnLine"), cfg.colour_column_line)
	cfg.hit_position = clampf(ini_value(m, "HitPosition", str(cfg.hit_position)).to_float(), 0.0, 480.0)
	cfg.score_position = ini_value(m, "ScorePosition", str(cfg.score_position)).to_float()
	cfg.combo_position = ini_value(m, "ComboPosition", str(cfg.combo_position)).to_float()
	cfg.upside_down = _flag(ini_value(m, "UpsideDown"), cfg.upside_down)
	cfg.keys_under_notes = _flag(ini_value(m, "KeysUnderNotes"), cfg.keys_under_notes)
	cfg.judgement_line = _flag(ini_value(m, "JudgementLine"), cfg.judgement_line)
	cfg.note_body_style = clampi(ini_value(m, "NoteBodyStyle", str(cfg.note_body_style)).to_int(), 0, 2)


## "30,30,30,30" -> array di n valori (i mancanti ripetono l'ultimo letto, o il default).
static func _float_list(text: String, default: PackedFloat32Array, n: int) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	var parts: PackedStringArray = text.split(",", false)
	for i in n:
		if i < parts.size() and parts[i].strip_edges().is_valid_float():
			out.append(parts[i].strip_edges().to_float())
		elif not out.is_empty() and i >= parts.size() and parts.size() > 0:
			out.append(out[out.size() - 1])
		else:
			out.append(default[i] if i < default.size() else 0.0)
	return out


## "r,g,b[,a]" (0..255) -> Color.
static func _colour(text: String, default: Color) -> Color:
	var p: PackedStringArray = text.split(",", false)
	if p.size() < 3:
		return default
	var a: float = p[3].to_float() / 255.0 if p.size() > 3 else 1.0
	return Color(p[0].to_float() / 255.0, p[1].to_float() / 255.0, p[2].to_float() / 255.0, a)


static func _flag(text: String, default: bool) -> bool:
	if text == "":
		return default
	return text.to_int() != 0


# ------------------------------------------------------------------ file e immagini

## Tutti i file della skin: percorso relativo minuscolo (con "/") -> percorso reale.
## Serve perché su Android/Linux "Mania-Note1.PNG" e "mania-note1.png" sono file diversi,
## mentre skin.ini e i nomi standard non distinguono le maiuscole.
static func build_file_index(folder: String, max_depth: int = 4) -> Dictionary:
	var out: Dictionary = {}
	_index_dir(folder, "", out, max_depth)
	return out


static func _index_dir(base: String, rel: String, out: Dictionary, depth: int) -> void:
	var dir: String = base.path_join(rel) if rel != "" else base
	for f in DirAccess.get_files_at(dir):
		var r: String = rel.path_join(f) if rel != "" else f
		out[r.to_lower()] = dir.path_join(f)
	if depth <= 0:
		return
	for d in DirAccess.get_directories_at(dir):
		_index_dir(base, rel.path_join(d) if rel != "" else d, out, depth - 1)


## Cerca l'immagine "name" (senza estensione, "\" o "/" come separatori) nell'indice:
## name@2x.png → name.png → name-0@2x.png → name-0.png (primo fotogramma delle animazioni).
## Restituisce { "path": String, "hd": bool } oppure {} se non c'è.
static func resolve_image(index: Dictionary, name: String) -> Dictionary:
	var n: String = name.strip_edges().replace("\\", "/").to_lower()
	if n == "":
		return {}
	if n.ends_with(".png") or n.ends_with(".jpg"):
		n = n.get_basename()
	for cand in [[n + "@2x.png", true], [n + ".png", false], [n + "-0@2x.png", true], [n + "-0.png", false]]:
		if index.has(cand[0]):
			return {"path": index[cand[0]], "hd": cand[1]}
	return {}


static func _load_textures(cfg: SkinConfig, index: Dictionary) -> void:
	var m: Dictionary = cfg.raw.get("Mania4", {})
	var meta: Dictionary = {}
	var hd: Dictionary = {}
	for c in 4:
		var note: String = ini_value(m, "NoteImage%d" % c, MANIA_NOTE_DEFAULT[c])
		_put(cfg, index, "note%d" % c, note, hd, meta)
		_put(cfg, index, "noteH%d" % c, ini_value(m, "NoteImage%dH" % c, MANIA_NOTE_DEFAULT[c] + "H"), hd, meta)
		_put(cfg, index, "noteL%d" % c, ini_value(m, "NoteImage%dL" % c, MANIA_NOTE_DEFAULT[c] + "L"), hd, meta)
		_put(cfg, index, "noteT%d" % c, ini_value(m, "NoteImage%dT" % c, MANIA_NOTE_DEFAULT[c] + "T"), hd, meta)
		_put(cfg, index, "key%d" % c, ini_value(m, "KeyImage%d" % c, MANIA_KEY_DEFAULT[c]), hd, meta)
		_put(cfg, index, "keyD%d" % c, ini_value(m, "KeyImage%dD" % c, MANIA_KEY_DEFAULT[c] + "D"), hd, meta)
	for key in MANIA_SINGLE:
		var pair: Array = MANIA_SINGLE[key]
		_put(cfg, index, key, ini_value(m, pair[0], pair[1]), hd, meta)
	for key in TAIKO_FILES:
		_put(cfg, index, key, TAIKO_FILES[key], hd, meta)
	cfg.raw["_hd"] = hd
	cfg.raw["_ln_meta"] = meta


static func _put(cfg: SkinConfig, index: Dictionary, key: String, name: String, hd: Dictionary, meta: Dictionary) -> void:
	var found: Dictionary = resolve_image(index, name)
	if found.is_empty():
		return
	var img: Image = Image.load_from_file(found["path"])
	if img == null or img.is_empty():
		push_warning("[SkinLoader] immagine illeggibile: " + str(found["path"]))
		return
	if img.get_height() > SAFE_TEXTURE_HEIGHT:
		var r: Dictionary = safe_scale_tall_image(img)
		img = r["image"]
		meta[key] = {"cut_px": r["cut_px"], "y_scale": r["y_scale"],
				"orig_w": r["original_size"].x, "orig_h": r["original_size"].y}
	cfg.textures[key] = ImageTexture.create_from_image(img)
	hd[key] = found["hd"]


## Scaler sicuro per immagini troppo alte (code LN "Percy", fino a 40.000 px).
## 1. trova la fascia completamente trasparente in alto (Image.get_used_rect, nativo e veloce);
## 2. la ritaglia (cut_px = righe tolte, in pixel dell'originale);
## 3. se il resto supera ancora max_h, lo ridimensiona in altezza (y_scale = px originali per px nuovo).
## Il playfield usa cut_px e y_scale per disegnare la nota lunga con lo stesso aspetto dell'originale.
## Restituisce { "image", "cut_px": int, "y_scale": float, "original_size": Vector2i }.
static func safe_scale_tall_image(img: Image, max_h: int = SAFE_TEXTURE_HEIGHT) -> Dictionary:
	var size := Vector2i(img.get_width(), img.get_height())
	var result: Dictionary = {"image": img, "cut_px": 0, "y_scale": 1.0, "original_size": size}
	if size.y <= max_h:
		return result
	if img.is_compressed():
		img.decompress()
	var used: Rect2i = img.get_used_rect()
	if used.size.x <= 0 or used.size.y <= 0:
		# tutta trasparente: basta un pixel
		var empty := Image.create(maxi(1, mini(size.x, max_h)), 1, false, Image.FORMAT_RGBA8)
		empty.fill(Color(0, 0, 0, 0))
		result["image"] = empty
		result["cut_px"] = size.y
		return result
	var band: int = used.position.y
	var content: Image = img.get_region(Rect2i(0, band, size.x, size.y - band))
	var content_h: int = size.y - band
	var y_scale: float = 1.0
	if content_h > max_h:
		content.resize(size.x, max_h, Image.INTERPOLATE_BILINEAR)
		y_scale = float(content_h) / float(max_h)
	result["image"] = content
	result["cut_px"] = band
	result["y_scale"] = y_scale
	return result


static func _find_ci(dir: String, name: String) -> String:
	if not DirAccess.dir_exists_absolute(dir):
		return ""
	for f in DirAccess.get_files_at(dir):
		if f.to_lower() == name.to_lower():
			return dir.path_join(f)
	return ""
