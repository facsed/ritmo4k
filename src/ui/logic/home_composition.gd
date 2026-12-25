## Composizione della home per ogni formato di schermo (logica pura, provata nei test).
## La tavola è disegnata a 1313 × 736 con il menu a sinistra e il lettore in basso: qui si decide
## quanto ingrandirla, che parte tenere e dove mettere i comandi, così che il volto resti libero.
class_name HomeComposition
extends RefCounted

const ART := Vector2(1313, 736)
## Centro del volto e mento nella tavola.
const FACE_X := 805.0
const CHIN_Y := 520.0
## Ingombro del menu nel disegno: dal titolo alla pillola del tema.
const MENU := Vector2(382, 476)
const MARGIN := 34.0
const PLAYER_HEIGHT := 84.0
## In verticale il lettore ha due righe: titolo e comandi sopra, traccia a tutta larghezza sotto.
const PLAYER_STACKED := 132.0
## Oltre questo ingrandimento (rispetto all'altezza) il volto riempirebbe lo schermo: sui formati
## larghissimi la tavola resta al centro e i lati proseguono a specchio nel buio.
const MAX_ZOOM := 1.32

var portrait: bool = false
## Dove disegnare la tavola intera (può uscire dallo schermo o lasciare fasce ai lati).
var art: Rect2
## Pixel per unità del disegno, per comandi e caratteri.
var unit: float = 1.0
var menu: Rect2
var player: Rect2
## Pixel per unità del lettore e dei comandi d'angolo.
var player_unit: float = 1.0
## Lettore su due righe: solo sugli schermi stretti, dove una riga taglierebbe il titolo.
var stacked: bool = false
## Quota (px) dove la tavola inizia a sfumare nel buio e dove finisce.
var fade: Vector2
## Bordo destro della velatura dietro il menu (px); 0 = nessuna.
var shade_x: float = 0.0


## insets: ingombro di notch e barre (sinistra, sopra, destra, sotto).
static func compute(size: Vector2, insets: Vector4 = Vector4.ZERO) -> HomeComposition:
	var c := HomeComposition.new()
	if size.x <= 0.0 or size.y <= 0.0:
		return c
	c.portrait = size.y > size.x
	var usable := Rect2(insets.x, insets.y, size.x - insets.x - insets.z, size.y - insets.y - insets.w)
	if c.portrait:
		c._compute_portrait(size, usable)
	else:
		c._compute_landscape(size, usable)
	return c


func _compute_landscape(size: Vector2, usable: Rect2) -> void:
	unit = minf(size.y / ART.y, size.x / ART.x * 1.15)
	_place_player(usable, maxf(1.0, unit))
	var cover: float = maxf(size.x / ART.x, size.y / ART.y)
	var s: float = minf(cover, size.y / ART.y * MAX_ZOOM)
	var drawn: Vector2 = ART * s
	var x: float = (size.x - drawn.x) * 0.5
	if drawn.x > size.x:
		# Formati più quadrati: si taglia ai lati tenendo il volto a destra del menu.
		x = -clampf(FACE_X * s - size.x * 0.66, 0.0, drawn.x - size.x)
	# Formati più larghi: si taglia sopra e sotto. Sotto c'è comunque il lettore.
	var y: float = -maxf(0.0, drawn.y - size.y) * 0.4
	art = Rect2(Vector2(x, y), drawn)
	fade = Vector2(player.position.y - 10.0 * unit, size.y + 40.0 * unit)
	var box: Vector2 = MENU * unit
	var free: float = player.position.y - usable.position.y - box.y
	menu = Rect2(Vector2(usable.position.x + MARGIN * unit, usable.position.y + maxf(0.0, free * 0.6)), box)
	shade_x = menu.end.x + 60.0 * unit


func _compute_portrait(size: Vector2, usable: Rect2) -> void:
	# Tablet e finestre tozze: conta anche l'altezza, o il lettore ruberebbe spazio al menu.
	var k: float = minf(size.x / 720.0, size.y / 1120.0)
	stacked = (size.x - 32.0 * k) / k < 760.0
	_place_player(usable, k)
	var s: float = maxf(size.y * 0.45 / CHIN_Y, size.x / 900.0)
	var drawn: Vector2 = ART * s
	art = Rect2(Vector2(clampf(size.x * 0.5 - FACE_X * s, size.x - drawn.x, 0.0), 0.0), drawn)
	var top: float = CHIN_Y * s + 6.0 * k
	var room: float = player.position.y - top - 16.0 * k
	unit = minf(size.x * 0.76 / MENU.x, room / MENU.y)
	var box: Vector2 = MENU * unit
	menu = Rect2(Vector2(usable.get_center().x - box.x * 0.5, top + (room - box.y) * 0.5), box)
	fade = Vector2(CHIN_Y * s * 0.84, CHIN_Y * s * 1.14)


func _place_player(usable: Rect2, k: float) -> void:
	var gap: float = (16.0 if portrait else 24.0) * k
	var width: float = minf(usable.size.x - gap * 2.0, 1700.0 * k)
	var tall: float = (PLAYER_STACKED if stacked else PLAYER_HEIGHT) * k
	player_unit = k
	player = Rect2(usable.get_center().x - width * 0.5, usable.end.y - 16.0 * k - tall, width, tall)


## Larghezza vera della tavola, in pixel (BOARD in hub_layers.gdshader).
const BOARD_WIDTH := 1344.0


## Pixel da calcolare: quelli dello schermo, ma sul telefono la tavola non supera la sua misura.
static func view_scale(screen_scale: float, art_width: float, capped: bool) -> float:
	return minf(screen_scale, BOARD_WIDTH / art_width) if capped and art_width > 0.0 else screen_scale


## Livello di dettaglio delle immagini (doppie rispetto alla tavola) per la tavola larga e alta
## board_px pixel. Mezzo livello in meno: i tratti del disegno restano incisi. light (telefono):
## livello intero, si legge una sola immagine e un quarto dei dati; la differenza non si vede.
static func board_lod(board_px: Vector2, light: bool) -> float:
	var texels: float = 2.0 * maxf(BOARD_WIDTH / board_px.x, 756.0 / board_px.y)
	var lod: float = maxf(0.0, log(texels) / log(2.0) - 0.5)
	return ceilf(lod) if light else lod
