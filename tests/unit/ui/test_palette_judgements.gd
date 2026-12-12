## Regressione v0.6 (piano 3.4): colori dei giudizi. MAX azzurro-bianco, 300 oro, contrasto
## WCAG ≥ 4,5:1 sul playfield scuro, nessun colore ripetuto, Tamburo a tre livelli.
extends TestCase

const SIX: Array[Judgement.Type] = [Judgement.Type.PERFECT, Judgement.Type.GREAT, Judgement.Type.GOOD,
		Judgement.Type.OK, Judgement.Type.MEH, Judgement.Type.MISS]


static func _lin(c: float) -> float:
	return c / 12.92 if c <= 0.04045 else pow((c + 0.055) / 1.055, 2.4)


static func luminance(c: Color) -> float:
	return 0.2126 * _lin(c.r) + 0.7152 * _lin(c.g) + 0.0722 * _lin(c.b)


static func contrast(a: Color, b: Color) -> float:
	var la: float = luminance(a)
	var lb: float = luminance(b)
	return (maxf(la, lb) + 0.05) / (minf(la, lb) + 0.05)


func test_max_azzurro_e_perfetto_oro() -> void:
	var mx: Color = Palette.judgement_color(Judgement.Type.PERFECT)
	var p: Color = Palette.judgement_color(Judgement.Type.GREAT)
	assert_eq(mx.to_html(false), "d6f4ff", "MAX #D6F4FF")
	assert_eq(p.to_html(false), "ffd447", "Perfetto #FFD447")
	assert_true(mx.b > mx.r, "MAX: blu sopra il rosso")
	assert_true(luminance(mx) > luminance(p), "MAX più luminoso del 300")
	assert_true(p.r > p.b and p.g > p.b, "300: rosso e verde dominanti sul blu")


func test_contrasto_wcag_e_colori_unici() -> void:
	var seen: Dictionary = {}
	for j in SIX:
		var c: Color = Palette.judgement_color(j)
		var cr: float = contrast(c, Palette.PLAYFIELD_DARK)
		assert_true(cr >= 4.5, "%s: contrasto %.2f:1 su #0F131C" % [Judgement.label(j), cr])
		assert_false(seen.has(c.to_html()), "colore duplicato per %s" % Judgement.label(j))
		seen[c.to_html()] = true


func test_tamburo_tre_livelli() -> void:
	assert_eq(Palette.judgement_color_taiko(Judgement.Type.GREAT), Palette.JUDGE_PERFETTO)
	assert_eq(Palette.judgement_color_taiko(Judgement.Type.OK), Palette.JUDGE_OTTIMO)
	assert_eq(Palette.judgement_color_taiko(Judgement.Type.MISS), Palette.JUDGE_MANCATO)
	assert_true(Palette.judgement_glow_color(Judgement.Type.PERFECT).b > 0.9, "alone freddo del MAX")
