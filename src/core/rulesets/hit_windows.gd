## Finestre di giudizio. Valori in ms nella scala della MAPPA (già moltiplicati per il rate
## dove serve), così il ruleset confronta direttamente con il tempo della canzone.
## Proprietario: Agent A. Versione base dell'Orchestrator (da verificare: docs/SPEC.md §Hit Windows).
class_name HitWindows
extends RefCounted

## Mezza ampiezza (±ms) per ogni Judgement.Type valido in questa modalità.
var windows: Dictionary = {}
## True: inclusione con <= (4K classico). False: con < (Tamburo classico).
var inclusive: bool = true
## Ordine dal migliore al peggiore dei giudizi che questa modalità usa (MISS escluso).
var order: Array[Judgement.Type] = []


func window(j: Judgement.Type) -> float:
	return float(windows.get(j, 0.0))


## Oltre questa distanza (in anticipo) un input non tocca la nota.
func miss_window() -> float:
	return window(Judgement.Type.MISS)


## Giudizio per uno scarto assoluto. NONE se fuori anche dalla finestra di MISS.
func judge(abs_offset_ms: float) -> Judgement.Type:
	for j in order:
		if _inside(abs_offset_ms, window(j)):
			return j
	if _inside(abs_offset_ms, miss_window()):
		return Judgement.Type.MISS
	return Judgement.Type.NONE


func _inside(v: float, w: float) -> bool:
	return v <= w if inclusive else v < w


## Crea le finestre giuste per la mappa e le impostazioni.
static func create(b: BeatmapData, s: PlaySettings) -> HitWindows:
	if b.mode == BeatmapData.Mode.TAIKO:
		return TaikoHitWindows.make(b.overall_difficulty, s)
	return ManiaHitWindows.make(b.overall_difficulty, s)
