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

# Resonance · menu, pausa e pannelli
const NIGHT := Color("#0D1023")
const OCEAN := Color("#242740")
const IVORY := Color("#FFE5B6")
const LAVENDER := Color("#D6B2FA")
const MOONLIGHT := Color("#FCF8FF")
const MIST := Color("#C6C9E9")
## Superfici opache degli stessi menu (pannelli laterali, popup, avvisi): blu notte virato al viola.
const VEIL_CARD := Color("#171A30")
const VEIL_RAISED := Color("#20233D")
const VEIL_LINE := Color("#46486A")
