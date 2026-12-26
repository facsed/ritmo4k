## Legge la posizione della musica su un thread proprio, così il gioco non aspetta mai il mixer.
##
## AudioServer.get_time_since_last_mix() attende che il mixer abbia finito. Di solito è un attimo, ma
## con «mantieni l'intonazione» il correttore del tono lavora a lungo: fino a 9 ms su un PC, circa
## 20 sul telefono. Letta da _process, quell'attesa diventava un fotogramma perso (Jumpstream a
## 1,05x sul Nothing Phone 3: circa 1.600). Qui la aspetta questo thread; SongClock prende l'ultima
## misura con il suo istante, e il filtro la usa come se fosse stata letta allora.
##
## Nemmeno questo thread deve mettersi in coda. Su Android il mixer non aspetta: se trova il blocco
## preso manda 23 ms di silenzio, e fra un blocco audio e il successivo un lettore in coda lo prende
## prima di lui. Per questo si guarda la posizione, che si legge senza blocco: finché cambia il mixer
## lavora; quando è ferma da IDLE_USEC ha finito, e solo allora si chiede il tempo. Una volta per giro.
class_name AudioPositionReader
extends RefCounted

## Pausa fra due sguardi alla posizione.
const POLL_USEC := 2000
## Posizione ferma da tanto: il mixer è a riposo. Sopra la durata di un passo col correttore del tono
## (512 campioni, circa 5 ms sul telefono), sotto la distanza fra due passi (10,7 ms a 48 kHz).
const IDLE_USEC := 7000
## Su Android i blocchi sono da 23 ms e i core più lenti: c'è posto per un margine più largo.
const IDLE_MOBILE_USEC := 10_000
## Se il mixer non riposa mai, una lettura ogni tanto: senza, l'orologio perderebbe l'audio.
const FORCE_USEC := 2_000_000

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


## Decide quando leggere, dati posizione e istante di ogni sguardo. Separata per i test.
class IdleWatch extends RefCounted:
	var _pos: float = -1.0
	var _changed: int = 0
	var _fresh: bool = false
	var _asked: int = 0
	var _idle: int = IDLE_USEC

	func _init(idle_usec: int = IDLE_USEC) -> void:
		_idle = idle_usec

	func reset(now_usec: int) -> void:
		_pos = -1.0
		_fresh = false
		_asked = now_usec

	## true = il mixer ha appena finito un giro non ancora misurato.
	func look(pos_s: float, now_usec: int) -> bool:
		if pos_s != _pos:
			_pos = pos_s
			_changed = now_usec
			_fresh = true
		if not _fresh or (now_usec - _changed < _idle and now_usec - _asked < FORCE_USEC):
			return false
		_fresh = false
		_asked = now_usec
		return true

	## Il mixer è ripartito durante la lettura: si aspetta il giro nuovo.
	func retry() -> void:
		_fresh = true


func _run() -> void:
	var watch := IdleWatch.new(IDLE_MOBILE_USEC if OS.has_feature("mobile") else IDLE_USEC)
	var seen: AudioStreamPlayback = null
	while true:
		_lock.lock()
		var playback: AudioStreamPlayback = _playback
		var quit: bool = _quit
		_lock.unlock()
		if quit:
			return
		if playback == null:
			seen = null
			_wake.wait()
			continue
		if playback != seen:
			seen = playback
			watch.reset(Time.get_ticks_usec())
		var pos_s: float = playback.get_playback_position()
		if not watch.look(pos_s, Time.get_ticks_usec()):
			playback = null
			OS.delay_usec(POLL_USEC)
			continue
		var since: float = AudioServer.get_time_since_last_mix()  # l'unica lettura che prende il blocco
		var now: int = Time.get_ticks_usec()
		if playback.get_playback_position() != pos_s:
			watch.retry()
		else:
			_lock.lock()
			if _playback == playback:
				_stamp = now
				_pos_s = pos_s
				_since_s = since
			_lock.unlock()
		playback = null
		OS.delay_usec(POLL_USEC)
