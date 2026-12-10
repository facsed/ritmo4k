## Il Judge decide il giudizio di ogni tocco: 300, 100, 50 o MISS.
##
## Idea chiave: per ogni colonna teniamo un "puntatore" alla prima nota
## ancora da giocare. Un tocco guarda solo quella nota, nella sua colonna:
## così un tocco in una colonna vuota non consuma note delle altre.
class_name Judge
extends RefCounted

## Emesso per ogni nota giudicata. scarto_ms > 0 = in ritardo, < 0 = in anticipo.
## Per i MISS lo scarto non ha senso e vale NAN.
signal giudicata(nota: Nota, giudizio: Giudizio, scarto_ms: float)
## Emesso quando una nota lunga viene rilasciata troppo presto.
signal rilascio_anticipato(nota: Nota)

enum Giudizio { G300, G100, G50, MISS }

## Finestre di giudizio in ms (± attorno al tempo della nota).
## Partiamo larghe, come dice il piano; nella Fase 6 si stringono.
const FINESTRA_300 := 50.0
const FINESTRA_100 := 100.0
const FINESTRA_50 := 150.0

## Note divise per colonna: _per_colonna[c] è un Array[Nota] ordinato.
var _per_colonna: Array = []
## _prossima[c] = indice della prima nota ancora aperta nella colonna c.
var _prossima: PackedInt32Array = []
## Nota lunga tenuta in ogni colonna (o null).
var _tenute: Array = []


func prepara(mappa: Mappa) -> void:
	_per_colonna.clear()
	_tenute.clear()
	_prossima.resize(mappa.colonne)
	for c in mappa.colonne:
		_per_colonna.append([])
		_tenute.append(null)
		_prossima[c] = 0
	for nota in mappa.note:
		nota.stato = Nota.Stato.IN_ATTESA
		_per_colonna[nota.colonna].append(nota)


## La prima nota ancora da giocare nella colonna, o null.
func prima_nota_aperta(colonna: int) -> Nota:
	var lista: Array = _per_colonna[colonna]
	if _prossima[colonna] < lista.size():
		return lista[_prossima[colonna]]
	return null


## Trasforma lo scarto (in ms) in un giudizio.
func giudica(scarto_ms: float) -> Giudizio:
	var a: float = absf(scarto_ms)
	if a <= FINESTRA_300:
		return Giudizio.G300
	if a <= FINESTRA_100:
		return Giudizio.G100
	if a <= FINESTRA_50:
		return Giudizio.G50
	return Giudizio.MISS


## Chiamata quando un dito/tasto preme la colonna. "ora" è il tempo della
## musica al momento del tocco (dal Conductor), non quello del frame.
func su_pressione(colonna: int, ora: float) -> void:
	var nota: Nota = prima_nota_aperta(colonna)
	if nota == null:
		return
	var scarto: float = ora - nota.tempo_ms
	if scarto < -FINESTRA_50:
		return  # troppo presto: il tocco non conta e la nota resta lì
	var g: Giudizio = giudica(scarto)
	_prossima[colonna] += 1
	if g == Giudizio.MISS:
		nota.stato = Nota.Stato.MANCATA
	elif nota.e_lunga():
		nota.stato = Nota.Stato.TENUTA
		_tenute[colonna] = nota
	else:
		nota.stato = Nota.Stato.COLPITA
	giudicata.emit(nota, g, scarto if g != Giudizio.MISS else NAN)


## Chiamata quando un dito/tasto lascia la colonna.
## Prototipo: la coda delle note lunghe non dà un giudizio (Fase 5),
## ma se rilasci troppo presto la nota diventa grigia e la combo si rompe.
func su_rilascio(colonna: int, ora: float) -> void:
	var nota: Nota = _tenute[colonna]
	if nota == null:
		return
	_tenute[colonna] = null
	if ora < nota.fine_ms - FINESTRA_50:
		nota.stato = Nota.Stato.MANCATA
		rilascio_anticipato.emit(nota)
	else:
		nota.stato = Nota.Stato.COLPITA


## Da chiamare a ogni frame: le note superate da più di FINESTRA_50
## diventano MISS; le note lunghe tenute fino in fondo si chiudono.
func controlla_miss(ora: float) -> void:
	for c in _per_colonna.size():
		var lista: Array = _per_colonna[c]
		while _prossima[c] < lista.size():
			var nota: Nota = lista[_prossima[c]]
			if nota.tempo_ms + FINESTRA_50 >= ora:
				break  # le successive sono ancora più avanti
			nota.stato = Nota.Stato.MANCATA
			_prossima[c] += 1
			giudicata.emit(nota, Giudizio.MISS, NAN)
		var tenuta: Nota = _tenute[c]
		if tenuta != null and ora >= tenuta.fine_ms:
			tenuta.stato = Nota.Stato.COLPITA
			_tenute[c] = null


## Vero quando tutte le note sono state giocate.
func tutto_giudicato() -> bool:
	for c in _per_colonna.size():
		if _prossima[c] < _per_colonna[c].size() or _tenute[c] != null:
			return false
	return true


static func nome(g: Giudizio) -> String:
	return ["300", "100", "50", "MISS"][g]
