## Operazioni sulle immagini della skin prima che diventino texture: decodifica, conversione,
## ritaglio "Percy", rifilatura dei bordi trasparenti, copia con bordi estrusi nell'atlas.
## Usa solo Image (una Resource), quindi può girare su WorkerThreadPool e nei test headless.
class_name SkinImageOps
extends RefCounted


## Decodifica i byte di un file immagine (PNG o JPG). null se illeggibile.
static func decode(bytes: PackedByteArray, path_hint: String) -> Image:
	if bytes.is_empty():
		return null
	var img := Image.new()
	var ext: String = path_hint.get_extension().to_lower()
	var err: int = ERR_FILE_UNRECOGNIZED
	# Alcune skin hanno PNG rinominati in .jpg (e viceversa): si prova anche l'altro formato.
	if ext == "jpg" or ext == "jpeg":
		err = img.load_jpg_from_buffer(bytes)
		if err != OK:
			err = img.load_png_from_buffer(bytes)
	else:
		err = img.load_png_from_buffer(bytes)
		if err != OK:
			err = img.load_jpg_from_buffer(bytes)
	if err != OK or img.is_empty():
		return null
	return img


## Porta l'immagine in RGBA8 (formato unico per la copia nelle pagine atlas).
static func to_rgba8(img: Image) -> Image:
	if img.is_compressed():
		img.decompress()
	if img.get_format() != Image.FORMAT_RGBA8:
		img.convert(Image.FORMAT_RGBA8)
	return img


## Taglio "Percy" delle code/corpi LN altissimi (anche 40.000 px):
## 1. Image.get_used_rect() trova la fascia completamente trasparente in alto (nativo, veloce);
## 2. la si toglie (cut_px = righe tolte, in pixel dell'originale), tenendo tutta la larghezza;
## 3. se il resto supera ancora max_h lo si ridimensiona in altezza (y_scale = px originali per px nuovi).
## Restituisce { "image", "cut_px": int, "y_scale": float, "orig_w": int, "orig_h": int }.
## Immagini già entro max_h tornano intatte (cut_px 0, y_scale 1).
static func percy_cut(img: Image, max_h: int) -> Dictionary:
	var w: int = img.get_width()
	var h: int = img.get_height()
	var result: Dictionary = {"image": img, "cut_px": 0, "y_scale": 1.0, "orig_w": w, "orig_h": h}
	if h <= max_h:
		return result
	var used: Rect2i = img.get_used_rect()
	if used.size.x <= 0 or used.size.y <= 0:
		# tutta trasparente: basta una riga
		var empty := Image.create(maxi(1, w), 1, false, Image.FORMAT_RGBA8)
		empty.fill(Color(0, 0, 0, 0))
		result["image"] = empty
		result["cut_px"] = h
		return result
	var band: int = used.position.y
	var content_h: int = h - band
	var content: Image = img.get_region(Rect2i(0, band, w, content_h)) if band > 0 else img
	var y_scale: float = 1.0
	if content_h > max_h:
		if content == img:
			content = img.duplicate() as Image
		content.resize(w, max_h, Image.INTERPOLATE_BILINEAR)
		y_scale = float(content_h) / float(max_h)
	result["image"] = content
	result["cut_px"] = band
	result["y_scale"] = y_scale
	return result


## Rifila i bordi completamente trasparenti. Restituisce { "image", "offset": Vector2i }:
## offset = posizione dei pixel tenuti dentro l'originale (serve per rimetterli al loro posto).
## Un'immagine tutta trasparente diventa 1×1.
static func trim(img: Image) -> Dictionary:
	var used: Rect2i = img.get_used_rect()
	if used.size.x <= 0 or used.size.y <= 0:
		var empty := Image.create(1, 1, false, Image.FORMAT_RGBA8)
		empty.fill(Color(0, 0, 0, 0))
		return {"image": empty, "offset": Vector2i.ZERO, "empty": true}
	if used.position == Vector2i.ZERO and used.size == img.get_size():
		return {"image": img, "offset": Vector2i.ZERO, "empty": false}
	return {"image": img.get_region(used), "offset": used.position, "empty": false}


## Ritaglio centrato a un lato massimo (in pixel dell'immagine), come i cerchi del Tamburo.
static func crop_centre(img: Image, max_w: int, max_h: int) -> Image:
	var w: int = img.get_width()
	var h: int = img.get_height()
	if w <= max_w and h <= max_h:
		return img
	var nw: int = mini(w, max_w)
	var nh: int = mini(h, max_h)
	return img.get_region(Rect2i((w - nw) / 2, (h - nh) / 2, nw, nh))


## Rimpicciolisce l'immagine di factor (0 < factor <= 1). Restituisce l'immagine (anche la stessa).
static func downscale(img: Image, factor: float) -> Image:
	if factor >= 1.0:
		return img
	var nw: int = maxi(1, roundi(img.get_width() * factor))
	var nh: int = maxi(1, roundi(img.get_height() * factor))
	img.resize(nw, nh, Image.INTERPOLATE_LANCZOS)
	return img


## Copia src nella pagina in pos e ripete i pixel del bordo per extrude pixel tutto intorno.
## Così il filtro bilineare e le mipmap leggono il colore del bordo e non quello dell'immagine
## vicina nell'atlas (niente "aloni").
static func blit_extruded(page: Image, src: Image, pos: Vector2i, extrude: int) -> void:
	var w: int = src.get_width()
	var h: int = src.get_height()
	page.blit_rect(src, Rect2i(0, 0, w, h), pos)
	if extrude <= 0:
		return
	var left := Rect2i(0, 0, 1, h)
	var right := Rect2i(w - 1, 0, 1, h)
	var top := Rect2i(0, 0, w, 1)
	var bottom := Rect2i(0, h - 1, w, 1)
	for e in range(1, extrude + 1):
		page.blit_rect(src, left, pos + Vector2i(-e, 0))
		page.blit_rect(src, right, pos + Vector2i(w - 1 + e, 0))
		page.blit_rect(src, top, pos + Vector2i(0, -e))
		page.blit_rect(src, bottom, pos + Vector2i(0, h - 1 + e))
	# angoli: il colore del pixel d'angolo
	page.fill_rect(Rect2i(pos + Vector2i(-extrude, -extrude), Vector2i(extrude, extrude)), src.get_pixel(0, 0))
	page.fill_rect(Rect2i(pos + Vector2i(w, -extrude), Vector2i(extrude, extrude)), src.get_pixel(w - 1, 0))
	page.fill_rect(Rect2i(pos + Vector2i(-extrude, h), Vector2i(extrude, extrude)), src.get_pixel(0, h - 1))
	page.fill_rect(Rect2i(pos + Vector2i(w, h), Vector2i(extrude, extrude)), src.get_pixel(w - 1, h - 1))


# Confronto esatto a blocchi, senza duplicare l'intera immagine.
static func uniform_body_end(img: Image, limit: int) -> bool:
	var w := img.get_width()
	var h := img.get_height()
	if h <= limit or limit < 4 or img.get_used_rect().position.y > w:
		return false
	var start := limit / 2
	if img.get_region(Rect2i(0, start, w, 1)).is_invisible():
		return false
	for y in range(start, h - 1, 512):
		var rows := mini(512, h - y - 1)
		if img.get_region(Rect2i(0, y, w, rows)).get_data() != img.get_region(Rect2i(0, y + 1, w, rows)).get_data():
			return false
	return true
