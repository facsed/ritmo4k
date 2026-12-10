## Esiti possibili di un giudizio, comuni a tutte le modalità.
## CONTRATTO CONGELATO (docs/CONTRATTI.md).
##
## 4K usa PERFECT(MAX/320), GREAT(300), GOOD(200), OK(100), MEH(50), MISS.
## Tamburo usa GREAT, OK, MISS (+ TICK_* per rulli e girandole).
class_name Judgement
extends RefCounted

enum Type {
	NONE = -1,     ## nessun giudizio (es. tocco troppo in anticipo: ignorato)
	PERFECT = 0,   ## MAX / 320
	GREAT = 1,     ## 300
	GOOD = 2,      ## 200
	OK = 3,        ## 100
	MEH = 4,       ## 50
	MISS = 5,
	TICK_HIT = 6,  ## tick di rullo o colpo di girandola: niente combo, punti fissi
	TICK_MISS = 7,
}

## Tutti i tipi "veri" (esclusi NONE), in ordine dal migliore al peggiore.
const ALL: Array[Type] = [Type.PERFECT, Type.GREAT, Type.GOOD, Type.OK, Type.MEH, Type.MISS, Type.TICK_HIT, Type.TICK_MISS]


static func label(t: Type) -> String:
	match t:
		Type.PERFECT: return "MAX"
		Type.GREAT: return "300"
		Type.GOOD: return "200"
		Type.OK: return "100"
		Type.MEH: return "50"
		Type.MISS: return "MISS"
		Type.TICK_HIT: return "tick"
		Type.TICK_MISS: return "tick miss"
	return ""


## Etichetta per il Tamburo (GREAT/OK/MISS hanno nomi diversi).
static func label_taiko(t: Type) -> String:
	match t:
		Type.GREAT: return "OTTIMO"
		Type.OK: return "BUONO"
		Type.MISS: return "MANCATO"
	return label(t)


## True se il giudizio rompe la combo.
static func breaks_combo(t: Type) -> bool:
	return t == Type.MISS


## True se il giudizio conta nella combo e nell'accuracy (esclusi i tick).
static func is_basic(t: Type) -> bool:
	return t >= Type.PERFECT and t <= Type.MISS
