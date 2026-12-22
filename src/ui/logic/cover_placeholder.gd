## Copertina sostitutiva per i set senza immagine: un riquadro dell'atlante Resonance scelto
## dalla chiave del set, con una tinta propria. Libreria e partita usano gli stessi valori,
## così lo stesso brano conserva la sua illustrazione anche quando la mappa non ha sfondo.
extends RefCounted

const ATLAS := preload("res://assets/resonance/covers.png")


static func _seed(info: BeatmapInfo) -> int:
	# String.hash() è a 32 bit senza segno: il resto resta non negativo.
	return SongListLogic.set_key(info).hash()


## Ritaglio nell'atlante 2×2, con 3 px di margine contro le cuciture tra le celle.
static func region(info: BeatmapInfo) -> Rect2:
	var seed_value := _seed(info)
	var cell := Vector2(ATLAS.get_size()) * 0.5
	return Rect2(Vector2(seed_value % 2, (seed_value >> 1) % 2) * cell, cell).grow(-3)


## Tinta moltiplicativa; light < 1 scurisce le copertine laterali del carosello.
static func tint(info: BeatmapInfo, light: float = 1.0) -> Color:
	var hue := 0.59 + float(_seed(info) % 21) / 100.0
	var base := Color.from_hsv(hue, 0.48, 0.83 * light)
	return Color.WHITE.lerp(base, 0.38) * Color(light, light, light)


## Texture pronta per un TextureRect; da combinare con tint() come modulate.
static func texture(info: BeatmapInfo) -> AtlasTexture:
	var tex := AtlasTexture.new()
	tex.atlas = ATLAS
	tex.region = region(info)
	return tex
