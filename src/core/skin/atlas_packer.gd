## Bin packing di rettangoli in pagine quadrate (atlas), algoritmo MaxRects con euristica
## "Bottom-Left" (Jukka Jylänki, "A Thousand Ways to Pack the Bin", 2010): fra i posti liberi
## si sceglie quello col bordo inferiore più in alto, poi più a sinistra. Rispetto a "Best Short
## Side Fit" riempie le pagine dall'angolo in alto a sinistra, così l'ultima pagina si può
## ritagliare alla parte usata (meno VRAM e meno byte nella cache).
##
## Perché MaxRects e non "shelf" (scaffali): le skin mescolano forme molto diverse (corpi LN alti
## e stretti, barre del Tamburo larghe e basse, cerchi quadrati, decine di fotogrammi uguali).
## Lo shelf spreca tutto lo spazio sopra gli elementi bassi di uno scaffale; MaxRects tiene una
## lista dei rettangoli liberi massimali e riempie anche i buchi, con pagine più piene (meno VRAM).
## Il costo, O(n² · liberi), è trascurabile per le poche centinaia di immagini di una skin.
##
## Ogni rettangolo viene ingrandito di 2 × padding (lo spazio per l'estrusione dei bordi):
## la posizione restituita è quella dei pixel utili, già spostata di padding.
class_name AtlasPacker
extends RefCounted

## Risultato del packing.
## placements[i] = { "page": int, "position": Vector2i } per l'elemento i, oppure {} se l'elemento
## è più grande della pagina (lo deve gestire il chiamante, es. pagina dedicata).
## page_sizes[p] = dimensione effettivamente usata della pagina p (ritagliabile, multipla di 4).
var placements: Array[Dictionary] = []
var page_sizes: Array[Vector2i] = []
var page_count: int = 0

var _page_size: int = 2048
var _padding: int = 2
## Per ogni pagina: lista dei rettangoli liberi massimali (Rect2i).
var _free: Array = []
var _used: Array[Vector2i] = []


## Impacchetta sizes (dimensioni dei pixel utili) in pagine page_size × page_size.
static func pack(sizes: Array[Vector2i], page_size: int = 2048, padding: int = 2) -> AtlasPacker:
	var p := AtlasPacker.new()
	p._page_size = page_size
	p._padding = padding
	p.placements.resize(sizes.size())
	for i in sizes.size():
		p.placements[i] = {}
	var order: Array[int] = []
	for i in sizes.size():
		order.append(i)
	# Più alti prima: con "Bottom-Left" formano righe ordinate, come scaffali ma senza sprechi.
	order.sort_custom(func(a: int, b: int) -> bool:
		var sa: Vector2i = sizes[a]
		var sb: Vector2i = sizes[b]
		if sa.y != sb.y:
			return sa.y > sb.y
		if sa.x != sb.x:
			return sa.x > sb.x
		return a < b)
	for i in order:
		var s: Vector2i = sizes[i]
		var w: int = s.x + padding * 2
		var h: int = s.y + padding * 2
		if s.x <= 0 or s.y <= 0 or w > page_size or h > page_size:
			continue  # troppo grande (o vuoto): resta {}
		var placed: bool = false
		for page in p.page_count:
			var pos: Vector2i = p._insert(page, w, h)
			if pos.x >= 0:
				p.placements[i] = {"page": page, "position": pos + Vector2i(padding, padding)}
				placed = true
				break
		if not placed:
			p._new_page()
			var pos2: Vector2i = p._insert(p.page_count - 1, w, h)
			p.placements[i] = {"page": p.page_count - 1, "position": pos2 + Vector2i(padding, padding)}
	for page in p.page_count:
		var u: Vector2i = p._used[page]
		p.page_sizes.append(Vector2i(_round4(u.x), _round4(u.y)))
	return p


## Rettangolo occupato (con il padding) dall'elemento i, utile per i controlli di sovrapposizione.
func padded_rect(i: int, size: Vector2i) -> Rect2i:
	var pl: Dictionary = placements[i]
	if pl.is_empty():
		return Rect2i()
	var pos: Vector2i = pl["position"]
	return Rect2i(pos - Vector2i(_padding, _padding), size + Vector2i(_padding * 2, _padding * 2))


static func _round4(v: int) -> int:
	# multipli di 4: richiesto dai formati compressi a blocchi (ETC2/ASTC 4×4)
	return maxi(4, (v + 3) / 4 * 4)


func _new_page() -> void:
	_free.append([Rect2i(0, 0, _page_size, _page_size)])
	_used.append(Vector2i.ZERO)
	page_count += 1


## Cerca il posto migliore (Bottom-Left) e aggiorna i rettangoli liberi. (-1,-1) se non c'è.
func _insert(page: int, w: int, h: int) -> Vector2i:
	var free: Array = _free[page]
	var best_bottom: int = 1 << 30
	var best_x: int = 1 << 30
	var best := Rect2i(-1, -1, 0, 0)
	for r in free:
		var fr: Rect2i = r
		if fr.size.x >= w and fr.size.y >= h:
			var bottom: int = fr.position.y + h
			if bottom < best_bottom or (bottom == best_bottom and fr.position.x < best_x):
				best_bottom = bottom
				best_x = fr.position.x
				best = Rect2i(fr.position, Vector2i(w, h))
	if best.position.x < 0:
		return Vector2i(-1, -1)
	_place(page, best)
	return best.position


## Toglie node dai rettangoli liberi: ogni libero che lo interseca viene spezzato in (al massimo)
## quattro rettangoli massimali; poi si eliminano quelli contenuti in altri.
func _place(page: int, node: Rect2i) -> void:
	var free: Array = _free[page]
	var out: Array = []
	for r in free:
		var fr: Rect2i = r
		if not fr.intersects(node):
			out.append(fr)
			continue
		if node.position.x > fr.position.x:
			out.append(Rect2i(fr.position.x, fr.position.y, node.position.x - fr.position.x, fr.size.y))
		if node.end.x < fr.end.x:
			out.append(Rect2i(node.end.x, fr.position.y, fr.end.x - node.end.x, fr.size.y))
		if node.position.y > fr.position.y:
			out.append(Rect2i(fr.position.x, fr.position.y, fr.size.x, node.position.y - fr.position.y))
		if node.end.y < fr.end.y:
			out.append(Rect2i(fr.position.x, node.end.y, fr.size.x, fr.end.y - node.end.y))
	# elimina i rettangoli contenuti in un altro (non massimali)
	var pruned: Array = []
	for i in out.size():
		var a: Rect2i = out[i]
		var contained: bool = false
		for j in out.size():
			if i == j:
				continue
			var b: Rect2i = out[j]
			if b.encloses(a) and (a != b or j < i):
				contained = true
				break
		if not contained:
			pruned.append(a)
	_free[page] = pruned
	var u: Vector2i = _used[page]
	_used[page] = Vector2i(maxi(u.x, node.end.x), maxi(u.y, node.end.y))
