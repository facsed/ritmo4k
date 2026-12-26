## Legge la posizione della musica su un thread proprio, così il gioco non aspetta mai il mixer.
##
## AudioServer.get_time_since_last_mix() attende che il mixer abbia finito. Di solito è un attimo, ma
## con «mantieni l'intonazione» il correttore del tono lavora a lungo: fino a 9 ms su un PC, circa
## 20 sul telefono. Letta da _process, quell'attesa diventava un fotogramma perso (Jumpstream a
## 1,05x sul Nothing Phone 3: circa 1.600). Qui la aspetta questo thread; SongClock prende l'ultima
## misura con il suo istante, e il filtro la usa come se fosse stata letta allora.
class_name AudioPositionReader
extends RefCounted

## Pausa fra due letture: circa una per fotogramma a 120 Hz.
const PERIOD_USEC := 8000

var _thread: Thread = null
var _wake := Semaphore.new()
var _lock := Mutex.new()
var _playback: AudioStreamPlayback = null
var _quit: bool = false
## Ultima misura non ancora ritirata: istante (-1 = nessuna), posizione e tempo dall'ultimo mix.
var _stamp: int = -1
var _pos_s: float = 0.0
var _since_s: float = 0.0


## Comincia a seguire una riproduzione; null = riposo. Le misure precedenti vengono buttate.
func follow(playback: AudioStreamPlayback) -> void:
	_lock.lock()
	var was_idle: bool = _playback == null
	_playback = playback
	_stamp = -1
	_lock.unlock()
	if playback == null:
		return
	if _thread == null:
		_thread = Thread.new()
		_thread.start(_run)
	if was_idle:
		_wake.post()


## Ritira l'ultima misura: into = [posizione (s), tempo dall'ultimo mix (s)]. Restituisce il suo
## istante in microsecondi, -1 se non ce n'è una nuova.
func take(into: PackedFloat64Array) -> int:
	_lock.lock()
	var stamp: int = _stamp
	into[0] = _pos_s
	into[1] = _since_s
	_stamp = -1
	_lock.unlock()
	return stamp


## Da chiamare prima di eliminare chi lo usa: chiude il thread.
func close() -> void:
	if _thread == null:
		return
	_lock.lock()
	_quit = true
	_playback = null
	_lock.unlock()
	_wake.post()
	_thread.wait_to_finish()
	_thread = null
	_quit = false


func _run() -> void:
	while true:
		_lock.lock()
		var playback: AudioStreamPlayback = _playback
		var quit: bool = _quit
		_lock.unlock()
		if quit:
			return
		if playback == null:
			_wake.wait()
			continue
		# Se fra le due letture il mixer ha girato (il secondo valore è più piccolo), la posizione
		# può essere di un blocco diverso: si rilegge.
		var since1: float = AudioServer.get_time_since_last_mix()
		var pos_s: float = playback.get_playback_position()
		var since2: float = AudioServer.get_time_since_last_mix()
		if since2 < since1:
			pos_s = playback.get_playback_position()
		var now: int = Time.get_ticks_usec()
		_lock.lock()
		if _playback == playback:
			_stamp = now
			_pos_s = pos_s
			_since_s = since2
		_lock.unlock()
		playback = null
		OS.delay_usec(PERIOD_USEC)
