## Un elemento da disegnare calcolato dalle funzioni di layout (ManiaLayout, TaikoLayout):
## dove (rettangolo già posizionato), con che ancora, scala, colore, fusione e ribaltamenti.
## Se key è "" (o la skin non ha quell'immagine) il playfield disegna un rettangolo procedurale
## col colore indicato.
class_name SkinDrawItem
extends RefCounted

enum Blend { NORMAL, ADD, MULTIPLY }

## Nome del ruolo (es. "column_bg", "key", "stage_light", "lighting_n").
var id: String = ""
## Chiave dell'elemento nella skin (SkinConfig / SkinManifest.elements), "" = procedurale.
var key: String = ""
## Colonna (4K) o -1.
var column: int = -1
## Rettangolo di destinazione in coordinate del playfield, già ancorato.
var rect: Rect2 = Rect2()
## Punto di ancoraggio in coordinate del playfield e sua posizione relativa nel rettangolo
## (0,0 = in alto a sinistra, 0.5,1 = in basso al centro).
var position: Vector2 = Vector2.ZERO
var anchor: Vector2 = Vector2.ZERO
## Pixel del playfield per unità logica della texture (già con il segno del ribaltamento).
var scale: Vector2 = Vector2.ONE
var colour: Color = Color.WHITE
var blend: int = Blend.NORMAL
var flip_h: bool = false
var flip_v: bool = false
## Ordine di disegno: valori più alti sopra.
var z: int = 0
## Quando è visibile: "always", "pressed", "released", "kiai", "holding", "event".
var visible_when: String = "always"
## v0.6: elemento che la skin vuole nascosto (chiave esplicita in skin.ini con file mancante o
## "_blank"): non si disegna nulla, nemmeno il ripiego testuale o procedurale.
var suppressed: bool = false
## Elemento che questo oggetto rappresenta anche quando key è "" (es. "hit300g").
var source_key: String = ""


static func make(p_id: String, p_key: String, p_rect: Rect2, p_anchor: Vector2, p_z: int) -> SkinDrawItem:
	var it := SkinDrawItem.new()
	it.id = p_id
	it.key = p_key
	it.rect = p_rect
	it.anchor = p_anchor
	it.position = p_rect.position + p_rect.size * p_anchor
	it.z = p_z
	return it


## Rettangolo di dimensione size con il punto anchor (relativo) posto in pos.
static func anchored_rect(pos: Vector2, size: Vector2, anchor: Vector2) -> Rect2:
	return Rect2(pos - size * anchor, size)
