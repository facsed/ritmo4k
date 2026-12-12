## Skin sintetiche "complete" per provare il rendering (4K + Tamburo): immagini originali
## disegnate da codice (gradienti, dischi, anelli), nessun asset esterno.
## - render_completa: 4K con note/teste/corpi/code per colonna, tasti normali e premuti, stage
##   left/right/bottom/hint/light, lightingN (8 fotogrammi) e lightingL (6, in loop), giudizi
##   (hit300g animato), note animate (2 fotogrammi); Tamburo con barre, glow, tamburo inner/outer,
##   cerchi + overlay a 2 fotogrammi, rulli, tick, stanghetta, bersaglio, esplosioni, girandola.
## - render_capovolta: la stessa grafica con UpsideDown, KeysUnderNotes e NoteBodyStyle 2/0.
## Usate dai test (tests/unit/render) e dagli screenshot (tests/unit/render/make_render_skins.gd).
extends RefCounted

const ROOT := "user://_test_skins"


static func fresh_dir(name: String) -> String:
	var dir: String = ROOT.path_join(name)
	_remove(dir)
	DirAccess.make_dir_recursive_absolute(dir)
	return dir


static func _remove(dir: String) -> void:
	if not DirAccess.dir_exists_absolute(dir):
		return
	for f in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(f))
	for d in DirAccess.get_directories_at(dir):
		_remove(dir.path_join(d))
	DirAccess.remove_absolute(dir)


static func _write(path: String, text: String) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(text)
	f.close()


# ------------------------------------------------------------------ disegno su Image

static func _img(w: int, h: int) -> Image:
	var img := Image.create_empty(w, h, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	return img


## Rettangolo arrotondato pieno con sfumatura verticale (top -> bottom) e bordo chiaro.
static func rounded(w: int, h: int, r: float, top: Color, bottom: Color, margin: int = 0, rim: float = 0.35) -> Image:
	var img: Image = _img(w, h)
	var hx: float = (w - margin * 2) * 0.5
	var hy: float = (h - margin * 2) * 0.5
	var cx: float = w * 0.5
	var cy: float = h * 0.5
	for y in h:
		var t: float = clampf((y - margin) / maxf(1.0, h - margin * 2.0), 0.0, 1.0)
		var base: Color = top.lerp(bottom, t)
		for x in w:
			var qx: float = absf(x + 0.5 - cx) - hx + r
			var qy: float = absf(y + 0.5 - cy) - hy + r
			var d: float = Vector2(maxf(qx, 0.0), maxf(qy, 0.0)).length() + minf(maxf(qx, qy), 0.0) - r
			if d > 0.5:
				continue
			var a: float = clampf(0.5 - d, 0.0, 1.0)
			var c: Color = base.lerp(Color.WHITE, rim * (1.0 - clampf(-d / 2.5, 0.0, 1.0)))
			img.set_pixel(x, y, Color(c, c.a * a))
	return img


## Disco (o anello se inner > 0) centrato con sfumatura radiale.
static func disc(size: int, outer: float, inner: float, centre_c: Color, edge_c: Color) -> Image:
	var img: Image = _img(size, size)
	var c: float = size * 0.5
	for y in size:
		for x in size:
			var l: float = Vector2(x + 0.5 - c, y + 0.5 - c).length()
			var a: float = clampf(outer - l + 0.5, 0.0, 1.0)
			if inner > 0.0:
				a = minf(a, clampf(l - inner + 0.5, 0.0, 1.0))
			if a <= 0.0:
				continue
			var t: float = clampf(l / maxf(1.0, outer), 0.0, 1.0)
			var col: Color = centre_c.lerp(edge_c, t)
			img.set_pixel(x, y, Color(col, col.a * a))
	return img


## Mezzo disco/corona (sinistra) per il tamburo.
static func half(w: int, h: int, outer: float, inner: float, col: Color) -> Image:
	var img: Image = _img(w, h)
	var cx: float = float(w)
	var cy: float = h * 0.5
	for y in h:
		for x in w:
			var l: float = Vector2(x + 0.5 - cx, y + 0.5 - cy).length()
			var a: float = clampf(outer - l + 0.5, 0.0, 1.0)
			if inner > 0.0:
				a = minf(a, clampf(l - inner + 0.5, 0.0, 1.0))
			if a > 0.0:
				img.set_pixel(x, y, Color(col, col.a * a))
	return img


static func vgrad(w: int, h: int, top: Color, bottom: Color) -> Image:
	var img: Image = _img(w, h)
	for y in h:
		var c: Color = top.lerp(bottom, y / maxf(1.0, h - 1.0))
		for x in w:
			img.set_pixel(x, y, c)
	return img


static func hgrad(w: int, h: int, left: Color, right: Color) -> Image:
	var img: Image = _img(w, h)
	for x in w:
		var c: Color = left.lerp(right, x / maxf(1.0, w - 1.0))
		for y in h:
			img.set_pixel(x, y, c)
	return img


## Corpo LN: sfumatura con una fascia chiara ogni "stripe" pixel (si vede se è ripetuto o stirato).
static func body(w: int, h: int, col: Color, stripe: int) -> Image:
	var img: Image = _img(w, h)
	for y in h:
		var band: float = 0.35 if (y % stripe) < 6 else 0.0
		for x in w:
			var edge: float = 1.0 - clampf(minf(x, w - 1 - x) / 6.0, 0.0, 1.0)
			var c: Color = col.lerp(Color.WHITE, maxf(band, edge * 0.5))
			img.set_pixel(x, y, Color(c, 0.85))
	return img


static func save(img: Image, dir: String, name: String) -> void:
	img.save_png(dir.path_join(name))


# ------------------------------------------------------------------ skin

const COL_A := Color(0.95, 0.45, 0.85)   # colonne esterne
const COL_B := Color(0.45, 0.9, 0.6)     # colonne interne


static func render_complete() -> String:
	var dir: String = fresh_dir("render_completa")
	_write(dir.path_join("skin.ini"), """[General]
Name: Prova Render
Author: Test
Version: 2.7

[Mania]
Keys: 4
ColumnWidth: 46,46,46,46
ColumnLineWidth: 1,1,1,1,1
HitPosition: 412
LightPosition: 412
ScorePosition: 280
ComboPosition: 130
NoteBodyStyle: 1
LightFramePerSecond: 30
Colour1: 20,10,30,200
Colour2: 10,25,20,200
Colour3: 10,25,20,200
Colour4: 20,10,30,200
ColourLight1: 255,120,220
ColourLight2: 120,255,170
ColourLight3: 120,255,170
ColourLight4: 255,120,220
ColourBarline: 255,255,255,90
""")
	_mania_images(dir)
	_taiko_images(dir)
	return dir


static func render_upside_down() -> String:
	var dir: String = fresh_dir("render_capovolta")
	_write(dir.path_join("skin.ini"), """[General]
Name: Prova Render Capovolta
Version: 2.7

[Mania]
Keys: 4
ColumnWidth: 40,52,52,40
WidthForNoteHeightScale: 40
HitPosition: 400
UpsideDown: 1
KeysUnderNotes: 1
NoteBodyStyle: 2
NoteBodyStyle0: 0
NoteBodyStyle3: 0
Colour1: 30,10,10,220
Colour2: 10,10,30,220
Colour3: 10,10,30,220
Colour4: 30,10,10,220
""")
	_mania_images(dir)
	return dir


## Colori puri della skin "a cerchio" (il test riconosce i pixel del corpo dal verde).
const CIRCLE_HEAD := Color(1.0, 0.0, 0.0)
const CIRCLE_BODY := Color(0.0, 1.0, 0.0)


## Skin con teste a CERCHIO e corpo con il 25% di margine trasparente per lato (come le skin
## "a cerchi" reali): il corpo non deve mai uscire dalla sagoma di testa e coda.
## Colonne 1-2 stirate (NoteBodyStyle 0), 3-4 ripetute (1). Nessuna immagine di coda: la coda
## ripiega sulla testa (disco).
static func render_circle() -> String:
	var dir: String = fresh_dir("render_cerchio")
	_write(dir.path_join("skin.ini"), """[General]
Name: Prova Cerchi
Version: 2.7

[Mania]
Keys: 4
ColumnWidth: 48,48,48,48
HitPosition: 412
NoteBodyStyle: 1
NoteBodyStyle0: 0
NoteBodyStyle1: 0
Colour1: 0,0,0,0
Colour2: 0,0,0,0
Colour3: 0,0,0,0
Colour4: 0,0,0,0
ColourLight1: 60,60,255
ColourLight2: 60,60,255
ColourLight3: 60,60,255
ColourLight4: 60,60,255
""")
	var body_img: Image = _img(128, 128)
	body_img.fill_rect(Rect2i(32, 0, 64, 128), CIRCLE_BODY)
	for idx in ["1", "2"]:
		save(disc(128, 64, 0, CIRCLE_HEAD, CIRCLE_HEAD), dir, "mania-note%s.png" % idx)
		save(disc(128, 64, 0, CIRCLE_HEAD, CIRCLE_HEAD), dir, "mania-note%sH.png" % idx)
		save(body_img, dir, "mania-note%sL.png" % idx)
		save(vgrad(64, 100, Color(0.12, 0.12, 0.14), Color(0.05, 0.05, 0.06)), dir, "mania-key%s.png" % idx)
		save(vgrad(64, 100, Color(0.2, 0.2, 0.3), Color(0.05, 0.05, 0.06)), dir, "mania-key%sD.png" % idx)
	return dir


## Archetipo "frecce/rombi" con coda sagomata (come molte skin reali): teste a rombo con margini
## trasparenti sbilanciati (10% a sinistra, 30% a destra), corpo stretto semitrasparente, coda
## OPACA nera con una punta grigia che prosegue il corpo (maschera sulla fine della LN), colonne
## nere senza linee (ColumnLineWidth 0) e senza barline.
static func render_arrow() -> String:
	var dir: String = fresh_dir("render_freccia")
	_write(dir.path_join("skin.ini"), """[General]
Name: Prova Frecce
Version: 2.5

[Mania]
Keys: 4
ColumnWidth: 50,50,50,50
ColumnLineWidth: 0,0,0,0,0
BarlineHeight: 0
HitPosition: 420
NoteBodyStyle: 1
JudgementLine: 0
Colour1: 0,0,0,255
Colour2: 0,0,0,255
Colour3: 0,0,0,255
Colour4: 0,0,0,255
""")
	for idx in ["1", "2"]:
		save(rhombus(100, 80, 10, 30, Color(0.35, 0.75, 1.0)), dir, "mania-note%s.png" % idx)
		save(rhombus(100, 80, 10, 30, Color(1.0, 0.8, 0.3)), dir, "mania-note%sH.png" % idx)
		var b: Image = _img(100, 32)
		b.fill_rect(Rect2i(25, 0, 50, 32), Color(0.6, 0.6, 0.6, 0.55))
		save(b, dir, "mania-note%sL.png" % idx)
		save(chevron_tail(100, 52, Color(0.33, 0.33, 0.33)), dir, "mania-note%sT.png" % idx)
		save(rhombus(100, 80, 10, 30, Color(0.2, 0.2, 0.25, 0.9)), dir, "mania-key%s.png" % idx)
		save(rhombus(100, 80, 10, 30, Color(0.9, 0.9, 1.0, 0.9)), dir, "mania-key%sD.png" % idx)
	return dir


## v0.6 (piano 3.1): skin che nasconde luci e MAX con "_blank" (file _blank.png ASSENTE), ma con
## nella cartella i file predefiniti luminosissimi: nessuno deve comparire al colpo.
## Tasti con contorno chiaro da premuto (KeyImage#D): quello deve restare visibile.
static func render_blank() -> String:
	var dir: String = fresh_dir("render_blank")
	_write(dir.path_join("skin.ini"), """[General]
Name: Prova Blank
Version: 2.5

[Mania]
Keys: 4
ColumnWidth: 50,50,50,50
ColumnLineWidth: 0,0,0,0,0
BarlineHeight: 0
HitPosition: 420
JudgementLine: 0
Colour1: 0,0,0,255
Colour2: 0,0,0,255
Colour3: 0,0,0,255
Colour4: 0,0,0,255
ColourLight1: 255,255,255,0
StageHint: _blank
StageLight: _blank
LightingN: _blank
LightingL: _blank
Hit300g: _blank
""")
	var white := Color(1, 1, 1, 1)
	save(vgrad(60, 400, white, white), dir, "mania-stage-light.png")
	save(vgrad(200, 40, white, white), dir, "mania-stage-hint.png")
	save(vgrad(120, 120, white, white), dir, "lightingN.png")
	save(vgrad(120, 120, white, white), dir, "lightingL.png")
	save(vgrad(200, 80, white, white), dir, "mania-hit300g.png")
	for idx in ["1", "2"]:
		save(rhombus(100, 80, 10, 30, Color(0.35, 0.75, 1.0)), dir, "mania-note%s.png" % idx)
		var key: Image = _img(100, 160)
		key.fill(Color(0.1, 0.1, 0.12, 1.0))
		save(key, dir, "mania-key%s.png" % idx)
		var keyd: Image = _img(100, 160)
		keyd.fill(Color(0.1, 0.1, 0.12, 1.0))
		keyd.fill_rect(Rect2i(0, 0, 100, 8), Color(1.0, 0.85, 0.2))  # contorno illuminato
		keyd.fill_rect(Rect2i(0, 0, 8, 160), Color(1.0, 0.85, 0.2))
		keyd.fill_rect(Rect2i(92, 0, 8, 160), Color(1.0, 0.85, 0.2))
		save(keyd, dir, "mania-key%sD.png" % idx)
	return dir


## Archetipo "Percy": coda 1×1 trasparente e corpo altissimo (64×6000) pieno, con 120 righe
## trasparenti in cima e la terminazione arrotondata disegnata subito sotto: ripetuto dalla coda
## (NoteBodyStyle 1), la fascia vuota "accorcia" la LN dal lato della coda.
static func render_percy() -> String:
	var dir: String = fresh_dir("render_percy")
	_write(dir.path_join("skin.ini"), """[General]
Name: Prova Percy
Version: 2.5

[Mania]
Keys: 4
ColumnWidth: 48,48,48,48
HitPosition: 412
NoteBodyStyle: 1
Colour1: 0,0,0,0
Colour2: 0,0,0,0
Colour3: 0,0,0,0
Colour4: 0,0,0,0
""")
	var body_img: Image = _img(64, 6000)
	body_img.fill_rect(Rect2i(8, 144, 48, 5856), Color(0.3, 0.9, 0.5, 0.9))
	# fasce più chiare ogni 200 righe: si vede che il corpo NON si ripete
	for y in range(400, 6000, 200):
		body_img.fill_rect(Rect2i(8, y, 48, 6), Color(0.7, 1.0, 0.8, 0.9))
	# terminazione a semicerchio sopra la parte piena (righe 120..168)
	var end: Image = disc(48, 24, 0, Color(0.3, 0.9, 0.5, 0.9), Color(0.3, 0.9, 0.5, 0.9))
	body_img.blend_rect(end, Rect2i(0, 0, 48, 48), Vector2i(8, 120))
	var blank: Image = _img(1, 1)
	for idx in ["1", "2"]:
		save(rounded(128, 48, 14, Color(0.8, 1.0, 0.85), Color(0.2, 0.7, 0.4), 4), dir, "mania-note%s.png" % idx)
		save(rounded(128, 48, 14, Color(0.8, 1.0, 0.85), Color(0.2, 0.7, 0.4), 4), dir, "mania-note%sH.png" % idx)
		save(body_img, dir, "mania-note%sL.png" % idx)
		save(blank, dir, "mania-note%sT.png" % idx)
	return dir


## Skin con barra della salute classica (scorebar-bg, scorebar-colour animato su 4 fotogrammi,
## scorebar-ki/kidanger/kidanger2) e cifre della combo (score-0..9) con ComboOverlap.
static func render_hud() -> String:
	var dir: String = fresh_dir("render_hud")
	_write(dir.path_join("skin.ini"), """[General]
Name: Prova HUD
Version: 2.7

[Fonts]
ComboOverlap: 3

[Mania]
Keys: 4
ColumnWidth: 46,46,46,46
HitPosition: 412
ComboPosition: 150
ScorePosition: 260
Colour1: 15,15,25,230
Colour2: 15,15,25,230
Colour3: 15,15,25,230
Colour4: 15,15,25,230
""")
	_mania_images(dir)
	var bg: Image = _img(420, 44)
	bg.fill_rect(Rect2i(0, 6, 420, 32), Color(0.12, 0.12, 0.18, 0.95))
	bg.fill_rect(Rect2i(0, 6, 420, 2), Color(0.8, 0.8, 0.9))
	bg.fill_rect(Rect2i(0, 36, 420, 2), Color(0.8, 0.8, 0.9))
	save(bg, dir, "scorebar-bg.png")
	for i in 4:
		save(hgrad(400, 12, Color(0.3, 0.6 + i * 0.1, 1.0), Color(1.0, 0.4, 0.8 - i * 0.1)), dir, "scorebar-colour-%d.png" % i)
	save(disc(40, 18, 0, Color(1, 1, 1), Color(0.4, 1.0, 0.6)), dir, "scorebar-ki.png")
	save(disc(40, 18, 0, Color(1, 1, 1), Color(1.0, 0.8, 0.2)), dir, "scorebar-kidanger.png")
	save(disc(40, 18, 0, Color(1, 1, 1), Color(1.0, 0.2, 0.2)), dir, "scorebar-kidanger2.png")
	for d in 10:
		save(digit(d, 30, 48, Color(1.0, 0.95, 0.7)), dir, "score-%d.png" % d)
	return dir


## Rombo pieno con margini trasparenti a sinistra e a destra (percentuali della larghezza).
static func rhombus(w: int, h: int, left_pct: int, right_pct: int, col: Color) -> Image:
	var img: Image = _img(w, h)
	var x0: float = w * left_pct / 100.0
	var x1: float = w - w * right_pct / 100.0
	var cx: float = (x0 + x1) * 0.5
	var hw: float = (x1 - x0) * 0.5
	var hh: float = h * 0.5
	for y in h:
		for x in w:
			var d: float = absf(x + 0.5 - cx) / hw + absf(y + 0.5 - hh) / hh
			if d <= 1.0:
				img.set_pixel(x, y, col.lerp(Color.WHITE, 0.5 * clampf((d - 0.85) / 0.15, 0.0, 1.0)))
	return img


## Coda a maschera: nera opaca con una "V" grigia in alto larga quanto il corpo (25%..75%).
static func chevron_tail(w: int, h: int, grey: Color) -> Image:
	var img: Image = _img(w, h)
	img.fill(Color(0, 0, 0, 1))
	var half: float = w * 0.25
	for y in h:
		var hw: float = half * (1.0 - float(y) / (h * 0.5))
		if hw <= 0.0:
			break
		img.fill_rect(Rect2i(int(w * 0.5 - hw), y, maxi(1, int(hw * 2.0)), 1), grey)
	return img


## Cifra a sette segmenti (originale, solo per le prove).
static func digit(d: int, w: int, h: int, col: Color) -> Image:
	var img: Image = _img(w, h)
	var segs: Array = ["abcdef", "bc", "abged", "abgcd", "fgbc", "afgcd", "afgedc", "abc", "abcdefg", "abcdfg"]
	var t: int = maxi(2, w / 6)
	var m: int = 3
	var rects: Dictionary = {
		"a": Rect2i(m, m, w - 2 * m, t), "g": Rect2i(m, h / 2 - t / 2, w - 2 * m, t), "d": Rect2i(m, h - m - t, w - 2 * m, t),
		"f": Rect2i(m, m, t, h / 2 - m), "b": Rect2i(w - m - t, m, t, h / 2 - m),
		"e": Rect2i(m, h / 2, t, h / 2 - m), "c": Rect2i(w - m - t, h / 2, t, h / 2 - m),
	}
	for s in (segs[d] as String):
		img.fill_rect(rects[s], col)
	return img


static func _mania_images(dir: String) -> void:
	for idx in ["1", "2"]:
		var col: Color = COL_A if idx == "1" else COL_B
		# note animate: 2 fotogrammi (il secondo più chiaro)
		save(rounded(184, 72, 22, col.lightened(0.35), col.darkened(0.35), 4), dir, "mania-note%s-0@2x.png" % idx)
		save(rounded(184, 72, 22, col.lightened(0.6), col.darkened(0.1), 4), dir, "mania-note%s-1@2x.png" % idx)
		save(rounded(184, 72, 22, Color.WHITE, col, 4), dir, "mania-note%sH@2x.png" % idx)
		save(body(184, 256, col.darkened(0.25), 64), dir, "mania-note%sL@2x.png" % idx)
		save(rounded(184, 40, 16, col.lightened(0.2), col.darkened(0.5), 4), dir, "mania-note%sT@2x.png" % idx)
		save(vgrad(184, 200, Color(0.14, 0.14, 0.2), Color(0.05, 0.05, 0.08)), dir, "mania-key%s@2x.png" % idx)
		save(vgrad(184, 200, col.darkened(0.2), Color(0.05, 0.05, 0.08)), dir, "mania-key%sD@2x.png" % idx)
	save(hgrad(24, 768, Color(0, 0, 0, 0), Color(0.8, 0.8, 1.0, 0.8)), dir, "mania-stage-left.png")
	save(hgrad(24, 768, Color(0.8, 0.8, 1.0, 0.8), Color(0, 0, 0, 0)), dir, "mania-stage-right.png")
	save(rounded(400, 24, 10, Color(1, 1, 1, 0.9), Color(0.7, 0.8, 1.0, 0.9), 2), dir, "mania-stage-hint.png")
	save(vgrad(400, 60, Color(0.2, 0.2, 0.3, 0.0), Color(0.2, 0.2, 0.3, 0.9)), dir, "mania-stage-bottom.png")
	save(vgrad(60, 400, Color(1, 1, 1, 0.0), Color(1, 1, 1, 0.7)), dir, "mania-stage-light.png")
	for i in 8:
		var r: float = 40.0 + i * 10.0
		save(disc(256, r, r * 0.6, Color(1, 1, 1, 0.0), Color(1.0, 0.9, 0.6, 1.0 - i * 0.1)), dir, "lightingN-%d@2x.png" % i)
	for i in 6:
		var r2: float = 60.0 + 8.0 * sin(i / 6.0 * TAU)
		save(disc(256, r2, 0.0, Color(1, 1, 1, 0.9), Color(0.6, 0.8, 1.0, 0.0)), dir, "lightingL-%d@2x.png" % i)
	var judge: Dictionary = {"0": Color(0.9, 0.2, 0.2), "50": Color(0.6, 0.6, 0.6), "100": Color(0.3, 0.8, 0.3),
			"200": Color(0.3, 0.6, 1.0), "300": Color(1.0, 0.85, 0.3)}
	for h in judge:
		save(rounded(300, 90, 40, (judge[h] as Color).lightened(0.4), judge[h] as Color, 6), dir, "mania-hit%s@2x.png" % h)
	for i in 6:
		save(rounded(300 - i * 10, 90, 40, Color(1, 1, 1), Color(1.0, 0.7, 0.9).lerp(Color(0.6, 0.9, 1.0), i / 5.0), 6), dir, "mania-hit300g-%d@2x.png" % i)


static func _taiko_images(dir: String) -> void:
	save(vgrad(362, 400, Color(0.18, 0.14, 0.28), Color(0.08, 0.06, 0.14)), dir, "taiko-bar-left@2x.png")
	save(vgrad(64, 400, Color(0.1, 0.1, 0.16), Color(0.05, 0.05, 0.1)), dir, "taiko-bar-right@2x.png")
	save(vgrad(64, 400, Color(1.0, 0.85, 0.3, 0.35), Color(1.0, 0.5, 0.2, 0.15)), dir, "taiko-bar-right-glow@2x.png")
	save(half(180, 400, 120, 0, Color(1.0, 0.45, 0.35)), dir, "taiko-drum-inner@2x.png")
	save(half(180, 400, 170, 122, Color(0.4, 0.75, 1.0)), dir, "taiko-drum-outer@2x.png")
	save(vgrad(6, 350, Color(1, 1, 1, 0.6), Color(1, 1, 1, 0.2)), dir, "taiko-barline@2x.png")
	# base bianca/grigia: viene TINTA dal gioco (Don/Kat); overlay non tinto a 2 fotogrammi
	save(disc(256, 112, 0, Color(1, 1, 1), Color(0.75, 0.75, 0.75)), dir, "taikohitcircle@2x.png")
	save(disc(256, 120, 104, Color(1, 1, 1, 0.95), Color(1, 1, 1, 0.95)), dir, "taikohitcircleoverlay-0@2x.png")
	save(disc(256, 120, 98, Color(1, 1, 0.8, 1.0), Color(1, 0.9, 0.5, 1.0)), dir, "taikohitcircleoverlay-1@2x.png")
	save(disc(256, 116, 0, Color(1, 1, 1), Color(0.7, 0.7, 0.7)), dir, "taikobigcircle@2x.png")
	save(disc(256, 124, 106, Color(1, 1, 1, 0.95), Color(1, 1, 1, 0.95)), dir, "taikobigcircleoverlay-0@2x.png")
	save(disc(256, 124, 100, Color(1, 1, 0.8), Color(1, 0.9, 0.5)), dir, "taikobigcircleoverlay-1@2x.png")
	save(vgrad(4, 256, Color(1, 1, 1, 0.9), Color(0.8, 0.8, 0.8, 0.9)), dir, "taiko-roll-middle@2x.png")
	# coda del rullo: mezzo disco rivolto a destra
	var end_img: Image = half(128, 256, 128, 0, Color(0.9, 0.9, 0.9, 0.9))
	end_img.flip_x()
	save(end_img, dir, "taiko-roll-end@2x.png")
	save(disc(40, 16, 0, Color(1, 1, 1), Color(1, 0.9, 0.5)), dir, "sliderscorepoint@2x.png")
	save(disc(256, 124, 116, Color(1, 1, 1, 0.9), Color(1, 1, 1, 0.9)), dir, "approachcircle@2x.png")
	save(disc(400, 190, 0, Color(1, 1, 1, 0.6), Color(1, 1, 1, 0.0)), dir, "taiko-glow@2x.png")
	var hit_col: Dictionary = {"taiko-hit0": Color(1, 0.2, 0.2), "taiko-hit100": Color(0.5, 0.8, 1.0), "taiko-hit300": Color(1.0, 0.85, 0.3)}
	for h in hit_col:
		for i in 4:
			var r: float = 70.0 + i * 18.0
			save(disc(320, r, r * 0.7, Color(hit_col[h] as Color, 0.0), Color(hit_col[h] as Color, 1.0 - i * 0.2)), dir, "%s-%d@2x.png" % [h, i])
	save(disc(320, 150, 100, Color(1, 0.9, 0.6, 0.0), Color(1, 0.95, 0.7, 1.0)), dir, "taiko-hit300k@2x.png")
	save(disc(400, 190, 150, Color(0.4, 1.0, 0.9), Color(0.2, 0.7, 0.9)), dir, "spinner-circle@2x.png")
	save(disc(400, 196, 186, Color(1, 1, 1), Color(1, 1, 1)), dir, "spinner-approachcircle@2x.png")
	save(disc(160, 70, 40, Color(1, 1, 1), Color(0.4, 1.0, 0.9)), dir, "spinner-warning@2x.png")
