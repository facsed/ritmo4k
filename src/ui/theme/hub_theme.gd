## Tema della home: illustrazione e tinte dei comandi. Un tema è solo dati: aggiungerne uno
## significa aggiungere una voce a `all()`, senza toccare la schermata.
class_name HubTheme
extends RefCounted

const AMETISTA := "ametista"
const CREMISI := "cremisi"

static var _all: Array[HubTheme] = []

var id: String = ""
var title: String = ""
var art_path: String = ""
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
## Particelle: true = braci che salgono, false = stelle che scintillano sul posto.
var embers: bool = false


static func all() -> Array[HubTheme]:
	if _all.is_empty():
		var a := HubTheme.new()
		a.id = AMETISTA
		a.title = "Lacrima d'Ametista"
		a.art_path = "res://assets/home/lacrima_ametista.png"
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
		a.sky_core = Color(0.52, 0.43, 0.36)
		_all.append(a)
		var c := HubTheme.new()
		c.id = CREMISI
		c.title = "Eclissi Cremisi"
		c.art_path = "res://assets/home/eclissi_cremisi.png"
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
		_all.append(c)
	return _all


## Tema con quell'id, o il primo se il profilo ne contiene uno sconosciuto.
static func by_id(theme_id: String) -> HubTheme:
	for t in all():
		if t.id == theme_id:
			return t
	return all()[0]
