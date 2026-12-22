## Tema della home: illustrazione e tinte dei comandi. Un tema è solo dati: aggiungerne uno
## significa aggiungere una voce a `all()`, senza toccare la schermata.
class_name HubTheme
extends RefCounted

const AMETISTA := "ametista"
const CREMISI := "cremisi"

static var _all: Array[HubTheme] = []
## Palette parte già con i colori del primo tema.
static var _active: String = AMETISTA

var id: String = ""
var title: String = ""
var art_path: String = ""
## Cartella dei livelli della tavola (vedi hub_layers.gdshader); vuota = immagine unica.
var layers: String = ""
## Buio della scena: dove la tavola finisce si sfuma in questo colore.
var night: Color
## Pannelli: fondo dei comandi, fondo del comando principale, bordo.
var panel: Color
var primary: Color
var line: Color
## Testi e icone.
var ink: Color
var ink_soft: Color
## Titolo: dall'alto al basso.
var title_top: Color
var title_bottom: Color
## Luce: bagliori, stato attivo, parte già suonata della barra.
var glow: Color
## Fondale delle altre schermate: tinta delle zone medie e del nucleo chiaro.
var sky_mid: Color
var sky_core: Color
## Colori dei menu (nomi delle variabili di Palette) e tonalità per Palette.tint.
var menu: Dictionary = {}
var hue: float = -1.0
## Particelle: true = braci che salgono, false = stelle che scintillano sul posto.
var embers: bool = false


static func all() -> Array[HubTheme]:
	if _all.is_empty():
		var a := HubTheme.new()
		a.id = AMETISTA
		a.title = "Lacrima d'Ametista"
		a.art_path = "res://assets/home/lacrima_ametista.webp"
		a.night = Color("#0a0a1c")
		a.panel = Color("#1c1c2c")
		a.primary = Color("#565872")
		a.line = Color("#71728a")
		a.ink = Color("#f3f1fb")
		a.ink_soft = Color("#c9c8d8")
		a.title_top = Color("#ffffff")
		a.title_bottom = Color("#a9a7d2")
		a.glow = Color("#c5bcff")
		a.sky_mid = Color(0.20, 0.28, 0.46)
		a.sky_core = Color(0.47, 0.38, 0.62)
		a.menu = {"NIGHT": "#0D1023", "OCEAN": "#242740", "IVORY": "#E9E3FF", "LAVENDER": "#D6B2FA",
				"MOONLIGHT": "#FCF8FF", "MIST": "#C6C9E9", "MUTED": "#9BA3C0",
				"VEIL_CARD": "#171A30", "VEIL_RAISED": "#20233D", "VEIL_LINE": "#46486A"}
		_all.append(a)
		var c := HubTheme.new()
		c.id = CREMISI
		c.title = "Eclissi Cremisi"
		c.layers = "res://assets/home/cremisi/"
		c.art_path = c.layers + "fondo.webp"
		c.night = Color("#120709")
		c.panel = Color("#231a1c")
		c.primary = Color("#665457")
		c.line = Color("#85706f")
		c.ink = Color("#f8f1f0")
		c.ink_soft = Color("#d6c9c8")
		c.title_top = Color("#ffffff")
		c.title_bottom = Color("#b9a5a4")
		c.glow = Color("#ff8f86")
		c.sky_mid = Color(0.42, 0.17, 0.19)
		c.sky_core = Color(0.56, 0.36, 0.33)
		c.embers = true
		c.hue = 0.985
		c.menu = {"NIGHT": "#14090B", "OCEAN": "#3A2327", "IVORY": "#F7DED8", "LAVENDER": "#FFA79B",
				"MOONLIGHT": "#FFF8F6", "MIST": "#E0C6C3", "MUTED": "#BC9F9D",
				"VEIL_CARD": "#221215", "VEIL_RAISED": "#301B1F", "VEIL_LINE": "#6B484B"}
		_all.append(c)
	return _all


## Porta i colori del tema in Palette; gli stili condivisi si ricostruiscono da soli (Palette.revision). Vero se è cambiato qualcosa.
static func activate(theme_id: String) -> bool:
	var t: HubTheme = by_id(theme_id)
	if t.id == _active:
		return false
	_active = t.id
	var m: Dictionary = t.menu
	Palette.NIGHT = Color(str(m["NIGHT"]))
	Palette.OCEAN = Color(str(m["OCEAN"]))
	Palette.IVORY = Color(str(m["IVORY"]))
	Palette.LAVENDER = Color(str(m["LAVENDER"]))
	Palette.MOONLIGHT = Color(str(m["MOONLIGHT"]))
	Palette.MIST = Color(str(m["MIST"]))
	Palette.MUTED = Color(str(m["MUTED"]))
	Palette.VEIL_CARD = Color(str(m["VEIL_CARD"]))
	Palette.VEIL_RAISED = Color(str(m["VEIL_RAISED"]))
	Palette.VEIL_LINE = Color(str(m["VEIL_LINE"]))
	Palette.HUE = t.hue
	Palette.revision += 1
	# Avvisi e finestre sospese prendono lo stile dalla radice.
	var tree := Engine.get_main_loop() as SceneTree
	if tree != null and tree.root.theme != null:
		tree.root.theme = UiTheme.get_theme()
	return true


## Tema con quell'id, o il primo se il profilo ne contiene uno sconosciuto.
static func by_id(theme_id: String) -> HubTheme:
	for t in all():
		if t.id == theme_id:
			return t
	return all()[0]
