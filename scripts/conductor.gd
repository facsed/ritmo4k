## Il Conductor è l'orologio del gioco: dice a che millisecondo della
## canzone siamo. Tutto il resto (note che scendono, giudizi) chiede il
## tempo a lui, mai ai frame.
##
## Perché non basta sommare i delta dei frame? Perché i frame non sono
## regolari e, sommandoli, l'errore si accumula: dopo 2 minuti le note
## sarebbero fuori tempo. La fonte di verità è l'audio.
##
## Perché non basta leggere la posizione dell'audio? Perché avanza "a
## scatti" (a blocchi di mix) e il suono esce dalle casse con un ritardo
## (latenza). Quindi:
##   1. teniamo un orologio liscio basato sul tempo di sistema;
##   2. a ogni frame lo confrontiamo con il tempo stimato dall'audio
##      (formula della documentazione Godot "Sync the gameplay with audio");
##   3. se sono vicini lo correggiamo dolcemente, se sono lontani saltiamo.
class_name Conductor
extends Node

## Emesso quando l'audio finisce.
signal canzone_finita

## Secondi di silenzio prima che parta la canzone (tempo per prepararsi).
const PREAVVIO_MS := 2000.0
## Oltre questa differenza con l'audio, l'orologio salta invece di correggere.
const SOGLIA_SALTO_MS := 80.0
## Quanto correggiamo a ogni frame (0.1 = il 10% della differenza).
const FORZA_CORREZIONE := 0.1

enum Stato { FERMO, PREAVVIO, IN_RIPRODUZIONE, SOLO_OROLOGIO, IN_PAUSA }

## Offset dell'utente in ms (Fase 6: calibrazione). Se i tuoi tocchi sono
## in media +40 ms in ritardo, metti 40 qui e tornano a 0.
var offset_utente_ms: float = 0.0

var _player: AudioStreamPlayer
var _stato: Stato = Stato.FERMO
var _stato_prima_della_pausa: Stato = Stato.FERMO
## Tempo della canzone all'ultimo aggiornamento (senza offset utente).
var _tempo_ms: float = 0.0
## Momento (tempo di sistema, microsecondi) dell'ultimo aggiornamento.
var _ultimo_usec: int = 0


func _ready() -> void:
	_player = AudioStreamPlayer.new()
	add_child(_player)
	_player.finished.connect(_su_audio_finito)


## Fa partire il conto alla rovescia e poi la canzone.
## Se stream è null il gioco funziona lo stesso, solo senza suono.
func avvia(stream: AudioStream) -> void:
	_player.stream = stream
	_tempo_ms = -PREAVVIO_MS
	_ultimo_usec = Time.get_ticks_usec()
	_stato = Stato.PREAVVIO


## Il tempo di gioco in ms. Si può chiamare in qualsiasi momento, anche
## dentro un evento di input: aggiunge il tempo passato dall'ultimo frame.
func tempo_attuale() -> float:
	var t: float = _tempo_ms
	if _stato in [Stato.PREAVVIO, Stato.IN_RIPRODUZIONE, Stato.SOLO_OROLOGIO]:
		t += (Time.get_ticks_usec() - _ultimo_usec) / 1000.0
	return t - offset_utente_ms


func pausa() -> void:
	if _stato in [Stato.FERMO, Stato.IN_PAUSA]:
		return
	_aggiorna()
	_stato_prima_della_pausa = _stato
	_stato = Stato.IN_PAUSA
	_player.stream_paused = true


func riprendi() -> void:
	if _stato != Stato.IN_PAUSA:
		return
	_ultimo_usec = Time.get_ticks_usec()  # il tempo in pausa non conta
	_stato = _stato_prima_della_pausa
	_player.stream_paused = false


func in_pausa() -> bool:
	return _stato == Stato.IN_PAUSA


func ferma() -> void:
	_player.stop()
	_stato = Stato.FERMO


func _process(_delta: float) -> void:
	_aggiorna()


## Avanza l'orologio e lo riallinea all'audio.
func _aggiorna() -> void:
	var adesso: int = Time.get_ticks_usec()
	var trascorso_ms: float = (adesso - _ultimo_usec) / 1000.0
	_ultimo_usec = adesso

	match _stato:
		Stato.PREAVVIO:
			_tempo_ms += trascorso_ms
			# Faccio partire l'audio in anticipo di quanto vale la latenza,
			# così il primo suono esce dalle casse proprio al tempo 0.
			var latenza_ms: float = AudioServer.get_output_latency() * 1000.0
			if _tempo_ms + latenza_ms >= 0.0:
				if _player.stream == null:
					_stato = Stato.SOLO_OROLOGIO
				else:
					_player.play((_tempo_ms + latenza_ms) / 1000.0)
					_stato = Stato.IN_RIPRODUZIONE

		Stato.IN_RIPRODUZIONE:
			_tempo_ms += trascorso_ms
			var diff: float = _tempo_audio_ms() - _tempo_ms
			if absf(diff) > SOGLIA_SALTO_MS:
				_tempo_ms += diff                     # troppo lontani: salto
			else:
				_tempo_ms += diff * FORZA_CORREZIONE  # correzione dolce

		Stato.SOLO_OROLOGIO:
			_tempo_ms += trascorso_ms


## Tempo stimato dall'audio, in ms (formula della documentazione Godot):
## posizione + tempo dall'ultimo mix - latenza di uscita.
func _tempo_audio_ms() -> float:
	var secondi: float = _player.get_playback_position() \
			+ AudioServer.get_time_since_last_mix() \
			- AudioServer.get_output_latency()
	return secondi * 1000.0


func _su_audio_finito() -> void:
	# Dopo la fine dell'audio il tempo continua con l'orologio di sistema,
	# così le ultime note vengono comunque giudicate.
	_stato = Stato.SOLO_OROLOGIO
	canzone_finita.emit()
