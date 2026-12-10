## Disegna le 4 colonne, la linea di giudizio e le note che scendono.
##
## La posizione di ogni nota viene CALCOLATA dal tempo a ogni frame, non
## spostata un po' alla volta. Così, se un frame arriva in ritardo, la nota
## è comunque nel punto giusto:
##     y = linea - (tempo_nota - ora) * velocita
##
## Invece di creare un nodo per ogni nota (costoso), disegniamo tutto in
## _draw() con dei rettangoli: non si crea e non si distrugge niente.
class_name Renderer
extends Node2D

const COLORE_SFONDO_COLONNA := Color(0.07, 0.07, 0.1)
const COLORE_BORDO := Color(0.25, 0.25, 0.32)
const COLORE_LINEA := Color(1, 1, 1, 0.85)
const COLORE_PRESSIONE := Color(1, 1, 1, 0.12)
## Colonne esterne e interne con colori diversi, per leggerle meglio.
const COLORI_NOTE := [Color("6ec6ff"), Color("ff8fb1"), Color("ff8fb1"), Color("6ec6ff")]
const COLORE_MANCATA := Color(0.35, 0.35, 0.4)
const ALTEZZA_NOTA := 34.0

## Impostati da gioco.gd
var mappa: Mappa
## Velocità di scorrimento in pixel per millisecondo.
var velocita: float = 1.0
## Tempo attuale della canzone in ms (aggiornato a ogni frame).
var ora: float = 0.0
## Colonne premute in questo momento (per illuminarle).
var premute: Array[bool] = [false, false, false, false]
## Mostra il quadrato che lampeggia sui beat e il tempo (test Fase 2).
var mostra_debug: bool = true

# Layout, ricalcolato quando cambia la dimensione della finestra.
var larghezza_colonna: float = 150.0
var x_inizio: float = 0.0
var linea_y: float = 1000.0
var _altezza: float = 1280.0

## Indice della prima nota che potrebbe essere ancora visibile.
## Avanza e basta: così non scorriamo tutta la lista a ogni frame.
var _indice_primo: int = 0


## Calcola le colonne in base alla dimensione dello schermo:
## funziona sia su 16:9 che su 20:9.
func aggiorna_layout(dimensione: Vector2) -> void:
	larghezza_colonna = minf(dimensione.x / 4.0, 160.0)
	x_inizio = (dimensione.x - larghezza_colonna * 4.0) / 2.0
	linea_y = dimensione.y * 0.85
	_altezza = dimensione.y


func posizione_y(tempo_ms: float) -> float:
	return linea_y - (tempo_ms - ora) * velocita


func colonna_da_x(x: float) -> int:
	var c: int = floori((x - x_inizio) / larghezza_colonna)
	if c < 0 or c > 3:
		return -1
	return c


func _draw() -> void:
	# Colonne e pressione
	for c in 4:
		var x: float = x_inizio + c * larghezza_colonna
		draw_rect(Rect2(x, 0, larghezza_colonna, _altezza), COLORE_SFONDO_COLONNA)
		if premute[c]:
			draw_rect(Rect2(x, 0, larghezza_colonna, linea_y), COLORE_PRESSIONE)
		draw_line(Vector2(x, 0), Vector2(x, _altezza), COLORE_BORDO, 2.0)
	var x_fine: float = x_inizio + 4 * larghezza_colonna
	draw_line(Vector2(x_fine, 0), Vector2(x_fine, _altezza), COLORE_BORDO, 2.0)
	draw_rect(Rect2(x_inizio, linea_y - 3, 4 * larghezza_colonna, 6), COLORE_LINEA)

	if mappa != null:
		_disegna_note()
	if mostra_debug:
		_disegna_debug()


func _disegna_note() -> void:
	var note: Array[Nota] = mappa.note
	# Quanti ms "sopra la linea" entrano nello schermo.
	var finestra_ms: float = (linea_y + ALTEZZA_NOTA) / velocita

	# Salto le note finite da un po' (ormai sotto lo schermo).
	while _indice_primo < note.size():
		var n: Nota = note[_indice_primo]
		if maxi(n.tempo_ms, n.fine_ms) > ora - 500.0:
			break
		_indice_primo += 1

	for i in range(_indice_primo, note.size()):
		var nota: Nota = note[i]
		if nota.tempo_ms > ora + finestra_ms:
			break  # la lista è ordinata: le successive sono ancora più su
		_disegna_nota(nota)


func _disegna_nota(nota: Nota) -> void:
	var x: float = x_inizio + nota.colonna * larghezza_colonna + 4.0
	var w: float = larghezza_colonna - 8.0
	var colore: Color = COLORI_NOTE[nota.colonna]
	if nota.stato == Nota.Stato.MANCATA:
		colore = COLORE_MANCATA

	var y_testa: float = posizione_y(nota.tempo_ms)

	if nota.e_lunga():
		if nota.stato == Nota.Stato.COLPITA:
			return
		if nota.stato == Nota.Stato.TENUTA:
			y_testa = linea_y  # mentre la tieni, la testa resta sulla linea
		var y_coda: float = posizione_y(nota.fine_ms)
		if y_coda < y_testa:
			var corpo := Color(colore, 0.45)
			draw_rect(Rect2(x + w * 0.15, y_coda, w * 0.7, y_testa - y_coda), corpo)
	elif nota.stato == Nota.Stato.COLPITA:
		return

	draw_rect(Rect2(x, y_testa - ALTEZZA_NOTA, w, ALTEZZA_NOTA), colore)


## Quadrato che lampeggia a ogni beat (dal BPM della mappa) e tempo in ms.
## È il test di uscita della Fase 2: deve restare a tempo con la musica.
func _disegna_debug() -> void:
	if mappa == null or mappa.timing_points.is_empty():
		return
	var tp: Dictionary = mappa.timing_points[0]
	var beat_ms: float = tp["beat_ms"]
	var dal_beat: float = fposmod(ora - tp["tempo_ms"], beat_ms)
	var acceso: bool = ora >= tp["tempo_ms"] and dal_beat < 90.0
	draw_rect(Rect2(16, 16, 36, 36), Color.YELLOW if acceso else Color(0.2, 0.2, 0.2))
