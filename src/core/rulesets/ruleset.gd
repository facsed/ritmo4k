## Base comune dei ruleset (regole di gioco pure, senza Node).
## Il gameplay chiama press/release al momento dell'input e update a ogni frame,
## sempre con il tempo della canzone in ms (scala della mappa).
## CONTRATTO CONGELATO nell'interfaccia pubblica. Proprietario implementazione: Agent A.
class_name Ruleset
extends RefCounted

## Emesso per ogni giudizio (anche i MISS automatici e i tick).
signal judged(event: HitEvent)

enum ObjectState {
	PENDING = 0,  ## non ancora giocato
	HOLDING = 1,  ## nota lunga tenuta / rullo o girandola in corso
	HIT = 2,      ## completato con successo
	MISSED = 3,   ## mancato (o nota lunga rilasciata troppo presto)
}

var beatmap: BeatmapData
var settings: PlaySettings
var windows: HitWindows
## Stato di ogni oggetto (ObjectState), indicizzato come beatmap.hit_objects.
var states: PackedByteArray = PackedByteArray()
## Tutti gli eventi emessi, in ordine.
var events: Array[HitEvent] = []

# --- Indice temporale (costruito una volta in setup, poi solo letto) ---
# Gli oggetti di beatmap.hit_objects sono già ordinati per tempo (BeatmapData.sort_and_reindex),
# quindi bastano due array compatti per trovare con una ricerca binaria (bsearch, O(log N))
# "da quale oggetto comincio" invece di scorrere tutta la lista.
## Inizio di ogni oggetto (ms), nello stesso ordine di hit_objects: non decrescente.
var _start_times: PackedInt32Array = PackedInt32Array()
## Fine più lontana tra gli oggetti 0..i (max di inizio/fine): anche questo non decrescente.
## Serve a get_visible_range: una nota lunga iniziata presto può essere ancora visibile.
var _end_prefix_max: PackedInt32Array = PackedInt32Array()
## Quanti oggetti hanno il giudizio finale (o sono stati saltati da on_seek).
## Con questo contatore is_finished() costa O(1) invece di scorrere tutti gli stati a ogni frame.
var _finished_count: int = 0


## Fabbrica: il ruleset giusto per la modalità della mappa.
static func create(b: BeatmapData, s: PlaySettings) -> Ruleset:
	var r: Ruleset = TaikoRuleset.new() if b.mode == BeatmapData.Mode.TAIKO else ManiaRuleset.new()
	r.setup(b, s)
	return r


func setup(b: BeatmapData, s: PlaySettings) -> void:
	beatmap = b
	settings = s if s != null else PlaySettings.new()
	windows = HitWindows.create(b, settings)
	states.resize(b.hit_objects.size())
	states.fill(ObjectState.PENDING)
	events.clear()
	_finished_count = 0
	_build_time_index()


func _build_time_index() -> void:
	var n: int = beatmap.hit_objects.size()
	_start_times.resize(n)
	_end_prefix_max.resize(n)
	var far: int = -2147483647
	for i in n:
		var o: HitObjectData = beatmap.hit_objects[i]
		_start_times[i] = o.time_ms
		far = maxi(far, maxi(o.time_ms, o.end_time_ms))
		_end_prefix_max[i] = far


## Indice del primo oggetto che inizia a time_ms o dopo (hit_objects.size() se nessuno).
## Ricerca binaria: O(log N).
func first_index_at(time_ms: float) -> int:
	return _start_times.bsearch(ceili(time_ms), true)


## Oggetti da disegnare tra t_from e t_to (ms, scala della mappa): Vector2i(primo, ultimo_escluso)
## sugli indici di beatmap.hit_objects, da usare come `for i in range(r.x, r.y)`.
## - comprende tutti gli oggetti che iniziano entro t_to e finiscono (o iniziano) da t_from in poi;
## - è un intervallo CONSERVATIVO: se prima c'è una nota lunga che dura molto, può contenere
##   qualche oggetto breve già finito: il playfield lo salta guardando la fine dell'oggetto.
## Due ricerche binarie, nessuna allocazione: si può chiamare a ogni frame.
func get_visible_range(t_from: float, t_to: float) -> Vector2i:
	var hi: int = _start_times.bsearch(floori(t_to) + 1, true)
	var lo: int = _end_prefix_max.bsearch(ceili(t_from), true)
	return Vector2i(mini(lo, hi), hi)


## Riposiziona il ruleset al tempo time_ms come se la partita cominciasse lì (pratica A-B, seek):
## - gli oggetti che iniziano PRIMA di time_ms sono "saltati": contano come conclusi, nessun evento,
##   stato HIT (così i playfield non li disegnano più);
## - quelli da time_ms in poi tornano PENDING e si giudicano normalmente;
## - note tenute e input in attesa vengono azzerati; gli eventi già emessi restano in `events`
##   (chi vuole statistiche nuove crea ScoreProcessor/HealthProcessor nuovi).
## Costa O(N) (azzera gli stati) più ricerche binarie per i cursori: va bene al seek, non a ogni frame.
func on_seek(_time_ms: float) -> void:
	pass


## Numero di corsie di input (4K: 4; Tamburo: 4 = bordo sx, centro sx, centro dx, bordo dx).
func lane_count() -> int:
	return 4


func press(_lane: int, _time_ms: float) -> void:
	pass


func release(_lane: int, _time_ms: float) -> void:
	pass


## Da chiamare a ogni frame: MISS automatici, fine delle note lunghe, rulli, girandole.
func update(_time_ms: float) -> void:
	pass


## True quando tutti gli oggetti sono stati giudicati. O(1): il gameplay lo chiama a ogni frame.
func is_finished() -> bool:
	return _finished_count >= states.size()


## Quanti giudizi "base" (Judgement.is_basic) produrrà una partita completa.
## Serve a ScoreProcessor per accuracy e punteggio massimo.
func judgeable_count() -> int:
	return beatmap.hit_objects.size()


## Sequenza di input perfetti per l'autoplay: Array di [time_ms: float, lane: int, pressed: bool]
## ordinata per tempo (a parità di tempo prima i rilasci).
func autoplay_frames() -> Array:
	return []


## Emette un giudizio (usato dalle sottoclassi).
func _emit(e: HitEvent) -> void:
	events.append(e)
	judged.emit(e)


## Rate effettivo (per convertire gli scarti in ms reali).
func _rate() -> float:
	return ModSystem.effective_rate(settings)


## Ordina i frame dell'autoplay: per tempo, a parità prima i rilasci.
static func _sort_frames(frames: Array) -> void:
	frames.sort_custom(func(a: Array, b: Array) -> bool:
		if a[0] != b[0]:
			return a[0] < b[0]
		return (not a[2]) and b[2])
