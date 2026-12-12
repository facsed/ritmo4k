## Regole uniche per i testi che possono essere lunghi (v0.6, piano 3.2).
##
## Il problema: in Godot una Label senza troncamento (clip_text = false, nessun overrun) dichiara
## come larghezza minima TUTTO il testo. Dentro HBox/VBox/PanelContainer quella larghezza sale
## fino alla schermata: un nome di difficoltà come "-90OFFSET…" o un titolo lunghissimo
## allargava il layout oltre i 1280 px e rompeva lo schermo intero.
## Le quattro regole (usale invece di impostare a mano le proprietà):
##  - title():     titoli e artisti in liste e intestazioni: una riga, "…" in fondo, si allarga
##                 quanto c'è posto ma non chiede mai più spazio del genitore;
##  - pill():      tag e badge: larghezza massima fissa (custom_maximum_size di Godot 4.8),
##                 "…" e testo completo nel tooltip;
##  - multiline(): descrizioni ed errori: va a capo anche dentro parole senza spazi e CJK;
##  - cap_flow():  righe di pill in un HFlowContainer: al massimo N visibili + "+N".
class_name UiTextPolicy
extends RefCounted

## Larghezza massima di un tag/badge (px a 1280×720).
const TAG_PILL_MAX_WIDTH_PX := 140.0
## Pill visibili in una riga di tag prima del "+N".
const TAG_MAX_VISIBLE_COUNT := 4


## Titolo o artista su una riga: tronca con "…", non allarga i contenitori, non collassa a 1 px
## (SIZE_EXPAND_FILL: prende lo spazio libero della riga).
static func title(l: Label, max_width: float = -1.0) -> Label:
	l.clip_text = true
	l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if max_width > 0.0:
		l.custom_maximum_size = Vector2(max_width, -1.0)
	l.tooltip_text = l.text
	return l


## Tag o badge: abbraccia i testi corti, si ferma a max_width con "…" (tooltip = testo intero).
static func pill(l: Label, max_width: float = TAG_PILL_MAX_WIDTH_PX) -> Label:
	l.clip_text = true
	l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	l.custom_maximum_size = Vector2(max_width, -1.0)
	l.tooltip_text = l.text
	l.mouse_filter = Control.MOUSE_FILTER_PASS  # il tooltip ha bisogno del mouse
	return l


## Testo su più righe che non sfora mai: va a capo anche dentro token senza spazi.
static func multiline(l: Label) -> Label:
	l.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.custom_minimum_size = Vector2(1.0, l.custom_minimum_size.y)
	return l


## Mostra al massimo `max_visible` figli del contenitore; gli altri si nascondono e compare una
## pill "+N" (creata da make_more, che riceve N). Restituisce quanti sono stati nascosti.
static func cap_flow(box: Container, max_visible: int, make_more: Callable) -> int:
	var items: Array[Control] = []
	for c in box.get_children():
		if c is Control and not c.has_meta("ui_more"):
			items.append(c)
		elif c.has_meta("ui_more"):
			box.remove_child(c)
			c.queue_free()
	var hidden: int = maxi(0, items.size() - max_visible)
	for i in items.size():
		items[i].visible = i < max_visible
	if hidden > 0 and make_more.is_valid():
		var more: Control = make_more.call(hidden)
		more.set_meta("ui_more", true)
		box.add_child(more)
	return hidden
