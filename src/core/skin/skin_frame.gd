## Un fotogramma di un elemento della skin, già sistemato in una pagina atlas.
## Tutte le informazioni per disegnarlo con draw_texture_rect_region senza oggetti intermedi.
class_name SkinFrame
extends RefCounted

## Indice della pagina atlas (SkinManifest.pages / SkinConfig.pages).
var page: int = -1
## Rettangolo dei pixel utili nella pagina (senza i 2 px di bordo estruso).
var region: Rect2i = Rect2i()
## Posizione della regione dentro l'immagine "intera" (quanto è stato rifilato a sinistra/in alto).
var offset: Vector2i = Vector2i.ZERO
## Dimensione in pixel dell'immagine intera come la vede il gioco (dopo l'eventuale taglio Percy
## e ridimensionamento, prima della rifilatura dei bordi trasparenti).
var source_size: Vector2i = Vector2i.ZERO
## True se l'immagine era tutta trasparente (es. code LN 1×1 vuote): nella pagina resta un
## pixel trasparente, ma il gioco la tratta come "assente" (il corpo arriva fino alla quota).
var empty: bool = false
## Unità logiche della skin per pixel di texture: 0,5 per @2x, 1 per le immagini normali
## (più grande se l'immagine è stata rimpicciolita per stare nei limiti di memoria).
var texel_scale: float = 1.0
## True se il file era @2x.
var hd: bool = false
## Percorso relativo del file sorgente (minuscolo), solo informativo.
var file: String = ""
## Taglio Percy: {"cut_px": int, "y_scale": float, "orig_w": int, "orig_h": int} oppure vuoto.
## cut_px = righe trasparenti tolte in alto (pixel originali); y_scale = pixel originali per
## pixel rimasto dopo il ridimensionamento in altezza.
var percy: Dictionary = {}


## Dimensione logica (unità della skin) dell'immagine intera.
func logical_size() -> Vector2:
	return Vector2(source_size) * texel_scale


## Rettangolo, in coordinate dell'immagine intera, occupato dai pixel utili.
func content_rect() -> Rect2:
	return Rect2(Vector2(offset), Vector2(region.size))


func to_dict() -> Dictionary:
	return {
		"page": page,
		"region": [region.position.x, region.position.y, region.size.x, region.size.y],
		"offset": [offset.x, offset.y],
		"source": [source_size.x, source_size.y],
		"empty": empty,
		"scale": texel_scale,
		"hd": hd,
		"file": file,
		"percy": percy,
	}


static func from_dict(d: Dictionary) -> SkinFrame:
	var f := SkinFrame.new()
	f.page = int(d.get("page", -1))
	var r: Array = d.get("region", [0, 0, 0, 0])
	f.region = Rect2i(int(r[0]), int(r[1]), int(r[2]), int(r[3]))
	var o: Array = d.get("offset", [0, 0])
	f.offset = Vector2i(int(o[0]), int(o[1]))
	var s: Array = d.get("source", [0, 0])
	f.source_size = Vector2i(int(s[0]), int(s[1]))
	f.empty = bool(d.get("empty", false))
	f.texel_scale = float(d.get("scale", 1.0))
	f.hd = bool(d.get("hd", false))
	f.file = str(d.get("file", ""))
	var p: Variant = d.get("percy", {})
	f.percy = p if p is Dictionary else {}
	return f
