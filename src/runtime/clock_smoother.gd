## Logica pura del filtro dell'orologio di SongClock (niente Node, niente AudioServer: testabile).
##
## IL PROBLEMA
## La posizione audio che Godot ci dà (posizione nello stream + tempo dall'ultimo mix − latenza)
## è "giusta in media" ma rumorosa: avanza a blocchi di 10–43 ms, la lettura ha jitter di
## scheduling (σ fino a ~20 ms su Android) e ogni tanto picchi di ±25 ms. L'orologio di sistema
## (Time.get_ticks_usec) invece è liscissimo ma non sa dove sia davvero l'audio, e il quarzo della
## scheda audio corre un po' diverso da quello della CPU (deriva di qualche centinaio di ppm).
##
## LA SOLUZIONE: un filtro alfa-beta (un PLL del secondo ordine) SIMMETRICO con clipping di Huber
##  - fase: tra un campione e l'altro il tempo avanza con l'orologio di sistema × rate × (1 + f);
##    a ogni campione si corregge una piccola frazione α dello scarto (stessa frazione in avanti e
##    all'indietro: niente bias). α = 1 − e^(−dt/τ) dipende dal tempo trascorso, quindi il filtro si
##    comporta uguale a 60, 90, 120 o 144 Hz;
##  - frequenza f: un integratore lento impara la deriva del quarzo (limitata a ±MAX_FREQ_CORR),
##    così a regime lo scarto medio torna a zero anche con 500 ppm di deriva;
##  - clipping di Huber: lo scarto usato per correggere è limitato a ±HUBER_DELTA_MS. Un picco di
##    40 ms pesa come uno di 12: i picchi non trascinano l'orologio, e siccome il taglio è uguale
##    nei due versi il rumore simmetrico resta a media nulla;
##  - aggancio iniziale: dopo un reset (start, seek) la frazione corretta parte da 1/n (media dei
##    primi n campioni, la stima migliore possibile) e scende fino ad α: aggancio rapido senza
##    fidarsi del primo campione;
##  - resync: oltre RESYNC_MS × max(rate, 1) di scarto per RESYNC_CONFIRM campioni di fila (nello
##    stesso verso) si salta direttamente alla posizione audio (buffer perso, cambio di dispositivo,
##    seek esterno). Un solo campione lontano è quasi sempre rumore (jitter di 4σ + un picco):
##    viene solo tagliato dal clipping, senza far saltare l'orologio di 100 ms;
##  - NESSUN campione viene scartato perché "più piccolo del precedente" (era il difetto del filtro
##    della v0.2: un cricchetto che spingeva l'orologio in anticipo). La monotonicità è garantita
##    solo sull'USCITA: time_at() non restituisce mai un valore minore del precedente (resta fermo
##    per un istante finché la stima lo raggiunge), tranne dopo reset o resync.
##
## Tutti i tempi sono in ms nella scala della MAPPA; gli istanti di sistema in microsecondi.
## Misure (test_clock_filter_bias.gd): bias medio entro ±0,5 ms e p99 sotto 4 ms con jitter
## σ 8–20 ms, picchi ±25 ms al 10%, blocchi 10–43 ms e deriva 500 ppm, a 60 e 120 Hz.
class_name ClockSmoother
extends RefCounted

## Costante di tempo della correzione di fase (ms reali). Più lunga = meno jitter, aggancio più lento.
const PHASE_TIME_CONSTANT_MS := 1200.0
## Costante di tempo dell'integratore di frequenza (ms reali). Più lunga di quella di fase: il loop è
## smorzato (niente oscillazioni). Con questi valori la deriva viene agganciata in ~3–4 s.
const FREQ_TIME_CONSTANT_MS := 3000.0
## Semi-ampiezza del clipping di Huber (ms mappa a rate 1).
const HUBER_DELTA_MS := 8.0
## Durante l'aggancio il clipping è più largo (la stima iniziale può essere lontana).
const ACQUIRE_DELTA_MS := 40.0
## Oltre questo scarto (ms mappa a rate 1) si riallinea subito alla posizione audio.
const RESYNC_MS := 100.0
## Campioni lontani consecutivi necessari per il resync (3 frame = ~50 ms a 60 Hz).
const RESYNC_CONFIRM := 3
## Correzione massima della frequenza (±2000 ppm: ben oltre la deriva di un quarzo reale).
const MAX_FREQ_CORR := 0.002
## Intervallo massimo considerato tra due campioni (dopo un blocco del gioco non si "corregge" troppo).
const MAX_DT_MS := 100.0

## Oltre questo scarto si riallinea (modificabile nei test; default RESYNC_MS).
var resync_threshold_ms: float = RESYNC_MS
## Parametri del filtro (default = costanti sopra; variabili solo per poterli provare nei test).
var phase_time_constant_ms: float = PHASE_TIME_CONSTANT_MS
var freq_time_constant_ms: float = FREQ_TIME_CONSTANT_MS
var huber_delta_ms: float = HUBER_DELTA_MS
## Numero di riallineamenti dall'inizio (diagnostica).
var resync_count: int = 0

var _rate: float = 1.0
var _est_ms: float = 0.0          # stima del tempo mappa all'istante _est_usec
var _est_usec: int = 0
var _freq: float = 0.0            # correzione relativa di frequenza (5e-4 = 500 ppm)
var _last_sample_usec: int = -1   # istante dell'ultimo campione audio (-1 = nessuno)
var _n: int = 0                   # campioni dall'ultimo reset (aggancio)
var _last_err_ms: float = 0.0     # ultimo scarto audio − stima (diagnostica)
var _far_count: int = 0           # campioni consecutivi oltre la soglia di resync
var _far_sign: float = 0.0
var _last_out_ms: float = -INF    # ultimo tempo restituito (guardiano dell'uscita)
var _frozen: bool = true          # fermo/in pausa il tempo non avanza (parte fermo: serve unfreeze)


## Riparte da t_ms all'istante now_usec (start, seek, ripresa dopo un loop).
## La correzione di frequenza imparata resta: è una proprietà dell'hardware.
func reset(t_ms: float, now_usec: int) -> void:
	_est_ms = t_ms
	_est_usec = now_usec
	_last_sample_usec = -1
	_n = 0
	_last_err_ms = 0.0
	_far_count = 0
	_last_out_ms = -INF


## Cambia il rate senza salti: il tempo attuale diventa la nuova base.
func set_rate(rate: float, now_usec: int) -> void:
	_rebase(now_usec)
	_rate = maxf(0.01, rate)


func get_rate() -> float:
	return _rate


## Blocca il tempo (pausa). Il tempo resta quello raggiunto a now_usec.
func freeze(now_usec: int) -> void:
	if _frozen:
		return
	_rebase(now_usec)
	_frozen = true


## Riprende dopo freeze(): il tempo riparte da dove si era fermato.
func unfreeze(now_usec: int) -> void:
	if not _frozen:
		return
	_frozen = false
	_est_usec = now_usec
	_last_sample_usec = -1  # il primo campione dopo la pausa non deve vedere un dt enorme
	# Il mixer si ferma e riparte solo a blocchi: dopo la pausa l'audio è spostato fino a un blocco
	# (23 ms su Android) rispetto alla stima. Ci si riaggancia subito, come dopo un seek: con la
	# correzione lenta le prime note restavano fuori tempo per qualche secondo.
	_n = 0
	_far_count = 0


func is_frozen() -> bool:
	return _frozen


## Tempo stimato (senza guardiano d'uscita) a now_usec.
func predicted_at(now_usec: int) -> float:
	if _frozen:
		return _est_ms
	return _est_ms + float(now_usec - _est_usec) * 0.001 * _rate * (1.0 + _freq)


## Tempo da mostrare/usare a now_usec: monotonico (mai minore del precedente).
func time_at(now_usec: int) -> float:
	var t: float = predicted_at(now_usec)
	if t < _last_out_ms:
		return _last_out_ms
	_last_out_ms = t
	return t


## Nuovo campione della posizione audio (già compensato con latenze, in ms mappa).
## Restituisce false solo se l'orologio è fermo (in pausa i campioni sono ignorati).
func feed_audio(audio_ms: float, now_usec: int) -> bool:
	if _frozen:
		return false
	var predicted: float = predicted_at(now_usec)
	_est_ms = predicted
	_est_usec = now_usec
	var err: float = audio_ms - predicted
	_last_err_ms = err
	var dt_ms: float = 16.0  # primo campione: un passo "tipico"
	if _last_sample_usec >= 0:
		dt_ms = clampf(float(now_usec - _last_sample_usec) * 0.001, 0.0, MAX_DT_MS)
	_last_sample_usec = now_usec
	var scale: float = maxf(_rate, 1.0)  # a rate alto gli scarti in ms mappa sono più grandi

	if absf(err) > resync_threshold_ms * scale:
		var s: float = signf(err)
		_far_count = _far_count + 1 if s == _far_sign else 1
		_far_sign = s
		if _far_count >= RESYNC_CONFIRM:
			# Troppo lontano per correggere piano: si salta (anche all'indietro, guardiano azzerato).
			_est_ms = audio_ms
			_last_out_ms = -INF
			_n = 0
			_far_count = 0
			resync_count += 1
			return true
	else:
		_far_count = 0

	_n += 1
	var alpha_ss: float = 1.0 - exp(-dt_ms / phase_time_constant_ms)
	var acquiring: bool = 1.0 / float(_n) > alpha_ss
	var alpha: float = 1.0 / float(_n) if acquiring else alpha_ss
	var delta: float = (ACQUIRE_DELTA_MS if acquiring else huber_delta_ms) * scale
	var clipped: float = clampf(err, -delta, delta)
	_est_ms += alpha * clipped
	if not acquiring:
		# Integratore di frequenza: f cresce finché lo scarto medio non torna a zero.
		# Il fattore dt/τ_f² rende la banda del loop indipendente dalla frequenza dei campioni.
		var k: float = 0.0 if freq_time_constant_ms <= 0.0 else dt_ms / (freq_time_constant_ms * freq_time_constant_ms)
		_freq = clampf(_freq + k * clipped / _rate, -MAX_FREQ_CORR, MAX_FREQ_CORR)
	return true


## Correzione di frequenza stimata in parti per milione (diagnostica).
func frequency_correction_ppm() -> float:
	return _freq * 1.0e6


## Ultimo scarto misurato tra campione audio e stima, in ms mappa (diagnostica).
func last_error_ms() -> float:
	return _last_err_ms


## true durante l'aggancio iniziale (dopo start/seek/resync).
func is_acquiring() -> bool:
	return _n == 0 or 1.0 / float(_n) > 1.0 - exp(-16.0 / phase_time_constant_ms)


func _rebase(now_usec: int) -> void:
	_est_ms = predicted_at(now_usec)
	_est_usec = now_usec
