## Avanzamento complessivo di un'importazione di più file (logica pura, testata).
##
## Ogni file vale la stessa fetta della barra. Dentro un file di skin (.osk) le fasi del SkinJob
## hanno pesi diversi, perché durano tempi diversi: l'estrazione e la decodifica delle immagini
## sono le più lunghe. Così la barra avanza in modo regolare invece di saltare.
class_name ImportProgress
extends RefCounted

## Fasi di SkinJob (src/runtime/skin/skin_job.gd) in ordine, con il loro peso relativo.
const SKIN_PHASES: Array[String] = ["estrazione", "indice", "decodifica", "preparazione", "packing", "pagine", "cache"]
const SKIN_WEIGHTS: Array[float] = [0.30, 0.05, 0.35, 0.05, 0.10, 0.10, 0.05]

## Nomi delle fasi da mostrare all'utente.
const PHASE_LABELS: Dictionary = {
	"estrazione": "estrazione dei file",
	"indice": "lettura dell'elenco",
	"decodifica": "decodifica delle immagini",
	"preparazione": "preparazione",
	"packing": "composizione dell'atlante",
	"pagine": "pagine dell'atlante",
	"cache": "salvataggio della cache",
	"caricamento gpu": "caricamento",
}


## Frazione 0..1 completata DENTRO una skin, dalla fase corrente e dal suo done/total.
## Fase sconosciuta: nessun avanzamento (meglio fermi che all'indietro).
static func skin_fraction(phase: String, done: int, total: int) -> float:
	var i: int = SKIN_PHASES.find(phase)
	if i < 0:
		return 0.0
	var before: float = 0.0
	for k in i:
		before += SKIN_WEIGHTS[k]
	var inside: float = clampf(float(done) / float(total), 0.0, 1.0) if total > 0 else 0.0
	return clampf(before + SKIN_WEIGHTS[i] * inside, 0.0, 1.0)


## Frazione 0..1 di tutta la coda: file_index file già finiti su file_count, più la parte del
## file in corso (current_fraction 0..1).
static func overall(file_index: int, file_count: int, current_fraction: float) -> float:
	if file_count <= 0:
		return 1.0
	return clampf((float(file_index) + clampf(current_fraction, 0.0, 1.0)) / float(file_count), 0.0, 1.0)


static func phase_label(phase: String) -> String:
	return str(PHASE_LABELS.get(phase, phase))


## Riga del registro per una fase: vuota se la fase non ha nome (niente righe bianche),
## altrimenti con l'iniziale maiuscola come le altre righe.
static func log_line(phase: String) -> String:
	var label: String = phase_label(phase)
	return label.left(1).to_upper() + label.substr(1)
