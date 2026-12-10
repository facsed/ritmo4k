## Test di SkinLoader: skin.ini, risoluzione dei file (maiuscole, @2x, fotogrammi), scaler LN.
## Usa la skin generata da tests/data/skins/genera_skin_prova.gd.
extends TestCase

const SKIN := "res://tests/data/skins/skin_prova"


func test_parse_ini_sezioni_e_commenti() -> void:
	var raw: Dictionary = SkinLoader.parse_skin_ini("[General]\nName: Prova // nome\n\n[Mania]\nKeys: 7\nHitPosition: 300\n[Mania]\nKeys: 4\nhitposition: 410\n")
	assert_eq(SkinLoader.ini_value(raw["General"], "Name"), "Prova", "commento a fine riga tolto")
	assert_true(raw.has("Mania7") and raw.has("Mania4"), "una sezione per numero di tasti")
	assert_eq(SkinLoader.ini_value(raw["Mania4"], "HitPosition"), "410", "chiavi senza maiuscole/minuscole")


func test_skin_integrata() -> void:
	var b: SkinConfig = SkinLoader.builtin()
	assert_true(b.is_builtin())
	assert_true(b.textures.is_empty())
	assert_true(SkinLoader.load_skin_dir("res://non/esiste").is_builtin(), "cartella mancante = integrata")


func test_valori_mania_4k() -> void:
	var s: SkinConfig = SkinLoader.load_skin_dir(SKIN)
	assert_false(s.is_builtin())
	assert_eq(s.skin_name, "Skin di Prova")
	assert_eq(s.author, "Ritmo4K Test")
	assert_almost(s.column_start, 200.0)
	assert_eq(s.column_width, PackedFloat32Array([40, 45, 45, 40]), "Keys: 4, non la sezione a 7 tasti")
	assert_eq(s.column_spacing, PackedFloat32Array([2, 4, 2]))
	assert_eq(s.column_line_width, PackedFloat32Array([1, 0, 0, 0, 1]))
	assert_almost(s.hit_position, 420.0)
	assert_almost(s.score_position, 300.0)
	assert_almost(s.combo_position, 150.0)
	assert_true(s.upside_down)
	assert_true(s.keys_under_notes)
	assert_false(s.judgement_line)
	assert_eq(s.note_body_style, 0)
	assert_almost(s.colour_column_line.r, 1.0)
	assert_almost(s.colour_column_line.g, 128.0 / 255.0)
	assert_almost(s.colour_column_line.a, 200.0 / 255.0)


func test_texture_risolte() -> void:
	var s: SkinConfig = SkinLoader.load_skin_dir(SKIN)
	assert_true(s.has_texture("note0"), "NoteImage0 'Note\\Freccia' trovato come Note/FRECCIA.png")
	assert_eq(s.texture("note0").get_width(), 32)
	assert_true(s.has_texture("note1"), "default mania-note2 per la colonna 1")
	assert_eq(s.texture("note1").get_width(), 64, "vince la versione @2x")
	assert_true(bool(s.raw["_hd"]["note1"]))
	assert_true(s.has_texture("hit300g"), "primo fotogramma -0 come ripiego")
	assert_true(s.has_texture("taiko_hitcircle"), "TaikoHitCircle.png con maiuscole diverse")
	assert_false(s.has_texture("note3"), "mania-note1 non esiste: disegno integrato")
	assert_false(s.has_texture("taiko_drum_inner"))


func test_scaler_percy_nella_skin() -> void:
	var s: SkinConfig = SkinLoader.load_skin_dir(SKIN)
	assert_true(s.has_texture("noteL1"))
	assert_eq(s.texture("noteL1").get_height(), 2000, "fascia trasparente di 3000 px ritagliata")
	var meta: Dictionary = s.raw["_ln_meta"]["noteL1"]
	assert_eq(int(meta["cut_px"]), 3000)
	assert_eq(int(meta["orig_h"]), 5000)


func test_scaler_solo_ritaglio() -> void:
	var img := Image.create(8, 10000, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	img.fill_rect(Rect2i(0, 6000, 8, 4000), Color.RED)
	var r: Dictionary = SkinLoader.safe_scale_tall_image(img)
	assert_eq((r["image"] as Image).get_height(), 4000)
	assert_eq(int(r["cut_px"]), 6000)
	assert_almost(float(r["y_scale"]), 1.0)
	assert_eq(r["original_size"], Vector2i(8, 10000))


func test_scaler_ritaglio_e_ridimensionamento() -> void:
	var img := Image.create(4, 20000, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	img.fill_rect(Rect2i(0, 2000, 4, 18000), Color.BLUE)
	var r: Dictionary = SkinLoader.safe_scale_tall_image(img)
	var out: Image = r["image"]
	assert_eq(out.get_height(), SkinLoader.SAFE_TEXTURE_HEIGHT)
	assert_eq(out.get_width(), 4, "la larghezza non cambia")
	assert_eq(int(r["cut_px"]), 2000)
	assert_almost(float(r["y_scale"]), 18000.0 / 4096.0, 0.0001, "rapporto per ridisegnarla alta come l'originale")


func test_scaler_immagini_normali_intatte() -> void:
	var img := Image.create(16, 512, false, Image.FORMAT_RGBA8)
	var r: Dictionary = SkinLoader.safe_scale_tall_image(img)
	assert_true(r["image"] == img)
	assert_eq(int(r["cut_px"]), 0)


func test_scaler_tutta_trasparente() -> void:
	var img := Image.create(8, 9000, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var r: Dictionary = SkinLoader.safe_scale_tall_image(img)
	assert_eq((r["image"] as Image).get_height(), 1)
	assert_eq(int(r["cut_px"]), 9000)


func test_import_osk() -> void:
	var tmp: String = "user://_test_skin_tmp"
	DirAccess.make_dir_recursive_absolute(tmp)
	var zip_path: String = tmp.path_join("Mia Skin.osk")
	var z := ZIPPacker.new()
	assert_eq(z.open(zip_path), OK)
	z.start_file("skin.ini")
	z.write_file("[General]\nName: Da Zip\n".to_utf8_buffer())
	z.close_file()
	z.close()
	var name: String = SkinLoader.import_osk_to(zip_path, tmp.path_join("skins"))
	assert_eq(name, "Mia Skin")
	var s: SkinConfig = SkinLoader.load_skin_dir(tmp.path_join("skins").path_join(name))
	assert_eq(s.skin_name, "Da Zip")
	_rimuovi(tmp)


func _rimuovi(dir: String) -> void:
	for f in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(f))
	for d in DirAccess.get_directories_at(dir):
		_rimuovi(dir.path_join(d))
	DirAccess.remove_absolute(dir)
