## Token di colore e misure del design system "Cyber-Tactile Arcade Minimalist" (docs/SPEC.md).
## Proprietario: Orchestrator (condiviso da gameplay e UI). Il Theme completo lo costruisce Agent C.
class_name Palette
extends RefCounted

const BG_CANVAS := Color("#0B0E14")
const SURFACE_CARD := Color("#141923")
const SURFACE_ELEVATED := Color("#1C2333")
const BORDER := Color("#252E42")
const ACCENT_MANIA := Color("#00D4FF")
const ACCENT_DON := Color("#FF4757")
const ACCENT_KAT := Color("#2E86DE")
const ACCENT_GOLD := Color("#FFC312")
const TEXT_PRIMARY := Color("#F1F5F9")
const TEXT_MUTED := Color("#94A3B8")

const CORNER_RADIUS := 12
const BORDER_WIDTH := 1

## Fondo del playfield su cui sono verificati i contrasti dei giudizi (WCAG 2.1).
const PLAYFIELD_DARK := Color("#0F131C")

## Palette dei giudizi v0.6 (piano 3.4), originale. Convenzione dei giochi ritmici verticali:
## giudizio massimo azzurro-bianco, secondo giudizio oro. Ogni colore ha contrasto ≥ 4,5:1 su
## #0F131C e le coppie restano distinguibili anche con protanopia, deuteranopia e tritanopia
## (tinta E luminosità diverse: per questo BUONO è un blu profondo e SCARSO un orchidea chiaro).
const JUDGE_MAX := Color("#D6F4FF")       ## MAX (16,1:1)
const JUDGE_PERFETTO := Color("#FFD447")  ## 300 (13,1:1)
const JUDGE_OTTIMO := Color("#2FD68C")    ## 200 (9,8:1)
const JUDGE_BUONO := Color("#3B7CFF")     ## 100 (4,9:1: nei riepiloghi su chip scuri o in grassetto)
const JUDGE_SCARSO := Color("#F08CE8")    ## 50 (8,5:1)
const JUDGE_MANCATO := Color("#F04452")   ## MISS (5,0:1)
## Alone freddo del MAX: lo distingue anche con la coda dell'occhio.
const JUDGE_MAX_GLOW := Color("#8FE3FF")


## Colori dei giudizi del 4K (HUD, barra degli errori, grafici dei risultati). Unica fonte:
## nessuno deve scrivere a mano il colore di un giudizio.
static func judgement_color(j: Judgement.Type) -> Color:
	match j:
		Judgement.Type.PERFECT: return JUDGE_MAX
		Judgement.Type.GREAT: return JUDGE_PERFETTO
		Judgement.Type.GOOD: return JUDGE_OTTIMO
		Judgement.Type.OK: return JUDGE_BUONO
		Judgement.Type.MEH: return JUDGE_SCARSO
		Judgement.Type.MISS: return JUDGE_MANCATO
	return TEXT_MUTED


## Colore del Tamburo: tre livelli attivi (OTTIMO = GREAT, BUONO = OK, MANCATO = MISS).
static func judgement_color_taiko(j: Judgement.Type) -> Color:
	match j:
		Judgement.Type.PERFECT, Judgement.Type.GREAT: return JUDGE_PERFETTO
		Judgement.Type.GOOD, Judgement.Type.OK: return JUDGE_OTTIMO
		Judgement.Type.MISS: return JUDGE_MANCATO
	return judgement_color(j)


## Alone dietro al giudizio: freddo per il MAX, altrimenti il colore stesso più tenue.
static func judgement_glow_color(j: Judgement.Type) -> Color:
	if j == Judgement.Type.PERFECT:
		return JUDGE_MAX_GLOW
	return Color(judgement_color(j), 0.6)
