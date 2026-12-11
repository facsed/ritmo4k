## Input "immediato" durante la partita: Input.use_accumulated_input = false.
##
## Con l'accumulo attivo (default di Godot) gli eventi simili (movimenti del dito/mouse) vengono
## uniti e consegnati a fine frame: un tocco arriva in media mezzo frame dopo (8 ms a 60 Hz,
## 4 ms a 120 Hz) con un jitter di ±T/√12. In partita lo disattiviamo; nei menu lo rimettiamo
## com'era (l'accumulo riduce il lavoro quando la precisione non serve).
## Usato da TouchInputRouter in _enter_tree/_exit_tree; separato per poterlo testare senza autoload.
class_name ImmediateInputMode
extends RefCounted

var _saved: bool = true
var _engaged: bool = false


## Disattiva l'accumulo ricordando il valore precedente. Chiamate ripetute non fanno nulla.
func engage() -> void:
	if _engaged:
		return
	_saved = Input.use_accumulated_input
	Input.use_accumulated_input = false
	_engaged = true


## Ripristina il valore precedente.
func release() -> void:
	if not _engaged:
		return
	Input.use_accumulated_input = _saved
	_engaged = false


func is_engaged() -> bool:
	return _engaged
