## Una mappa caricata da un file .osu: metadati, BPM e lista di note.
## La crea ParserOsu.carica_mappa().
class_name Mappa
extends RefCounted

var titolo: String = ""
var artista: String = ""
## Nome della difficoltà (nel file .osu si chiama "Version").
var difficolta: String = ""
## Nome del file audio, che sta nella stessa cartella del .osu.
var file_audio: String = ""
## Cartella che contiene il .osu (serve per trovare l'audio).
var cartella: String = ""
## Numero di tasti: per ora sempre 4.
var colonne: int = 4

## Cambi di BPM. Ogni elemento è un Dictionary:
## { "tempo_ms": float, "beat_ms": float, "bpm": float }
var timing_points: Array[Dictionary] = []

## Le note, ordinate per tempo_ms.
var note: Array[Nota] = []


## Percorso completo del file audio.
func percorso_audio() -> String:
	return cartella.path_join(file_audio)


## Istante in cui finisce l'ultima nota (testa o coda), in ms.
func fine_ultima_nota_ms() -> int:
	var fine: int = 0
	for nota in note:
		fine = maxi(fine, maxi(nota.tempo_ms, nota.fine_ms))
	return fine


## Riga riassuntiva per il menu e per i log.
func descrizione() -> String:
	return "%s - %s [%s]" % [artista, titolo, difficolta]
