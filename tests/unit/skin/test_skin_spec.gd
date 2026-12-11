## Test della specifica skin.ini: parser, versioni, default verificati sul codice di riferimento,
## tutte le chiavi [Mania] per 4 tasti, colori, ribaltamenti, catalogo degli elementi.
extends TestCase


func test_parser_sezioni_commenti_duplicati() -> void:
	var raw: Dictionary = SkinIni.parse("﻿[General]\nName: Prova // nome\n\n[Mania]\nKeys: 4\nHitPosition: 410\n[Mania]\nKeys: 4\nHitPosition: 300\n[Mania]\nKeys: 7\n")
	assert_eq(SkinIni.value(raw["General"], "name"), "Prova", "BOM, commento e maiuscole")
	assert_eq(SkinIni.value(raw["Mania4"], "HitPosition"), "410", "Keys duplicato: vince la prima sezione")
	assert_true(raw.has("Mania7"))


func test_liste_e_colori() -> void:
	var l: PackedFloat32Array = SkinIni.parse_float_list("10,abc,20", PackedFloat32Array([1, 2, 3, 4]), 4)
	assert_eq(l, PackedFloat32Array([10, 0, 20, 4]), "valore non numerico = 0, mancanti = default")
	var c: Color = SkinIni.parse_colour("255,128,0,51", Color.BLACK)
	assert_almost(c.g, 128.0 / 255.0)
	assert_almost(c.a, 0.2)
	assert_eq(SkinIni.parse_colour("1,2", Color.RED), Color.RED, "colore incompleto = default")


func test_versione() -> void:
	assert_almost(SkinSpec.parse_version("", false), 2.7, 0.001, "senza skin.ini = latest")
	assert_almost(SkinSpec.parse_version("", true), 1.0, 0.001, "skin.ini senza Version = 1.0")
	assert_almost(SkinSpec.parse_version("latest", true), 2.7)
	assert_almost(SkinSpec.parse_version("2.5", true), 2.5)
	assert_almost(SkinSpec.parse_version("9", true), 2.7, 0.001, "limitata a 2.7")
	var s: SkinSpec = SkinSpec.from_text("[General]\nVersion: latest\nAnimationFramerate: 24\n")
	assert_true(s.is_latest)
	assert_eq(s.animation_framerate, 24)


func test_default_mania_verificati() -> void:
	var m: ManiaSkinSpec = SkinSpec.from_text("[General]\nVersion: 2.7\n").mania
	assert_almost(m.column_start, 136.0)
	assert_almost(m.column_right, 19.0)
	assert_eq(m.column_width, PackedFloat32Array([30, 30, 30, 30]))
	assert_eq(m.column_line_width, PackedFloat32Array([2, 2, 2, 2, 2]))
	assert_almost(m.hit_position, 402.0)
	assert_almost(m.light_position, 413.0)
	assert_almost(m.score_position, 300.0, 0.001, "300 nel codice di riferimento (non 325)")
	assert_almost(m.combo_position, 111.0)
	assert_almost(m.barline_height, 1.2)
	assert_eq(m.light_frame_per_second, 60)
	assert_true(m.judgement_line)
	assert_false(m.keys_under_notes)
	assert_false(m.upside_down)
	assert_eq(m.note_body_style, ManiaSkinSpec.BodyStyle.REPEAT_BOTTOM, "Version >= 2.5: ripetuto in basso")
	assert_almost(m.colour_light[0].r8, 55.0)
	assert_almost(m.colour_hold.g8, 191.0)
	assert_eq(m.colour_column[2], Color.BLACK)
	assert_almost(m.note_height_width(), 30.0, 0.001, "senza WidthForNoteHeightScale = colonna più stretta")


func test_default_per_versione() -> void:
	var old: ManiaSkinSpec = SkinSpec.from_text("[General]\nVersion: 2.0\n[Mania]\nKeys: 4\nNoteFlipWhenUpsideDown: 1\nLightingNWidth: 60,60,60,60\n").mania
	assert_eq(old.note_body_style, ManiaSkinSpec.BodyStyle.STRETCH, "prima della 2.5: stirato")
	assert_false(old.note_flip_column[0], "FlipWhenUpsideDown richiede la 2.5")
	assert_almost(old.lighting_n_width[0], 0.0, 0.001, "LightingNWidth ignorato prima della 2.5")


func test_tutte_le_chiavi_mania() -> void:
	var ini: String = """[General]
Version: 2.7
[Mania]
Keys: 4
ColumnStart: 150
ColumnRight: 30
ColumnWidth: 40,45,45,40
ColumnSpacing: 1,2,3
ColumnLineWidth: 1,2,3,4,5
BarlineHeight: 2.5
LightingNWidth: 50,50,50,50
LightingLWidth: 60,60,60,60
WidthForNoteHeightScale: 33
HitPosition: 999
LightPosition: 420
ScorePosition: 250
ComboPosition: 130
LightFramePerSecond: 0
KeysUnderNotes: 1
UpsideDown: 1
JudgementLine: 0
SpecialStyle: 2
SplitStages: 1
StageSeparation: 55
SeparateScore: 0
ComboBurstStyle: 2
KeyFlipWhenUpsideDown: 0
KeyFlipWhenUpsideDown1: 1
KeyFlipWhenUpsideDown2D: 1
NoteFlipWhenUpsideDown: 1
NoteFlipWhenUpsideDown0H: 0
NoteFlipWhenUpsideDown3T: 0
NoteBodyStyle: 3
NoteBodyStyle2: 0
Colour1: 10,20,30,40
ColourLight2: 1,2,3
ColourColumnLine: 9,9,9,90
ColourBarline: 8,8,8
ColourJudgementLine: 7,7,7
ColourKeyWarning: 6,6,6
ColourHold: 5,5,5,50
ColourBreak: 4,4,4
NoteImage0: Note\\Freccia
NoteImage1H: teste/testa
KeyImage2D: tasti/giu
StageLeft: bordo
Hit300g: perfetto
LightingN: lampo
"""
	var m: ManiaSkinSpec = SkinSpec.from_text(ini).mania
	assert_true(m.present)
	assert_almost(m.column_start, 150.0)
	assert_almost(m.column_right, 30.0)
	assert_eq(m.column_spacing, PackedFloat32Array([1, 2, 3]))
	assert_eq(m.column_line_width, PackedFloat32Array([1, 2, 3, 4, 5]))
	assert_almost(m.barline_height, 2.5)
	assert_almost(m.lighting_n_width[1], 50.0)
	assert_almost(m.lighting_l_width[3], 60.0)
	assert_almost(m.note_height_width(), 33.0)
	assert_almost(m.hit_position, 480.0, 0.001, "HitPosition limitata a 240..480")
	assert_almost(m.light_position, 420.0)
	assert_almost(m.score_position, 250.0)
	assert_almost(m.combo_position, 130.0)
	assert_eq(m.light_frame_per_second, 24, "LightFramePerSecond <= 0 diventa 24")
	assert_true(m.keys_under_notes)
	assert_true(m.upside_down)
	assert_false(m.judgement_line)
	assert_eq(m.special_style, 2)
	assert_true(m.split_stages)
	assert_almost(m.stage_separation, 55.0)
	assert_false(m.separate_score)
	assert_eq(m.combo_burst_style, 2)
	assert_false(m.key_flip_column[0], "globale 0")
	assert_true(m.key_flip_column[1], "override di colonna")
	assert_true(m.key_flip_column_down[2], "override dello stato premuto")
	assert_false(m.key_flip_column_down[0], "il premuto eredita dalla colonna")
	assert_false(m.note_flip_head[0])
	assert_true(m.note_flip_body[0], "L eredita dalla colonna")
	assert_false(m.note_flip_tail[3])
	assert_eq(m.note_body_style, ManiaSkinSpec.BodyStyle.REPEAT_BOTTOM, "3 (numerazione interna) -> 2")
	assert_eq(m.body_style(2), ManiaSkinSpec.BodyStyle.STRETCH, "override per colonna")
	assert_eq(m.body_style(0), ManiaSkinSpec.BodyStyle.REPEAT_BOTTOM)
	assert_almost(m.colour_column[0].a8, 40.0)
	assert_almost(m.colour_light[1].b8, 3.0)
	assert_almost(m.colour_column_line.a8, 90.0)
	assert_almost(m.colour_barline.r8, 8.0)
	assert_almost(m.colour_judgement_line.r8, 7.0)
	assert_almost(m.colour_key_warning.r8, 6.0)
	assert_almost(m.colour_hold.a8, 50.0)
	assert_almost(m.colour_break.r8, 4.0)
	assert_eq(m.image("NoteImage0"), "Note\\Freccia")
	assert_eq(m.image("noteimage1h"), "teste/testa")
	assert_eq(m.image("KeyImage2D"), "tasti/giu")
	assert_eq(m.image("StageLeft"), "bordo")
	assert_eq(m.image("Hit300g"), "perfetto")
	assert_eq(m.image("LightingN"), "lampo")
	assert_eq(m.image("HitPosition"), "", "HitPosition non è un'immagine")


func test_colours_e_combo() -> void:
	var s: SkinSpec = SkinSpec.from_text("[Colours]\nCombo1: 255,0,0\nCombo2: 0,255,0\nSliderBorder: 1,2,3\nRotto: x\n")
	assert_eq(s.combo_colours.size(), 2)
	assert_eq(s.combo_colours[1], Color(0, 1, 0))
	assert_almost(s.colour("sliderborder", Color.BLACK).b8, 3.0)
	assert_false(s.colours.has("Rotto"))


func test_catalogo_nomi_e_ripieghi() -> void:
	var s: SkinSpec = SkinSpec.from_text("[General]\nVersion: 2.7\n[Mania]\nKeys: 4\nNoteImage0: Note\\Freccia\n")
	var by_key: Dictionary = {}
	for d in s.element_defs():
		by_key[d.key] = d
	var n0: SkinElementDef = by_key["note0"]
	assert_eq(n0.names, PackedStringArray(["Note\\Freccia", "mania-note1"]), "prima il nome di skin.ini")
	assert_eq((by_key["note1"] as SkinElementDef).names, PackedStringArray(["mania-note2"]), "schema 1-2-2-1")
	assert_eq((by_key["note3"] as SkinElementDef).names, PackedStringArray(["mania-note1"]))
	assert_eq((by_key["noteT2"] as SkinElementDef).fallback_keys, PackedStringArray(["noteH2", "note2"]))
	assert_true((by_key["noteL0"] as SkinElementDef).percy)
	assert_false((by_key["noteL0"] as SkinElementDef).trim, "corpi ripetuti: niente rifilatura")
	assert_eq((by_key["taiko_bigcircle"] as SkinElementDef).fallback_keys, PackedStringArray(["taiko_hitcircle"]))
	assert_eq((by_key["pippidon_clear"] as SkinElementDef).separator, "", "pippidonclear0 senza trattino")
	assert_eq((by_key["taiko_hitcircle_overlay"] as SkinElementDef).mode, SkinElementDef.FrameMode.BEAT)
	assert_eq((by_key["taiko_flower_group"] as SkinElementDef).mode, SkinElementDef.FrameMode.VARIANTS)
	assert_almost((by_key["stage_light"] as SkinElementDef).frame_ms, 1000.0 / 60.0)


func test_frequenze_animazioni() -> void:
	var s: SkinSpec = SkinSpec.from_text("[General]\nVersion: 2.7\n")
	var by_key: Dictionary = {}
	for d in s.element_defs():
		by_key[d.key] = d
	var ln: SkinElementDef = by_key["lighting_n"]
	assert_almost(ln.resolve_frame_ms(8, -1), 170.0 / 8.0, 0.001, "lighting: 170 ms in tutto")
	assert_almost(ln.resolve_frame_ms(20, -1), 1000.0 / 60.0, 0.001, "ma almeno 1/60 s per fotogramma")
	var hit: SkinElementDef = by_key["hit300g"]
	assert_almost(hit.resolve_frame_ms(12, -1), 50.0, 0.001, "giudizi 4K a 20 fps")
	assert_almost(hit.resolve_frame_ms(12, 30), 1000.0 / 30.0, 0.001, "AnimationFramerate li sostituisce")
	assert_almost((by_key["note0"] as SkinElementDef).resolve_frame_ms(4, 30), 1000.0 / 60.0, 0.001, "le note ignorano AnimationFramerate")
	assert_almost((by_key["noteL0"] as SkinElementDef).resolve_frame_ms(3, -1), 30.0)
	assert_almost(hit.resolve_frame_ms(1, -1), 0.0, 0.001, "un fotogramma = statico")


func test_taiko_regole() -> void:
	var t: TaikoSkinSpec = SkinSpec.from_text("[General]\nVersion: 2.7\n").taiko
	assert_eq(t.colour_don, Color8(235, 69, 44))
	assert_eq(t.colour_kat, Color8(67, 142, 172))
	assert_eq(t.drum_positions()["inner_right"], Vector2(90, 0))
	var old: TaikoSkinSpec = SkinSpec.from_text("[General]\nVersion: 2.0\n").taiko
	assert_eq(old.drum_positions()["outer_left"], Vector2(13, 37), "posizioni prima della 2.1")
	assert_eq(t.roll_tint(0.0), t.colour_roll_start)
	assert_eq(t.roll_tint(1.0), t.colour_roll_end)
