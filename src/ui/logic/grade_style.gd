## Aspetto del grado nei Risultati e nei punteggi migliori (logica pura, testata).
class_name GradeStyle
extends RefCounted

## Mod che "nascondono" le note: con queste SS e S diventano la variante argento.
const SILVER_MODS: Array[int] = [ModId.Id.HIDDEN, ModId.Id.FADE_IN, ModId.Id.FLASHLIGHT]
const SILVER := Color("#D8DEE9")


static func is_silver(grade: String, mods: Array[int]) -> bool:
	if grade != "SS" and grade != "S":
		return false
	for m in mods:
		if m in SILVER_MODS:
			return true
	return false


static func color(grade: String, mods: Array[int]) -> Color:
	if is_silver(grade, mods):
		return SILVER
	match grade:
		"SS": return Palette.ACCENT_GOLD
		"S": return Palette.ACCENT_GOLD.lerp(Palette.TEXT_PRIMARY, 0.25)
		"A": return Color("#4ADE80")
		"B": return Palette.ACCENT_BLUE
		"C": return Color("#A78BFA")
	return Palette.ACCENT_RED


## Sigle delle mod attive separate da spazi, con i nomi italiani di ModSystem (es. "VE NA").
static func mods_text(mods: Array[int]) -> String:
	var parts: PackedStringArray = []
	for m in mods:
		var d: Dictionary = ModSystem.definition(m)
		if not d.is_empty():
			parts.append(String(d["acronym"]))
	return " ".join(parts)
