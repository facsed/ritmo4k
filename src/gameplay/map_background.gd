## Sfondo della partita, senza dipendenze dagli autoload così da essere verificabile nei test.
## Senza immagine leggibile usa la copertina sostitutiva del set, la stessa della libreria,
## invece di lasciare il campo su un fondo piatto.
extends RefCounted

const CoverPlaceholder := preload("res://src/ui/logic/cover_placeholder.gd")


## { texture: Texture2D o null, modulate: Color }. info deve descrivere la stessa mappa.
static func resolve(b: BeatmapData, info: BeatmapInfo) -> Dictionary:
	var tex := load_image(b)
	if tex != null:
		return {"texture": tex, "modulate": Color.WHITE}
	if info != null and info.osu_path == b.osu_path:
		return {"texture": CoverPlaceholder.texture(info), "modulate": CoverPlaceholder.tint(info)}
	return {"texture": null, "modulate": Color.WHITE}


static func load_image(b: BeatmapData) -> Texture2D:
	var path: String = b.background_path()
	if path == "":
		return null
	var real: String = AudioLoader._find_case_insensitive(path)
	if real == "":
		return null
	var img := Image.load_from_file(real)
	if img == null or img.is_empty():
		return null
	img.generate_mipmaps()  # gli sfondi più grandi dello schermo si riducono senza sfarfallio
	return ImageTexture.create_from_image(img)
