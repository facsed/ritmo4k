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


## True quando tutti gli oggetti sono stati giudicati.
func is_finished() -> bool:
	for s in states:
		if s == ObjectState.PENDING or s == ObjectState.HOLDING:
			return false
	return true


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
