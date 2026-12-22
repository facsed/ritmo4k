## Tinte della home e dei suoi comandi (tema «Eclissi Cremisi»). I colori dei menu stanno in Palette.
class_name HubTheme
extends RefCounted

## Cartella dei livelli della tavola (vedi hub_layers.gdshader).
const LAYERS := "res://assets/home/cremisi/"

static var _current: HubTheme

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


static func current() -> HubTheme:
	if _current == null:
		var c := HubTheme.new()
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
		_current = c
	return _current
