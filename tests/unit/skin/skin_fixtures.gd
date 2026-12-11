## Generatore di skin sintetiche per i test (immagini originali disegnate da codice, nessun asset
## esterno). Ogni funzione crea una cartella completa con skin.ini e PNG.
extends RefCounted

const ROOT := "user://_test_skins"

static var _tile: Image = null


## Cartella pulita per una skin di prova.
static func fresh_dir(name: String) -> String:
	var dir: String = ROOT.path_join(name)
	remove_dir(dir)
	DirAccess.make_dir_recursive_absolute(dir)
	return dir


static func remove_dir(dir: String) -> void:
	if not DirAccess.dir_exists_absolute(dir):
		return
	for f in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(f))
	for d in DirAccess.get_directories_at(dir):
		remove_dir(dir.path_join(d))
	DirAccess.remove_absolute(dir)


static func write_text(path: String, text: String) -> void:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(text)
	f.close()


## Piastrella di "rumore" deterministico (seed fisso) per avere PNG realistici (non a tinta unita,
## che si comprimono e decodificano in modo irrealistico).
static func noise_tile() -> Image:
	if _tile != null:
		return _tile
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242
	_tile = Image.create_empty(64, 64, false, Image.FORMAT_RGBA8)
	for y in 64:
		for x in 64:
			_tile.set_pixel(x, y, Color(rng.randf(), rng.randf(), rng.randf(), 0.6 + rng.randf() * 0.4))
	return _tile


## Immagine w×h: bordo trasparente di margin pixel, interno colorato con rumore.
static func make_image(w: int, h: int, margin: int = 0, tint: Color = Color.WHITE) -> Image:
	var img := Image.create_empty(w, h, false, Image.FORMAT_RGBA8)
	var tile: Image = noise_tile()
	var inner := Rect2i(margin, margin, maxi(1, w - margin * 2), maxi(1, h - margin * 2))
	var y: int = inner.position.y
	while y < inner.end.y:
		var x: int = inner.position.x
		while x < inner.end.x:
			var bw: int = mini(64, inner.end.x - x)
			var bh: int = mini(64, inner.end.y - y)
			img.blit_rect(tile, Rect2i(0, 0, bw, bh), Vector2i(x, y))
			x += 64
		y += 64
	if tint != Color.WHITE:
		img.fill_rect(Rect2i(inner.position, Vector2i(maxi(1, inner.size.x / 4), maxi(1, inner.size.y / 4))), tint)
	return img


static func png(dir: String, name: String, w: int, h: int, margin: int = 0) -> void:
	var path: String = dir.path_join(name)
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	make_image(w, h, margin).save_png(path)


# ------------------------------------------------------------------ skin di prova

## (a) 4K v2.7 con @2x e SD mescolati.
static func skin_4k_mixed() -> String:
	var dir: String = fresh_dir("a_4k_misto")
	write_text(dir.path_join("skin.ini"), """[General]
Name: Prova A
Author: Test
Version: 2.7

[Mania]
Keys: 4
ColumnWidth: 40,40,40,40
HitPosition: 400
""")
	png(dir, "mania-note1@2x.png", 100, 50)   # 50×25 SD
	png(dir, "mania-note2.png", 50, 25)       # già SD
	png(dir, "mania-note1L@2x.png", 100, 400)
	png(dir, "mania-key1@2x.png", 100, 300, 4)
	png(dir, "mania-key2.png", 50, 150, 2)
	png(dir, "mania-key1D@2x.png", 100, 300, 4)
	png(dir, "mania-stage-left@2x.png", 40, 960)
	png(dir, "mania-stage-right.png", 20, 480)
	png(dir, "mania-stage-hint@2x.png", 400, 60, 10)
	return dir


## (b) WidthForNoteHeightScale con colonne di larghezza diversa.
static func skin_width_for_note_height() -> String:
	var dir: String = fresh_dir("b_wfnhs")
	write_text(dir.path_join("skin.ini"), """[General]
Version: 2.5
[Mania]
Keys: 4
ColumnWidth: 30,50,50,30
WidthForNoteHeightScale: 20
""")
	png(dir, "mania-note1@2x.png", 100, 50)
	png(dir, "mania-note2@2x.png", 100, 50)
	return dir


## (c) UpsideDown + KeysUnderNotes + NoteBodyStyle 1 (globale) e 2 (colonna 1).
static func skin_upside_down() -> String:
	var dir: String = fresh_dir("c_capovolta")
	write_text(dir.path_join("skin.ini"), """[General]
Version: 2.7
[Mania]
Keys: 4
UpsideDown: 1
KeysUnderNotes: 1
NoteBodyStyle: 1
NoteBodyStyle1: 2
NoteFlipWhenUpsideDown2: 0
KeyFlipWhenUpsideDown3D: 0
""")
	png(dir, "mania-note1@2x.png", 100, 50)
	png(dir, "mania-note1L@2x.png", 100, 200)
	png(dir, "mania-note2L@2x.png", 100, 200)
	png(dir, "mania-key1@2x.png", 100, 200)
	return dir


## (d) Corpo LN "Percy" 128×40000 con soli 500 px opachi in fondo.
static func skin_percy() -> String:
	var dir: String = fresh_dir("d_percy")
	write_text(dir.path_join("skin.ini"), "[General]\nVersion: 2.7\n[Mania]\nKeys: 4\nNoteBodyStyle: 0\n")
	var img := Image.create_empty(128, 40000, false, Image.FORMAT_RGBA8)
	img.fill_rect(Rect2i(0, 39500, 128, 500), Color(0.2, 0.8, 1.0, 1.0))
	img.save_png(dir.path_join("mania-note1L.png"))
	png(dir, "mania-note1T.png", 128, 64)
	return dir


## (e) Animazioni: lightingN-0..7@2x e mania-hit300g-0..11.
static func skin_animations(animation_framerate: int = -1) -> String:
	var dir: String = fresh_dir("e_animazioni")
	var ini: String = "[General]\nVersion: 2.7\n"
	if animation_framerate != -1:
		ini += "AnimationFramerate: %d\n" % animation_framerate
	ini += "[Mania]\nKeys: 4\nLightFramePerSecond: 30\n"
	write_text(dir.path_join("skin.ini"), ini)
	for i in 8:
		png(dir, "lightingN-%d@2x.png" % i, 256, 256, 40)
	for i in 12:
		png(dir, "mania-hit300g-%d.png" % i, 200, 100, 10)
	png(dir, "lightingL@2x.png", 256, 256, 40)      # singola: niente fotogrammi
	png(dir, "mania-stage-light-0.png", 30, 300)
	png(dir, "mania-stage-light-1.png", 30, 300)
	return dir


## (f) Tamburo completo.
static func skin_taiko() -> String:
	var dir: String = fresh_dir("f_tamburo")
	write_text(dir.path_join("skin.ini"), "[General]\nName: Tamburo\nVersion: 2.7\n")
	png(dir, "taiko-bar-left@2x.png", 362, 400)
	png(dir, "taiko-bar-right@2x.png", 1800, 400)
	png(dir, "taiko-bar-right-glow@2x.png", 1800, 400)
	png(dir, "taiko-drum-inner@2x.png", 180, 400, 6)
	png(dir, "taiko-drum-outer@2x.png", 180, 400, 6)
	png(dir, "taiko-barline@2x.png", 8, 350)
	png(dir, "taikohitcircle@2x.png", 236, 236, 8)
	png(dir, "taikohitcircleoverlay-0@2x.png", 236, 236, 8)
	png(dir, "taikohitcircleoverlay-1@2x.png", 236, 236, 8)
	png(dir, "taiko-roll-middle@2x.png", 2, 256)
	png(dir, "taiko-roll-end@2x.png", 128, 256)
	png(dir, "sliderscorepoint@2x.png", 40, 40, 4)
	png(dir, "taiko-glow@2x.png", 400, 400, 20)
	png(dir, "approachcircle@2x.png", 252, 252, 4)
	for h in ["taiko-hit0", "taiko-hit100", "taiko-hit300"]:
		for i in 3:
			png(dir, "%s-%d@2x.png" % [h, i], 300, 300, 30)
	png(dir, "taiko-hit300k@2x.png", 300, 300, 30)
	png(dir, "taiko-flower-group-0@2x.png", 600, 300, 10)
	png(dir, "taiko-flower-group-1@2x.png", 600, 300, 10)
	png(dir, "taiko-slider@2x.png", 1552, 324)
	png(dir, "spinner-circle@2x.png", 400, 400, 10)
	png(dir, "spinner-approachcircle@2x.png", 400, 400, 10)
	png(dir, "spinner-warning@2x.png", 200, 200, 10)
	for i in 7:
		png(dir, "pippidonclear%d@2x.png" % i, 200, 300, 10)
	for i in 2:
		png(dir, "pippidonidle%d@2x.png" % i, 200, 300, 10)
	return dir


## Skin grande per le misure: circa 80 PNG @2x (4K + Tamburo) di dimensioni realistiche.
static func skin_large() -> String:
	var dir: String = fresh_dir("grande")
	write_text(dir.path_join("skin.ini"), "[General]\nName: Grande\nVersion: 2.7\n[Mania]\nKeys: 4\nColumnWidth: 45,45,45,45\n")
	for idx in ["1", "2"]:
		png(dir, "mania-note%s@2x.png" % idx, 180, 90)
		png(dir, "mania-note%sH@2x.png" % idx, 180, 90)
		png(dir, "mania-note%sL@2x.png" % idx, 180, 1200)
		png(dir, "mania-note%sT@2x.png" % idx, 180, 90)
		png(dir, "mania-key%s@2x.png" % idx, 180, 520)
		png(dir, "mania-key%sD@2x.png" % idx, 180, 520)
	png(dir, "mania-stage-left@2x.png", 80, 1536)
	png(dir, "mania-stage-right@2x.png", 80, 1536)
	png(dir, "mania-stage-hint@2x.png", 720, 64)
	png(dir, "mania-stage-light@2x.png", 90, 900, 4)
	png(dir, "mania-stage-bottom@2x.png", 720, 160)
	for i in 8:
		png(dir, "lightingN-%d@2x.png" % i, 384, 384, 60)
	for i in 8:
		png(dir, "lightingL-%d@2x.png" % i, 384, 384, 60)
	for i in 12:
		png(dir, "mania-hit300g-%d@2x.png" % i, 420, 200, 20)
	for h in ["0", "50", "100", "200", "300"]:
		png(dir, "mania-hit%s@2x.png" % h, 420, 200, 20)
	png(dir, "taiko-bar-left@2x.png", 362, 400)
	png(dir, "taiko-bar-right@2x.png", 1600, 400)
	png(dir, "taiko-bar-right-glow@2x.png", 1600, 400)
	png(dir, "taiko-drum-inner@2x.png", 180, 400, 6)
	png(dir, "taiko-drum-outer@2x.png", 180, 400, 6)
	png(dir, "taikohitcircle@2x.png", 236, 236, 8)
	png(dir, "taikobigcircle@2x.png", 236, 236, 8)
	for i in 2:
		png(dir, "taikohitcircleoverlay-%d@2x.png" % i, 236, 236, 8)
		png(dir, "taikobigcircleoverlay-%d@2x.png" % i, 236, 236, 8)
	png(dir, "taiko-roll-middle@2x.png", 2, 256)
	png(dir, "taiko-roll-end@2x.png", 128, 256)
	png(dir, "taiko-glow@2x.png", 400, 400, 20)
	for h in ["taiko-hit0", "taiko-hit100", "taiko-hit300"]:
		for i in 2:
			png(dir, "%s-%d@2x.png" % [h, i], 300, 300, 30)
	png(dir, "taiko-barline@2x.png", 8, 350)
	png(dir, "sliderscorepoint@2x.png", 40, 40, 4)
	png(dir, "approachcircle@2x.png", 252, 252, 4)
	png(dir, "taiko-slider@2x.png", 1552, 324)
	png(dir, "spinner-circle@2x.png", 400, 400, 10)
	png(dir, "spinner-approachcircle@2x.png", 400, 400, 10)
	png(dir, "spinner-warning@2x.png", 200, 200, 10)
	for i in 2:
		png(dir, "taiko-flower-group-%d@2x.png" % i, 600, 300, 10)
		png(dir, "pippidonidle%d@2x.png" % i, 200, 300, 10)
	return dir


## Conta i PNG in una cartella (per riportare le misure).
static func count_png(dir: String) -> int:
	var n: int = 0
	for f in DirAccess.get_files_at(dir):
		if f.to_lower().ends_with(".png"):
			n += 1
	return n
