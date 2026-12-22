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
		Judgement.Type.PERFECT: return Color.WHITE
		Judgement.Type.GREAT: return ACCENT_GOLD
		Judgement.Type.GOOD: return Color("#4ADE80")
		Judgement.Type.OK: return Color("#60A5FA")
		Judgement.Type.MEH: return TEXT_MUTED
		Judgement.Type.MISS: return ACCENT_RED
	return TEXT_MUTED

# Menu, pausa e pannelli (tema «Eclissi Cremisi»; le tinte della home stanno in HubTheme).
const NIGHT := Color("#14090B")      ## fondo
const OCEAN := Color("#3A2327")      ## pulsanti; testo sopra il colore pieno
const IVORY := Color("#F7DED8")      ## titoli e azione principale
const LAVENDER := Color("#FFA79B")   ## accento: selezione, valori, focus
const MOONLIGHT := Color("#FFF8F6")  ## testo
const MIST := Color("#E0C6C3")       ## testo secondario, bordi, linee
const MUTED := Color("#BC9F9D")      ## testo spento
## Superfici opache degli stessi menu (pannelli laterali, popup, avvisi).
const VEIL_CARD := Color("#221215")
const VEIL_RAISED := Color("#301B1F")
const VEIL_LINE := Color("#6B484B")
## Tonalità (0–1) verso cui `tint` porta le sfumature.
const HUE := 0.985


## Sfumatura intermedia dei menu, scritta in blu notte e portata sulla tonalità del tema.
static func tint(hex: String) -> Color:
	var c := Color(hex)
	return Color.from_hsv(HUE, c.s * 0.85, c.v * 0.88, c.a)
