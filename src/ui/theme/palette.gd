## Token di colore e misure del design system "Cyber-Tactile Arcade Minimalist" (docs/SPEC.md).
## Proprietario: Orchestrator (condiviso da gameplay e UI). Il Theme completo lo costruisce Agent C.
class_name Palette
extends RefCounted

const BG_CANVAS := Color("#0B0E14")
const SURFACE_CARD := Color("#141923")
const SURFACE_ELEVATED := Color("#1C2333")
const BORDER := Color("#252E42")
const ACCENT_MANIA := Color("#00D4FF")
const ACCENT_RED := Color("#FF4757")
const ACCENT_BLUE := Color("#2E86DE")
const ACCENT_GOLD := Color("#FFC312")
const TEXT_PRIMARY := Color("#F1F5F9")
const TEXT_MUTED := Color("#94A3B8")

const CORNER_RADIUS := 12
const BORDER_WIDTH := 1

## Colori dei giudizi (HUD, barra degli errori, grafici dei risultati).
static func judgement_color(j: Judgement.Type) -> Color:
	match j:
		Judgement.Type.PERFECT: return ACCENT_GOLD
		Judgement.Type.GREAT: return ACCENT_MANIA
		Judgement.Type.GOOD: return Color("#4ADE80")
		Judgement.Type.OK: return Color("#60A5FA")
		Judgement.Type.MEH: return TEXT_MUTED
		Judgement.Type.MISS: return ACCENT_RED
	return TEXT_MUTED

# Menu, pausa e pannelli: seguono il tema scelto nella home (HubTheme.activate). Non sono costanti:
# chi li mette in uno stile condiviso deve ricostruirlo al cambio di tema.
static var NIGHT := Color("#0D1023")      ## fondo
static var OCEAN := Color("#242740")      ## pulsanti; testo sopra il colore pieno
static var IVORY := Color("#E9E3FF")      ## titoli e azione principale
static var LAVENDER := Color("#D6B2FA")   ## accento: selezione, valori, focus
static var MOONLIGHT := Color("#FCF8FF")  ## testo
static var MIST := Color("#C6C9E9")       ## testo secondario, bordi, linee
static var MUTED := Color("#9BA3C0")      ## testo spento
## Superfici opache degli stessi menu (pannelli laterali, popup, avvisi).
static var VEIL_CARD := Color("#171A30")
static var VEIL_RAISED := Color("#20233D")
static var VEIL_LINE := Color("#46486A")
## Tonalità (0–1) verso cui `tint` porta le sfumature blu notte; negativa = lascia com'è.
static var HUE: float = -1.0
## Cresce a ogni cambio di tema: gli stili costruiti con un numero diverso vanno rifatti.
static var revision: int = 0


## Sfumatura intermedia dei menu, scritta nella versione blu notte e portata sul tema in uso.
static func tint(hex: String) -> Color:
	var c := Color(hex)
	return c if HUE < 0.0 else Color.from_hsv(HUE, c.s * 0.85, c.v * 0.88, c.a)
