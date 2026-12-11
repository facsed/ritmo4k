## Genera la piccola skin di prova usata dai test di SkinLoader (immagini originali disegnate da codice).
##   godot --headless --path . --script res://tests/data/skins/genera_skin_prova.gd
## La cartella skin_prova/ ha un file .gdignore: Godot non importa le immagini, SkinLoader le
## legge come file (come farebbe con una skin in user://skins).
extends SceneTree

const DEST := "res://tests/data/skins/skin_prova"


func _init() -> void:
	DirAccess.make_dir_recursive_absolute(DEST + "/Note")
	# NoteImage0 nel skin.ini punta a "Note\Freccia": su disco il nome ha maiuscole diverse.
	_box(32, 16, Color("#FF8A00")).save_png(DEST + "/Note/FRECCIA.png")
	# mania-note2: esiste sia @2x sia normale → deve vincere @2x.
	_box(64, 32, Color("#7CFC00")).save_png(DEST + "/mania-note2@2x.png")
	_box(32, 16, Color("#FF00FF")).save_png(DEST + "/mania-note2.png")
	# Corpo LN "Percy": altissimo (5000 px) con 3000 righe trasparenti in alto.
	var ln := Image.create(16, 5000, false, Image.FORMAT_RGBA8)
	ln.fill(Color(0, 0, 0, 0))
	ln.fill_rect(Rect2i(0, 3000, 16, 2000), Color("#7CFC00"))
	ln.save_png(DEST + "/mania-note2L.png")
	# Solo il primo fotogramma di un'animazione: deve essere trovato come fallback.
	_box(40, 20, Color("#FFD700")).save_png(DEST + "/mania-hit300g-0.png")
	_box(64, 64, Color.WHITE).save_png(DEST + "/TaikoHitCircle.png")
	print("skin di prova generata in ", DEST)
	quit(0)


func _box(w: int, h: int, c: Color) -> Image:
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(c)
	img.fill_rect(Rect2i(0, 0, w, 2), Color.WHITE)
	return img
