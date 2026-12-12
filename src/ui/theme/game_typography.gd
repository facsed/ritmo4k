## Tipografia dei numeri di gioco (combo, punteggio, accuratezza, giudizi).
##
## PERCHÉ UN MODULO A PARTE
## Il font del tema è pensato per i testi e ha cifre di larghezza variabile: durante uno stream
## il numero "balla" a destra e a sinistra. Qui si costruiscono, una volta sola, due font:
## - combo e giudizi: Rubik (asse wght a 900, cioè Black), da assets/fonts/;
## - numeri dell'HUD: Barlow Condensed Bold, da assets/fonts/.
## Entrambi sono MSDF (campo di distanza: restano nitidi a ogni scala, anche durante il "pop")
## e avvolti in una FontVariation con la funzione OpenType "tnum" (cifre tabulari, tutte larghe
## uguali). Regole MSDF della documentazione di Godot rispettate:
## - msdf_pixel_range almeno il doppio del contorno più spesso che disegniamo;
## - nessun variation_embolden (il grassetto sintetico rovina il campo di distanza).
## Se i file mancano si ripiega su un font di sistema pesante (SystemFont, peso 900).
class_name GameTypography
extends RefCounted

const COMBO_PATHS: Array[String] = ["res://assets/fonts/Rubik-Black.ttf", "res://assets/fonts/Rubik-Variable.ttf"]
const HUD_PATHS: Array[String] = ["res://assets/fonts/BarlowCondensed-Bold.ttf"]
const COMBO_SYSTEM: Array[String] = ["Rubik Black", "Segoe UI Black", "Arial Black", "Roboto Black", "Helvetica Neue", "sans-serif"]
const HUD_SYSTEM: Array[String] = ["Barlow Condensed", "Bahnschrift", "Roboto Condensed", "Arial Narrow", "Segoe UI", "sans-serif"]

## Contorni più spessi usati con questi font (px): il pixel range MSDF deve valere almeno il doppio.
const COMBO_OUTLINE := 8
const HUD_OUTLINE := 4
const COMBO_PIXEL_RANGE := 20
const HUD_PIXEL_RANGE := 16

## Soglie di colore della combo: da 0, 50, 100, 250, 500 in su.
const COMBO_STEPS: Array[int] = [50, 100, 250, 500]
const COMBO_HEX: Array[String] = ["#F5F7FA", "#67E8F9", "#FCD34D", "#FB923C", "#F472B6"]
const OUTLINE_COLOUR := Color(0.06, 0.08, 0.14, 0.92)
const SHADOW_COLOUR := Color(0.0, 0.0, 0.0, 0.45)

static var _combo_font: Font = null
static var _hud_font: Font = null
static var _combo_cols: Array[Color] = []
## True se i font vengono dai file del progetto (false = font di sistema di ripiego).
static var combo_from_file: bool = false
static var hud_from_file: bool = false


## Font della combo e dei giudizi (Black, MSDF, cifre tabulari).
static func get_combo_font() -> Font:
	if _combo_font == null:
		_combo_font = _build(COMBO_PATHS, COMBO_SYSTEM, 900, COMBO_PIXEL_RANGE, 64, true)
	return _combo_font


## Font dei numeri dell'HUD (punteggio, accuratezza: condensato Bold, MSDF, cifre tabulari).
static func get_hud_numeric_font() -> Font:
	if _hud_font == null:
		_hud_font = _build(HUD_PATHS, HUD_SYSTEM, 700, HUD_PIXEL_RANGE, 48, false)
	return _hud_font


## Colore di riempimento della combo a soglie.
static func combo_color_for(combo: int) -> Color:
	var i: int = 0
	while i < COMBO_STEPS.size() and combo >= COMBO_STEPS[i]:
		i += 1
	if _combo_cols.is_empty():
		for h in COMBO_HEX:
			_combo_cols.append(Color(h))
	return _combo_cols[i]


## Costruisce la FontVariation: dal primo file esistente, altrimenti da un SystemFont.
static func _build(paths: Array[String], system_names: Array[String], weight: int,
		pixel_range: int, msdf_size: int, is_combo: bool) -> Font:
	var ts: TextServer = TextServerManager.get_primary_interface()
	var base: Font = null
	for p in paths:
		if ResourceLoader.exists(p):
			var ff: FontFile = load(p) as FontFile
			if ff != null:
				# il .import li imposta già; li forziamo solo se diversi (cambiarli svuota la cache)
				if not ff.multichannel_signed_distance_field:
					ff.multichannel_signed_distance_field = true
				if ff.msdf_pixel_range < pixel_range:
					ff.msdf_pixel_range = pixel_range
				base = ff
				break
	var from_file: bool = base != null
	if base == null:
		var sf := SystemFont.new()
		sf.font_names = PackedStringArray(system_names)
		sf.font_weight = weight
		sf.multichannel_signed_distance_field = true
		sf.msdf_pixel_range = pixel_range
		sf.msdf_size = msdf_size
		sf.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_DISABLED
		base = sf
	if is_combo:
		combo_from_file = from_file
	else:
		hud_from_file = from_file
	var fv := FontVariation.new()
	fv.base_font = base
	fv.variation_embolden = 0.0
	fv.opentype_features = {ts.name_to_tag("tnum"): 1}
	# font variabile (Rubik-Variable): asse del peso al valore voluto
	if from_file and base.get_supported_variation_list().has(ts.name_to_tag("wght")):
		fv.variation_opentype = {ts.name_to_tag("wght"): weight}
	return fv


## Base MSDF di un font costruito qui (per i controlli dei test).
static func msdf_pixel_range_of(f: Font) -> int:
	var b: Font = (f as FontVariation).base_font if f is FontVariation else f
	if b is FontFile:
		return (b as FontFile).msdf_pixel_range
	if b is SystemFont:
		return (b as SystemFont).msdf_pixel_range
	return 0
