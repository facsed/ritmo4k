## Finestre di giudizio. Valori in ms nella scala della MAPPA (già moltiplicati per il rate
## dove serve), così il ruleset confronta direttamente con il tempo della canzone.
## Proprietario: Agent A. Interfaccia CONGELATA (window, miss_window, judge, create).
##
## Convenzione: ogni finestra è una "mezza ampiezza" (±ms) e l'inclusione è sempre "<=".
## Le regole di arrotondamento del client classico sono già dentro i valori:
## - 4K: floor(x) + 0,5  (equivale a "errore arrotondato <= finestra troncata")
## - Tamburo: floor(x) - 0,5 per OTTIMO/BUONO (equivale a "errore arrotondato < finestra troncata")
## Fonte: ppy/osu ManiaHitWindows.cs, TaikoHitWindows.cs, HitWindows.ResultFor() (usa "<=").
class_name HitWindows
extends RefCounted

## Mezza ampiezza (±ms) per ogni Judgement.Type valido in questa modalità (MISS incluso).
var windows: Dictionary = {}
## True: inclusione con <= (sempre vero ora: l'arrotondamento è nei valori, vedi sopra).
var inclusive: bool = true
## Ordine dal migliore al peggiore dei giudizi che questa modalità usa (MISS escluso).
var order: Array[Judgement.Type] = []
## Ritardo massimo (ms, scala mappa) con cui una nota si può ancora colpire.
## Oltre questo limite la nota non colpita diventa MISS da sola.
var late_limit_ms: float = 0.0


func window(j: Judgement.Type) -> float:
	return float(windows.get(j, 0.0))


## Oltre questa distanza (in anticipo) un input non tocca la nota.
func miss_window() -> float:
	return window(Judgement.Type.MISS)


## Ritardo oltre il quale una nota non colpita è persa (vedi late_limit_ms).
func late_miss_limit() -> float:
	return late_limit_ms


## Giudizio per uno scarto assoluto. NONE se fuori anche dalla finestra di MISS.
func judge(abs_offset_ms: float) -> Judgement.Type:
	for j in order:
		if _inside(abs_offset_ms, window(j)):
			return j
	if _inside(abs_offset_ms, miss_window()):
		return Judgement.Type.MISS
	return Judgement.Type.NONE


## Come judge() ma con il segno: in ritardo oltre late_limit_ms è sempre MISS
## (nel 4K classico un "50 in ritardo" non esiste: diventa MISS).
func judge_offset(offset_ms: float) -> Judgement.Type:
	if offset_ms > late_limit_ms:
		return Judgement.Type.MISS
	return judge(absf(offset_ms))


## True se la nota (scarto = tempo attuale - tempo nota) si può ancora colpire.
func can_still_hit(offset_ms: float) -> bool:
	return offset_ms <= late_limit_ms


func _inside(v: float, w: float) -> bool:
	return v <= w if inclusive else v < w


## Crea le finestre giuste per la mappa e le impostazioni.
static func create(b: BeatmapData, s: PlaySettings) -> HitWindows:
	if b.mode == BeatmapData.Mode.TAIKO:
		return TaikoHitWindows.make(b.overall_difficulty, s)
	return ManiaHitWindows.make(b.overall_difficulty, s)


## Interpolazione a tre punti usata da osu! per tutti i parametri di difficoltà:
## d=0 -> min, d=5 -> mid, d=10 -> max, lineare a tratti (fonte: IBeatmapDifficultyInfo.DifficultyRange).
static func difficulty_range(d: float, min_v: float, mid_v: float, max_v: float) -> float:
	if d > 5.0:
		return mid_v + (max_v - mid_v) * (d - 5.0) / 5.0
	if d < 5.0:
		return mid_v - (mid_v - min_v) * (5.0 - d) / 5.0
	return mid_v


## Bande storiche in millisecondi reali, anche se la chart è stata aggiornata.
static func bands_for(b: BeatmapData, result: PlayResult) -> Array[Dictionary]:
	var s := PlaySettings.new()
	s.mods = result.mods.duplicate()
	s.scoring_mode = result.scoring_mode
	if result.chart_od >= 0.0:
		var historical := BeatmapData.new()
		historical.mode = result.mode
		historical.overall_difficulty = result.chart_od
		b = historical
		s.custom_rate = result.rate / ModSystem.effective_rate(s)
	var w: HitWindows = HitWindows.create(b, s)
	# Le finestre sono espresse nel tempo della mappa.
	var r: float = ModSystem.effective_rate(s)
	var out: Array[Dictionary] = []
	for j in w.order:
		out.append({"judgement": j, "ms": w.window(j) / r})
	out.append({"judgement": Judgement.Type.MISS, "ms": w.miss_window() / r})
	return out
