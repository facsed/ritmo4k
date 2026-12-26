## Misura il ritardo dell'audio di Android, che Godot non conosce. La crea Router.
##
## Su PC AudioServer.get_output_latency() dice quanto tempo passa fra il mixer e le casse; su Android
## vale sempre 0. Il ritardo vero può superare i 200 ms: Godot apre OpenSL con SL_IID_EFFECTSEND, che
## esclude il percorso veloce, e Android sceglie quello con la coda lunga pensato per la musica.
##
## Qui si apre una traccia muta che segue lo stesso percorso e si chiede ad Android quale campione è
## arrivato all'uscita (AudioTrack.getTimestamp). La distanza dai campioni consegnati è il ritardo.
## Si misura all'avvio e quando cambia l'uscita (cuffie, Bluetooth), su un thread a parte.
class_name DeviceLatency
extends Node

## Ritardo misurato in ms reali (sempre sul thread principale).
signal measured(ms: float)

## Frequenza e blocco del driver OpenSL di Godot: due blocchi sono sempre in coda prima della traccia.
const MIX_RATE := 44_100.0
const QUEUED_FRAMES := 2048
const CHECK_SEC := 2.0
const MAX_ATTEMPTS := 3
## I primi campioni non contano: la traccia si sta ancora riempiendo.
const SETTLE_USEC := 1_000_000
const MEASURE_USEC := 2_500_000
const POLL_USEC := 3000
const MIN_SAMPLES := 8
## Oltre questi limiti la risposta di Android non è credibile.
const MAX_MS := 800.0
const MAX_SPREAD_MS := 30.0

# Costanti di android.media.
const STREAM_MUSIC := 3
const CHANNEL_OUT_STEREO := 12
const ENCODING_PCM_16BIT := 2
const MODE_STREAM := 1
const WRITE_NON_BLOCKING := 1
const STATE_INITIALIZED := 1
const GET_DEVICES_OUTPUTS := 2

## Ultimo ritardo misurato; 0 fuori da Android o finché non c'è una misura.
static var current_ms: float = 0.0

var _timer := Timer.new()
var _manager: JavaObject = null
var _route: String = ""
var _attempts: int = 0
var _thread: Thread = null
var _stop: bool = false


func _ready() -> void:
	if not OS.has_feature("android") or not Engine.has_singleton("AndroidRuntime"):
		return
	process_mode = Node.PROCESS_MODE_ALWAYS
	var context: JavaObject = Engine.get_singleton("AndroidRuntime").getApplicationContext()
	_manager = context.getSystemService("audio") if context != null else null
	if _manager == null:
		return
	_timer.wait_time = CHECK_SEC
	_timer.timeout.connect(_check)
	add_child(_timer)
	_timer.start()


func _exit_tree() -> void:
	_stop = true
	if _thread != null:
		_thread.wait_to_finish()
		_thread = null


## Latenza totale fra il mixer e l'orecchio, in secondi. Da usare al posto di AudioServer.
static func output_latency_s() -> float:
	return AudioServer.get_output_latency() + current_ms * 0.001


## Ms fra la consegna di un campione e la sua uscita. `position` è uscito age_nsec fa.
static func queue_ms(written: int, position: int, age_nsec: int) -> float:
	return (float(written - position) / MIX_RATE - float(age_nsec) * 1.0e-9) * 1000.0


## Ritardo per il gioco dai campioni raccolti; -1 se sono pochi o troppo diversi fra loro.
static func estimate(samples: PackedFloat64Array) -> float:
	if samples.size() < MIN_SAMPLES:
		return -1.0
	var sorted: PackedFloat64Array = samples.duplicate()
	sorted.sort()
	var n: int = sorted.size()
	@warning_ignore("integer_division")
	var spread: float = sorted[n * 3 / 4] - sorted[n / 4]
	var total: float = CalibrationMath.median(sorted) + QUEUED_FRAMES / MIX_RATE * 1000.0
	return total if spread <= MAX_SPREAD_MS and total > 0.0 and total <= MAX_MS else -1.0


func _check() -> void:
	if _thread != null:
		return
	var route: String = _output_route()
	if route != _route:
		_route = route
		_attempts = 0
	elif _attempts == 0:
		return
	if _attempts >= MAX_ATTEMPTS:
		return
	_attempts += 1
	_thread = Thread.new()
	_thread.start(_measure)


## Le uscite collegate: se cambiano, può essere cambiato anche il ritardo.
func _output_route() -> String:
	var ids: PackedStringArray = []
	for device: JavaObject in _manager.getDevices(GET_DEVICES_OUTPUTS):
		ids.append(str(device.getId()))
	return ",".join(ids)


func _measure() -> void:
	var samples := PackedFloat64Array()
	var track_class: JavaClass = JavaClassWrapper.wrap("android.media.AudioTrack")
	var system: JavaClass = JavaClassWrapper.wrap("java.lang.System")
	var stamp_class: JavaClass = JavaClassWrapper.wrap("android.media.AudioTimestamp")
	if track_class != null and system != null and stamp_class != null:
		var size: int = int(track_class.getMinBufferSize(int(MIX_RATE), CHANNEL_OUT_STEREO, ENCODING_PCM_16BIT))
		var track: JavaObject = track_class.AudioTrack(STREAM_MUSIC, int(MIX_RATE), CHANNEL_OUT_STEREO,
				ENCODING_PCM_16BIT, size, MODE_STREAM) if size > 0 else null
		if track != null and int(track.getState()) == STATE_INITIALIZED:
			_sample_track(track, stamp_class.AudioTimestamp(), system, size, samples)
		if track != null:
			track.release()
	JavaClassWrapper.get_exception()
	_finish.call_deferred(estimate(samples))


func _sample_track(track: JavaObject, stamp: JavaObject, system: JavaClass, size: int, samples: PackedFloat64Array) -> void:
	var silence := PackedByteArray()
	silence.resize(size)
	var written: int = 0
	var begin: int = Time.get_ticks_usec()
	track.play()
	while not _stop and Time.get_ticks_usec() - begin < MEASURE_USEC:
		var bytes: int = int(track.write(silence, 0, size, WRITE_NON_BLOCKING))
		if bytes < 0:
			return
		@warning_ignore("integer_division")
		written += bytes / 4
		# Solo appena riempita: anche la traccia di Godot viene riempita ogni volta che si svuota.
		if bytes > 0 and Time.get_ticks_usec() - begin > SETTLE_USEC and bool(track.getTimestamp(stamp)):
			samples.append(queue_ms(written, int(stamp.framePosition), int(system.nanoTime()) - int(stamp.nanoTime)))
		OS.delay_usec(POLL_USEC)


func _finish(ms: float) -> void:
	_thread.wait_to_finish()
	_thread = null
	if ms < 0.0:
		return
	_attempts = 0
	current_ms = ms
	print("[audio] ritardo dell'uscita: %.0f ms" % ms)
	measured.emit(ms)
