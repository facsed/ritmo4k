## Valori di una sezione [Mania] di skin.ini per Keys: 4, con i default ufficiali.
## Tutte le misure sono nello SPAZIO DI RIFERIMENTO alto 480 unità (la "y" di skin.ini).
##
## Fonti dei default (verificati il 2026-12-11, riscritti con parole nostre):
## - ppy/osu, osu.Game/Skinning/LegacyManiaSkinConfiguration.cs: ColumnStart 136, ColumnRight 19,
##   ColumnWidth 30, ColumnLineWidth 2, HitPosition 402, LightPosition 413, ComboPosition 111,
##   ScorePosition 300 (NON 325 come indicava il rapporto di ricerca), BarlineHeight 1.2,
##   JudgementLine 1, KeysUnderNotes 0, LightFramePerSecond 60, StageSeparation 40;
## - ppy/osu, osu.Game/Skinning/LegacyManiaSkinDecoder.cs: HitPosition limitata a 240..480,
##   LightFramePerSecond <= 0 diventa 24, liste con valori non numerici lette come 0;
## - ppy/osu, osu.Game/Skinning/LegacySkin.cs: NoteBodyStyle predefinito = stretch se Version < 2.5,
##   altrimenti ripetizione ancorata in basso; WidthForNoteHeightScale non impostato = larghezza
##   della colonna più stretta; LightingNWidth/LightingLWidth ignorati se Version < 2.5;
## - osu-wiki, wiki/Skinning/skin.ini/en.md: colori predefiniti (Colour# 0,0,0,255;
##   ColourLight# 55,255,255; ColourColumnLine/ColourBarline bianco; ColourJudgementLine bianco;
##   ColourKeyWarning nero; ColourHold 255,191,51,255; ColourBreak 255,0,0), KeyFlipWhenUpsideDown
##   e NoteFlipWhenUpsideDown predefiniti a 1, SpecialStyle 0, ComboBurstStyle 1, SeparateScore 1.
##
## NoteBodyStyle: usiamo i valori della wiki (0 = stirato, 1 = ripetuto dall'alto/coda,
## 2 = ripetuto dal basso/testa). Il codice di riferimento usa internamente un'altra numerazione
## (2 = ripeti in alto, 3 = ripeti in basso, 4 = entrambi): i valori 3 e 4, che alcune skin
## contengono, sono convertiti in 2 e 1.
class_name ManiaSkinSpec
extends RefCounted

const KEYS := 4

## Stili del corpo delle note lunghe (valori di skin.ini secondo la wiki).
enum BodyStyle { STRETCH = 0, REPEAT_TOP = 1, REPEAT_BOTTOM = 2 }

var keys: int = KEYS
## Bordo sinistro della colonna 0 (unità 480). Usato solo se il playfield non è centrato.
var column_start: float = 136.0
## Limite destro entro cui si possono disegnare le colonne (solo informativo).
var column_right: float = 19.0
var column_width: PackedFloat32Array = PackedFloat32Array([30, 30, 30, 30])
## Spazio TRA le colonne: KEYS - 1 valori.
var column_spacing: PackedFloat32Array = PackedFloat32Array([0, 0, 0])
## Spessore delle KEYS + 1 linee verticali (a sinistra di ogni colonna e a destra dell'ultima).
var column_line_width: PackedFloat32Array = PackedFloat32Array([2, 2, 2, 2, 2])
var barline_height: float = 1.2
## Larghezza dell'effetto LightingN/L per colonna; 0 = larghezza della colonna.
var lighting_n_width: PackedFloat32Array = PackedFloat32Array([0, 0, 0, 0])
var lighting_l_width: PackedFloat32Array = PackedFloat32Array([0, 0, 0, 0])
## Larghezza usata per calcolare l'ALTEZZA delle note; 0 = non impostata (colonna più stretta).
var width_for_note_height_scale: float = 0.0
## Quota della linea di giudizio, dall'alto (240..480).
var hit_position: float = 402.0
## Quota del bordo inferiore di StageLight, dall'alto.
var light_position: float = 413.0
## Quota del centro dei giudizi (mania-hit*), dall'alto.
var score_position: float = 300.0
## Quota del contatore combo, dall'alto.
var combo_position: float = 111.0
var light_frame_per_second: int = 60
var keys_under_notes: bool = false
var upside_down: bool = false
var judgement_line: bool = true
var special_style: int = 0
var split_stages: bool = false
var stage_separation: float = 40.0
var separate_score: bool = true
var combo_burst_style: int = 1

## Ribaltamento degli elementi quando lo stage è capovolto (UpsideDown).
var key_flip_when_upside_down: bool = true
var key_flip_column: Array[bool] = [true, true, true, true]
var key_flip_column_down: Array[bool] = [true, true, true, true]
var note_flip_when_upside_down: bool = true
var note_flip_column: Array[bool] = [true, true, true, true]
var note_flip_head: Array[bool] = [true, true, true, true]
var note_flip_body: Array[bool] = [true, true, true, true]
var note_flip_tail: Array[bool] = [true, true, true, true]

## Stile del corpo LN per tutte le colonne (vedi BodyStyle) e override per colonna (-1 = globale).
var note_body_style: int = BodyStyle.REPEAT_BOTTOM
var column_note_body_style: PackedInt32Array = PackedInt32Array([-1, -1, -1, -1])

var colour_column: Array[Color] = [Color.BLACK, Color.BLACK, Color.BLACK, Color.BLACK]
var colour_light: Array[Color] = [Color8(55, 255, 255), Color8(55, 255, 255), Color8(55, 255, 255), Color8(55, 255, 255)]
var colour_column_line: Color = Color.WHITE
var colour_barline: Color = Color.WHITE
var colour_judgement_line: Color = Color.WHITE
var colour_key_warning: Color = Color.BLACK
var colour_hold: Color = Color8(255, 191, 51, 255)
var colour_break: Color = Color8(255, 0, 0)

## Nomi immagine personalizzati letti da skin.ini (es. "NoteImage0" -> "Note\Freccia").
var images: Dictionary = {}
## La sezione [Mania] Keys: 4 era presente nel file?
var present: bool = false


## Costruisce i valori da una sezione già letta con SkinIni.parse (può essere vuota) e dalla
## versione della skin (decide alcuni default).
static func from_section(m: Dictionary, version: float) -> ManiaSkinSpec:
	var s := ManiaSkinSpec.new()
	s.present = not m.is_empty()
	# Prima di 2.5 il corpo LN è sempre stirato se la skin non dice altro.
	s.note_body_style = BodyStyle.STRETCH if version < 2.5 else BodyStyle.REPEAT_BOTTOM
	if m.is_empty():
		return s
	s.column_start = SkinIni.parse_float(SkinIni.value(m, "ColumnStart"), s.column_start)
	s.column_right = SkinIni.parse_float(SkinIni.value(m, "ColumnRight"), s.column_right)
	s.column_width = SkinIni.parse_float_list(SkinIni.value(m, "ColumnWidth"), s.column_width, KEYS)
	s.column_spacing = SkinIni.parse_float_list(SkinIni.value(m, "ColumnSpacing"), s.column_spacing, KEYS - 1)
	s.column_line_width = SkinIni.parse_float_list(SkinIni.value(m, "ColumnLineWidth"), s.column_line_width, KEYS + 1)
	s.barline_height = SkinIni.parse_float(SkinIni.value(m, "BarlineHeight"), s.barline_height)
	if version >= 2.5:
		s.lighting_n_width = SkinIni.parse_float_list(SkinIni.value(m, "LightingNWidth"), s.lighting_n_width, KEYS)
		s.lighting_l_width = SkinIni.parse_float_list(SkinIni.value(m, "LightingLWidth"), s.lighting_l_width, KEYS)
	s.width_for_note_height_scale = maxf(0.0, SkinIni.parse_float(SkinIni.value(m, "WidthForNoteHeightScale"), 0.0))
	s.hit_position = clampf(SkinIni.parse_float(SkinIni.value(m, "HitPosition"), s.hit_position), 240.0, 480.0)
	s.light_position = SkinIni.parse_float(SkinIni.value(m, "LightPosition"), s.light_position)
	s.score_position = SkinIni.parse_float(SkinIni.value(m, "ScorePosition"), s.score_position)
	s.combo_position = SkinIni.parse_float(SkinIni.value(m, "ComboPosition"), s.combo_position)
	var lfps: int = SkinIni.parse_int(SkinIni.value(m, "LightFramePerSecond"), s.light_frame_per_second)
	s.light_frame_per_second = lfps if lfps > 0 else 24
	s.keys_under_notes = SkinIni.parse_flag(SkinIni.value(m, "KeysUnderNotes"), s.keys_under_notes)
	s.upside_down = SkinIni.parse_flag(SkinIni.value(m, "UpsideDown"), s.upside_down)
	s.judgement_line = SkinIni.parse_flag(SkinIni.value(m, "JudgementLine"), s.judgement_line)
	s.special_style = clampi(SkinIni.parse_int(SkinIni.value(m, "SpecialStyle"), 0), 0, 2)
	s.split_stages = SkinIni.parse_flag(SkinIni.value(m, "SplitStages"), s.split_stages)
	s.stage_separation = SkinIni.parse_float(SkinIni.value(m, "StageSeparation"), s.stage_separation)
	s.separate_score = SkinIni.parse_flag(SkinIni.value(m, "SeparateScore"), s.separate_score)
	s.combo_burst_style = clampi(SkinIni.parse_int(SkinIni.value(m, "ComboBurstStyle"), 1), 0, 2)

	# Ribaltamenti: le chiavi per colonna ereditano dalla chiave globale, quelle di stato
	# (#D, #H, #L, #T) ereditano dalla chiave della colonna. Richiedono Version >= 2.5.
	if version >= 2.5:
		s.key_flip_when_upside_down = SkinIni.parse_flag(SkinIni.value(m, "KeyFlipWhenUpsideDown"), true)
		s.note_flip_when_upside_down = SkinIni.parse_flag(SkinIni.value(m, "NoteFlipWhenUpsideDown"), true)
	for c in KEYS:
		var kf: bool = SkinIni.parse_flag(SkinIni.value(m, "KeyFlipWhenUpsideDown%d" % c), s.key_flip_when_upside_down)
		s.key_flip_column[c] = kf
		s.key_flip_column_down[c] = SkinIni.parse_flag(SkinIni.value(m, "KeyFlipWhenUpsideDown%dD" % c), kf)
		var nf: bool = SkinIni.parse_flag(SkinIni.value(m, "NoteFlipWhenUpsideDown%d" % c), s.note_flip_when_upside_down)
		s.note_flip_column[c] = nf
		s.note_flip_head[c] = SkinIni.parse_flag(SkinIni.value(m, "NoteFlipWhenUpsideDown%dH" % c), nf)
		s.note_flip_body[c] = SkinIni.parse_flag(SkinIni.value(m, "NoteFlipWhenUpsideDown%dL" % c), nf)
		s.note_flip_tail[c] = SkinIni.parse_flag(SkinIni.value(m, "NoteFlipWhenUpsideDown%dT" % c), nf)
		if version < 2.5:
			# prima della 2.5 queste chiavi non esistevano: niente ribaltamento
			s.key_flip_column[c] = false
			s.key_flip_column_down[c] = false
			s.note_flip_column[c] = false
			s.note_flip_head[c] = false
			s.note_flip_body[c] = false
			s.note_flip_tail[c] = false

	if SkinIni.has(m, "NoteBodyStyle"):
		s.note_body_style = normalize_body_style(SkinIni.parse_int(SkinIni.value(m, "NoteBodyStyle"), s.note_body_style))
	for c in KEYS:
		var key: String = "NoteBodyStyle%d" % c
		if SkinIni.has(m, key):
			s.column_note_body_style[c] = normalize_body_style(SkinIni.parse_int(SkinIni.value(m, key), s.note_body_style))

	for c in KEYS:
		s.colour_column[c] = SkinIni.parse_colour(SkinIni.value(m, "Colour%d" % (c + 1)), s.colour_column[c])
		s.colour_light[c] = SkinIni.parse_colour(SkinIni.value(m, "ColourLight%d" % (c + 1)), s.colour_light[c])
	s.colour_column_line = SkinIni.parse_colour(SkinIni.value(m, "ColourColumnLine"), s.colour_column_line)
	s.colour_barline = SkinIni.parse_colour(SkinIni.value(m, "ColourBarline"), s.colour_barline)
	s.colour_judgement_line = SkinIni.parse_colour(SkinIni.value(m, "ColourJudgementLine"), s.colour_judgement_line)
	s.colour_key_warning = SkinIni.parse_colour(SkinIni.value(m, "ColourKeyWarning"), s.colour_key_warning)
	s.colour_hold = SkinIni.parse_colour(SkinIni.value(m, "ColourHold"), s.colour_hold)
	s.colour_break = SkinIni.parse_colour(SkinIni.value(m, "ColourBreak"), s.colour_break)

	# Nomi immagine personalizzati: stesse famiglie di chiavi del decoder di riferimento.
	for k in m:
		var key: String = str(k)
		for prefix in ["NoteImage", "KeyImage", "Hit", "Stage", "Lighting", "WarningArrow"]:
			if key.begins_with(prefix) and not key.begins_with("HitPosition") and not key.ends_with("Width"):
				s.images[key.to_lower()] = str(m[k])
				break
	return s


## Converte un valore NoteBodyStyle letto dal file nella numerazione della wiki (0..2).
static func normalize_body_style(v: int) -> int:
	match v:
		0, 1, 2:
			return v
		3:
			return BodyStyle.REPEAT_BOTTOM
		4:
			return BodyStyle.REPEAT_TOP
	return BodyStyle.REPEAT_BOTTOM


## Stile effettivo del corpo LN per la colonna c.
func body_style(c: int) -> int:
	if c >= 0 and c < column_note_body_style.size() and column_note_body_style[c] >= 0:
		return column_note_body_style[c]
	return note_body_style


## Larghezza (unità 480) da usare per l'ALTEZZA delle note: WidthForNoteHeightScale se
## impostata, altrimenti la colonna più stretta (non la colonna stessa: vedi LegacySkin.cs).
func note_height_width() -> float:
	if width_for_note_height_scale > 0.0:
		return width_for_note_height_scale
	var w: float = column_width[0]
	for c in KEYS:
		w = minf(w, column_width[c])
	return maxf(1.0, w)


## Nome immagine scelto in skin.ini per la chiave ini_key ("" = usa il nome predefinito).
func image(ini_key: String) -> String:
	return str(images.get(ini_key.to_lower(), ""))


## v0.6 (piano 3.1): stato tri-valore degli elementi OPZIONALI della skin 4K.
##  PRESENT    il file c'è (e non è un'immagine vuota): si disegna;
##  ABSENT     la chiave manca da [Mania] e manca anche il file col nome predefinito;
##  SUPPRESSED la chiave c'è in [Mania] (es. "LightingN: _blank") ma il file non esiste o è
##             trasparente: lo skinner vuole NASCONDERE l'elemento. Nessun ripiego, né sul nome
##             predefinito (lightingN.png nella cartella) né sul bagliore procedurale.
## Stessa regola di ppy/osu LegacyHitExplosion.cs: il nome predefinito vale solo se la CHIAVE
## di configurazione manca, mai se manca il file.
enum SkinAssetState { PRESENT, ABSENT, SUPPRESSED }

## Elementi opzionali -> chiave di skin.ini che li sceglie.
const OPTIONAL_INI_KEYS: Dictionary = {
	"stage_light": "StageLight",
	"stage_hint": "StageHint",
	"lighting_n": "LightingN",
	"lighting_l": "LightingL",
	"hit300g": "Hit300g",
}


## true se l'elemento ha la chiave esplicita in [Mania] (con un valore non vuoto).
func is_explicit(element_key: String) -> bool:
	return OPTIONAL_INI_KEYS.has(element_key) and image(str(OPTIONAL_INI_KEYS[element_key])) != ""


## Stato dell'elemento dato se la skin compilata ne ha un'immagine visibile (has_image).
func asset_state(element_key: String, has_image: bool) -> SkinAssetState:
	if has_image:
		return SkinAssetState.PRESENT
	return SkinAssetState.SUPPRESSED if is_explicit(element_key) else SkinAssetState.ABSENT


## Indice "1" o "2" del nome predefinito per la colonna c: le colonne alterne a partire dai
## bordi usano mania-note1/mania-note2 (per 4 tasti: 1-2-2-1).
static func default_index(c: int) -> String:
	var distance_to_edge: int = mini(c, KEYS - 1 - c)
	return "1" if distance_to_edge % 2 == 0 else "2"
