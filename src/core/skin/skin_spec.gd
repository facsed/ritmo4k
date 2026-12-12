## Specifica completa di una skin legacy (skin.ini v1.0..2.7/latest): [General], [Colours],
## [Mania] per 4 tasti, regole del Tamburo e catalogo degli elementi grafici con i loro fallback.
## Logica pura: si costruisce dal testo di skin.ini e non tocca file né texture.
##
## Catena di ricerca di ogni elemento (vedi element_defs()):
##   1. nome scelto in skin.ini (es. NoteImage0: Note\Freccia), poi nome predefinito (mania-note1);
##   2. per gli elementi animabili prima i fotogrammi nome-0, nome-1, ... (ciascuno @2x se c'è),
##      fermandosi al primo indice che manca; se non c'è nome-0 si usa l'immagine singola
##      nome@2x / nome; per quelli non animabili si prova anche nome-0 come ultimo ripiego;
##   3. se l'elemento manca, le chiavi in fallback_keys (es. coda LN -> testa LN -> nota);
##   4. infine il disegno procedurale del gioco (nessun asset esterno).
## Fonti: ppy/osu osu.Game/Skinning/LegacySkinExtensions.cs (ricerca fotogrammi e frequenze),
## osu.Game.Rulesets.Mania/Skinning/Legacy/*, osu.Game.Rulesets.Taiko/Skinning/Legacy/*,
## osu-wiki wiki/Skinning/skin.ini e wiki/Skinning/osu!taiko.
class_name SkinSpec
extends RefCounted

const LATEST_VERSION := 2.7
## Versione usata se skin.ini c'è ma non dice "Version" (compatibilità con le skin vecchie).
const VERSION_WITHOUT_KEY := 1.0

## Frequenze predefinite delle animazioni (ms per fotogramma), dal codice di riferimento.
const FRAME_MS_60FPS := 1000.0 / 60.0
const FRAME_MS_JUDGEMENT := 1000.0 / 20.0
const FRAME_MS_HOLD_BODY := 30.0
## LightingN/L: almeno 1/60 s per fotogramma, tutta l'animazione in circa 170 ms.
const LIGHTING_TOTAL_MS := 170.0

var name: String = ""
var author: String = ""
## Testo della chiave Version così come scritto ("" se assente).
var version_text: String = ""
var version: float = LATEST_VERSION
var is_latest: bool = true
var has_ini: bool = false
## [General] AnimationFramerate: -1 = predefinito di ogni elemento.
var animation_framerate: int = -1
## [Colours]: nome chiave -> Color (solo i valori validi).
var colours: Dictionary = {}
## Combo1..Combo8 in ordine di indice.
var combo_colours: Array[Color] = []
var mania: ManiaSkinSpec = ManiaSkinSpec.new()
var taiko: TaikoSkinSpec = TaikoSkinSpec.new()
## Valori grezzi letti da SkinIni.parse.
var raw: Dictionary = {}
## [Fonts]: prefisso dei file delle cifre (es. "score" -> score-0.png ... score-9.png) e
## sovrapposizione tra cifre adiacenti in pixel SD (positiva = più strette).
var combo_prefix: String = "score"
var combo_overlap: float = 0.0
var score_prefix: String = "score"
var score_overlap: float = 0.0


## Specifica dal testo di skin.ini. has_ini = false se il file non esiste (allora vale "latest").
static func from_text(text: String, has_ini: bool = true) -> SkinSpec:
	return from_raw(SkinIni.parse(text) if has_ini else {}, has_ini)


## Specifica da un dizionario già letto con SkinIni.parse.
static func from_raw(p_raw: Dictionary, p_has_ini: bool = true) -> SkinSpec:
	var s := SkinSpec.new()
	s.raw = p_raw
	s.has_ini = p_has_ini
	var g: Dictionary = p_raw.get("General", {})
	s.name = SkinIni.value(g, "Name")
	s.author = SkinIni.value(g, "Author")
	s.version_text = SkinIni.value(g, "Version")
	s.version = parse_version(s.version_text, p_has_ini)
	s.is_latest = s.version_text.to_lower() == "latest" or (not p_has_ini)
	s.animation_framerate = SkinIni.parse_int(SkinIni.value(g, "AnimationFramerate"), -1)
	var c: Dictionary = p_raw.get("Colours", {})
	for k in c:
		var col: Color = SkinIni.parse_colour(str(c[k]), Color(0, 0, 0, 0))
		if str(c[k]).split(",", false).size() >= 3:
			s.colours[str(k)] = col
	for i in range(1, 9):
		var v: String = SkinIni.value(c, "Combo%d" % i)
		if v.split(",", false).size() >= 3:
			s.combo_colours.append(SkinIni.parse_colour(v, Color.WHITE))
	s.mania = ManiaSkinSpec.from_section(p_raw.get("Mania4", {}), s.version)
	s.taiko = TaikoSkinSpec.from_version(s.version)
	var fonts: Dictionary = p_raw.get("Fonts", {})
	var cp: String = SkinIni.value(fonts, "ComboPrefix").strip_edges().replace("\\", "/")
	var sp: String = SkinIni.value(fonts, "ScorePrefix").strip_edges().replace("\\", "/")
	if cp != "":
		s.combo_prefix = cp
	if sp != "":
		s.score_prefix = sp
	s.combo_overlap = SkinIni.value(fonts, "ComboOverlap").to_float()
	s.score_overlap = SkinIni.value(fonts, "ScoreOverlap").to_float()
	return s


## Version: "latest" = 2.7, numero = quel numero (limitato a 1.0..2.7), assente = 1.0 se skin.ini
## esiste, 2.7 se manca del tutto (regole di LegacySkinDecoder.cs e della wiki).
static func parse_version(text: String, has_ini: bool) -> float:
	var t: String = text.strip_edges().to_lower()
	if not has_ini or t == "latest":
		return LATEST_VERSION
	if t.is_valid_float():
		return clampf(t.to_float(), 1.0, LATEST_VERSION)
	return VERSION_WITHOUT_KEY


## Colore di [Colours] per nome, o default.
func colour(key: String, default: Color) -> Color:
	for k in colours:
		if str(k).to_lower() == key.to_lower():
			return colours[k]
	return default


# ------------------------------------------------------------------ catalogo elementi

## Tutti gli elementi che il gioco sa usare, con i nomi da cercare e le regole di animazione.
func element_defs() -> Array[SkinElementDef]:
	var out: Array[SkinElementDef] = []
	out.append_array(mania_element_defs())
	out.append_array(taiko_element_defs())
	out.append_array(digit_element_defs())
	out.append_array(health_element_defs())
	return out


## Barra della salute (scorebar-*), regole di LegacyHealthDisplay.cs: sfondo, riempimento (anche
## animato -0..n: senza AnimationFramerate l'intera sequenza dura 1 secondo), marcatore dello stile
## nuovo e icone ki dello stile classico.
func health_element_defs() -> Array[SkinElementDef]:
	var out: Array[SkinElementDef] = []
	var M := SkinElementDef.FrameMode
	out.append(SkinElementDef.make("scorebar_bg", "mania", ["scorebar-bg"]))
	var fill := SkinElementDef.make("scorebar_colour", "mania", ["scorebar-colour"], M.LOOP)
	fill.frame_total_ms = 1000.0
	fill.use_config_framerate = true
	fill.trim = false
	out.append(fill)
	for n in ["marker", "ki", "kidanger", "kidanger2"]:
		out.append(SkinElementDef.make("scorebar_" + n, "mania", ["scorebar-" + n]))
	return out


## Cifre bitmap della combo e del punteggio ([Fonts] ComboPrefix/ScorePrefix): combo_d0..9 e
## score_d0..9. L'HUD le usa solo se ci sono tutte e dieci (altrimenti GameTypography).
func digit_element_defs() -> Array[SkinElementDef]:
	var out: Array[SkinElementDef] = []
	for d in 10:
		out.append(SkinElementDef.make("combo_d%d" % d, "mania", ["%s-%d" % [combo_prefix, d]]))
		out.append(SkinElementDef.make("score_d%d" % d, "mania", ["%s-%d" % [score_prefix, d]]))
	return out


func mania_element_defs() -> Array[SkinElementDef]:
	var out: Array[SkinElementDef] = []
	var M := SkinElementDef.FrameMode
	for c in ManiaSkinSpec.KEYS:
		var idx: String = ManiaSkinSpec.default_index(c)
		# Note e teste/code: animabili in loop a 60 fps (le note non seguono AnimationFramerate).
		var note := SkinElementDef.make("note%d" % c, "mania", [mania.image("NoteImage%d" % c), "mania-note" + idx], M.LOOP)
		note.frame_ms = FRAME_MS_60FPS
		out.append(note)
		var head := SkinElementDef.make("noteH%d" % c, "mania", [mania.image("NoteImage%dH" % c), "mania-note%sH" % idx], M.LOOP)
		head.frame_ms = FRAME_MS_60FPS
		head.fallback_keys = PackedStringArray(["note%d" % c])
		out.append(head)
		# Corpo LN: gira (30 ms per fotogramma) solo mentre la nota è tenuta; mai rifilato perché
		# viene ripetuto a piastrelle; immagini altissime ("Percy") tagliate all'importazione.
		var body := SkinElementDef.make("noteL%d" % c, "mania", [mania.image("NoteImage%dL" % c), "mania-note%sL" % idx], M.HOLD_LOOP)
		body.frame_ms = FRAME_MS_HOLD_BODY
		body.percy = true
		body.trim = false
		out.append(body)
		var tail := SkinElementDef.make("noteT%d" % c, "mania", [mania.image("NoteImage%dT" % c), "mania-note%sT" % idx], M.LOOP)
		tail.frame_ms = FRAME_MS_60FPS
		tail.percy = true
		tail.fallback_keys = PackedStringArray(["noteH%d" % c, "note%d" % c])
		out.append(tail)
		out.append(SkinElementDef.make("key%d" % c, "mania", [mania.image("KeyImage%d" % c), "mania-key" + idx]))
		out.append(SkinElementDef.make("keyD%d" % c, "mania", [mania.image("KeyImage%dD" % c), "mania-key%sD" % idx]))
	out.append(SkinElementDef.make("stage_left", "mania", [mania.image("StageLeft"), "mania-stage-left"]))
	out.append(SkinElementDef.make("stage_right", "mania", [mania.image("StageRight"), "mania-stage-right"]))
	var bottom := SkinElementDef.make("stage_bottom", "mania", [mania.image("StageBottom"), "mania-stage-bottom"], M.LOOP)
	bottom.frame_ms = FRAME_MS_60FPS
	out.append(bottom)
	var hint := SkinElementDef.make("stage_hint", "mania", [mania.image("StageHint"), "mania-stage-hint"])
	hint.explicit_only = mania.is_explicit("stage_hint")
	out.append(hint)
	# StageLight usa LightFramePerSecond (è l'unico elemento a cui si applica).
	var light := SkinElementDef.make("stage_light", "mania", [mania.image("StageLight"), "mania-stage-light"], M.LOOP)
	light.frame_ms = 1000.0 / float(maxi(1, mania.light_frame_per_second))
	light.explicit_only = mania.is_explicit("stage_light")
	out.append(light)
	var ln := SkinElementDef.make("lighting_n", "mania", [mania.image("LightingN"), "lightingN"], M.ONCE)
	ln.frame_ms = FRAME_MS_60FPS
	ln.frame_total_ms = LIGHTING_TOTAL_MS
	ln.explicit_only = mania.is_explicit("lighting_n")
	out.append(ln)
	var ll := SkinElementDef.make("lighting_l", "mania", [mania.image("LightingL"), "lightingL"], M.LOOP)
	ll.frame_ms = FRAME_MS_60FPS
	ll.frame_total_ms = LIGHTING_TOTAL_MS
	ll.explicit_only = mania.is_explicit("lighting_l")
	out.append(ll)
	for h in ["0", "50", "100", "200", "300", "300g"]:
		# Giudizi: una volta sola, 20 fps (o AnimationFramerate se la skin lo imposta).
		var hit := SkinElementDef.make("hit" + h, "mania", [mania.image("Hit" + h), "mania-hit" + h], M.ONCE)
		hit.frame_ms = FRAME_MS_JUDGEMENT
		hit.explicit_only = mania.is_explicit("hit" + h)
		hit.use_config_framerate = true
		out.append(hit)
	return out


func taiko_element_defs() -> Array[SkinElementDef]:
	var out: Array[SkinElementDef] = []
	var M := SkinElementDef.FrameMode
	for pair in [
		["taiko_bar_left", "taiko-bar-left"], ["taiko_bar_right", "taiko-bar-right"],
		["taiko_bar_right_glow", "taiko-bar-right-glow"], ["taiko_drum_inner", "taiko-drum-inner"],
		["taiko_drum_outer", "taiko-drum-outer"], ["taiko_barline", "taiko-barline"],
		["taiko_roll_middle", "taiko-roll-middle"], ["taiko_roll_end", "taiko-roll-end"],
		["slider_score_point", "sliderscorepoint"], ["taiko_glow", "taiko-glow"],
		["taiko_slider", "taiko-slider"], ["taiko_slider_fail", "taiko-slider-fail"],
		["spinner_warning", "spinner-warning"], ["spinner_circle", "spinner-circle"],
		["spinner_approachcircle", "spinner-approachcircle"], ["approachcircle", "approachcircle"],
	]:
		var d := SkinElementDef.make(pair[0], "taiko", [pair[1]])
		# taiko-roll-middle è largo 1-2 px e viene stirato: niente rifilatura orizzontale
		if pair[0] == "taiko_roll_middle" or pair[0] == "taiko_bar_right" or pair[0] == "taiko_bar_right_glow":
			d.trim = false
		out.append(d)
	# Cerchi: base tintata (nessuna animazione), overlay a 2 fotogrammi comandati dal ritmo.
	var circle := SkinElementDef.make("taiko_hitcircle", "taiko", ["taikohitcircle"])
	circle.max_logical = TaikoSkinSpec.CIRCLE_MAX
	out.append(circle)
	var overlay := SkinElementDef.make("taiko_hitcircle_overlay", "taiko", ["taikohitcircleoverlay"], M.BEAT)
	overlay.max_logical = TaikoSkinSpec.CIRCLE_MAX
	out.append(overlay)
	var big := SkinElementDef.make("taiko_bigcircle", "taiko", ["taikobigcircle"])
	big.max_logical = TaikoSkinSpec.CIRCLE_MAX
	big.fallback_keys = PackedStringArray(["taiko_hitcircle"])
	out.append(big)
	var big_overlay := SkinElementDef.make("taiko_bigcircle_overlay", "taiko", ["taikobigcircleoverlay"], M.BEAT)
	big_overlay.max_logical = TaikoSkinSpec.CIRCLE_MAX
	big_overlay.fallback_keys = PackedStringArray(["taiko_hitcircle_overlay"])
	out.append(big_overlay)
	# Esplosioni dei colpi: una volta sola; AnimationFramerate se impostato, altrimenti 60 fps.
	# Le versioni "k" (colpo forte) senza immagine propria ripiegano su quella normale.
	for h in ["0", "100", "300", "100k", "300k"]:
		var hit := SkinElementDef.make("taiko_hit" + h, "taiko", ["taiko-hit" + h], M.ONCE)
		hit.frame_ms = FRAME_MS_60FPS
		hit.use_config_framerate = true
		if h.ends_with("k"):
			hit.fallback_keys = PackedStringArray(["taiko_hit" + h.trim_suffix("k")])
		out.append(hit)
	# taiko-hit300g: si usa solo il fotogramma 0 (schermata risultati).
	var g := SkinElementDef.make("taiko_hit300g", "taiko", ["taiko-hit300g"])
	out.append(g)
	out.append(SkinElementDef.make("taiko_flower_group", "taiko", ["taiko-flower-group"], M.VARIANTS))
	# Mascotte: fotogrammi senza separatore (pippidonidle0, pippidonidle1, ...) a tempo di musica.
	for p in ["idle", "kiai", "fail", "clear"]:
		var pip := SkinElementDef.make("pippidon_" + p, "taiko", ["pippidon" + p], M.BEAT)
		pip.separator = ""
		if p == "clear":
			pip.max_frames = 7
			pip.sequence = PackedInt32Array(TaikoSkinSpec.PIPPIDON_CLEAR_ORDER)
		out.append(pip)
	return out
