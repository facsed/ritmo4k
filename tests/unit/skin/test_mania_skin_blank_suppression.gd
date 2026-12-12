## Regressione v0.6 (piano 3.1): "quadrati illuminati" al colpo con le skin che scrivono
## StageLight/StageHint/LightingN/LightingL/Hit300g: _blank (o un nome di file che non esiste).
## Prima il resolver ripiegava sul nome predefinito (lightingN.png, mania-stage-light.png presenti
## nella cartella) e, senza immagine, il playfield disegnava una luce procedurale.
extends TestCase

const INI := """[General]
Name: prova blank
Version: 2.5

[Mania]
Keys: 4
StageHint: _blank
StageLight: _blank
LightingN: _blank
LightingL: _blank
Hit300g: _blank
"""

const KEYS: Array[String] = ["stage_light", "stage_hint", "lighting_n", "lighting_l", "hit300g"]


## Cartella "virtuale" con i file predefiniti che lo skinner voleva nascondere (niente _blank.png).
func _index() -> Dictionary:
	return {
		"skin.ini": "res://skin.ini",
		"lightingn.png": "res://lightingN.png",
		"lightingl.png": "res://lightingL.png",
		"mania-stage-light.png": "res://mania-stage-light.png",
		"mania-stage-hint.png": "res://mania-stage-hint.png",
		"mania-hit300g.png": "res://mania-hit300g.png",
		"mania-hit300.png": "res://mania-hit300.png",
	}


func _defs(spec: SkinSpec) -> Dictionary:
	var out: Dictionary = {}
	for d in spec.element_defs():
		out[d.key] = d
	return out


func test_blank_sopprime_i_cinque_elementi() -> void:
	var spec: SkinSpec = SkinSpec.from_text(INI)
	var defs: Dictionary = _defs(spec)
	for k in KEYS:
		var r: Dictionary = SkinResolver.resolve(defs[k], _index())
		assert_true(r.is_empty(), "%s: nessun ripiego sul nome predefinito" % k)
		assert_eq(spec.mania.asset_state(k, not r.is_empty()), ManiaSkinSpec.SkinAssetState.SUPPRESSED, k)
	# un elemento non opzionale continua a usare il nome predefinito
	assert_false(SkinResolver.resolve(defs["hit300"], _index()).is_empty(), "hit300 predefinito")


func test_senza_chiave_si_usa_il_predefinito() -> void:
	var spec: SkinSpec = SkinSpec.from_text("[General]\nVersion: 2.5\n\n[Mania]\nKeys: 4\n")
	var defs: Dictionary = _defs(spec)
	for k in KEYS:
		var r: Dictionary = SkinResolver.resolve(defs[k], _index())
		assert_false(r.is_empty(), "%s: chiave assente → nome predefinito" % k)
		assert_eq(spec.mania.asset_state(k, true), ManiaSkinSpec.SkinAssetState.PRESENT, k)
	assert_eq(spec.mania.asset_state("lighting_n", false), ManiaSkinSpec.SkinAssetState.ABSENT, "né chiave né file")


func test_chiave_esplicita_con_file_vero() -> void:
	var spec: SkinSpec = SkinSpec.from_text("[General]\nVersion: 2.5\n\n[Mania]\nKeys: 4\nLightingN: fx\\Luce\n")
	var idx: Dictionary = _index()
	idx["fx/luce.png"] = "res://fx/luce.png"
	var r: Dictionary = SkinResolver.resolve(_defs(spec)["lighting_n"], idx)
	assert_eq(str(r.get("name", "")), "fx/luce", "separatore \\ normalizzato, file della chiave")


func test_layout_senza_luci_procedurali() -> void:
	var spec: SkinSpec = SkinSpec.from_text(INI)
	# skin compilata senza le immagini soppresse, con i tasti (contorno illuminato di KeyImage#D)
	var sizes: Dictionary = {}
	for c in 4:
		sizes["key%d" % c] = Vector2(60, 120)
		sizes["keyD%d" % c] = Vector2(60, 120)
	var L: ManiaLayout = ManiaLayout.compute(spec, Vector2(1280, 720), sizes)
	var pressed_keys: int = 0
	for it in L.items:
		assert_false(it.id == "stage_light", "nessuna luce di colonna")
		assert_false(it.id == "lighting_n" or it.id == "lighting_l", "nessun lampo")
		if it.id == "judgement" and it.source_key == "hit300g":
			assert_true(it.suppressed, "MAX soppresso: né sprite né testo")
		if it.id == "judgement" and it.source_key == "hit300":
			assert_false(it.suppressed, "300 senza immagine: resta il testo")
		if it.key.begins_with("keyD"):
			pressed_keys += 1
	assert_eq(pressed_keys, 4, "il contorno del tasto premuto resta")
