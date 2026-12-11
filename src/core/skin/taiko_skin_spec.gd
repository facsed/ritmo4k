## Regole di disegno della modalità Tamburo per le skin importate.
## Le misure sono nello spazio "SD" della corsia: la barra del tamburo è alta BAR_HEIGHT (200)
## unità; uno sprite @2x vale metà dei suoi pixel. Il layout le scala sull'altezza reale della corsia.
##
## Fonti (verificate il 2026-12-11, riscritte con parole nostre):
## - ppy/osu, osu.Game.Rulesets.Taiko/UI/TaikoPlayfield.cs: altezza base 200, tamburo largo 180,
##   bersaglio largo 200 spostato di -24 (centro a 180 + 100 - 24 = 256);
## - ppy/osu, osu.Game.Rulesets.Taiko/Objects/TaikoHitObject.cs e TaikoStrongableHitObject.cs:
##   nota normale = 0,475 dell'altezza, nota grande = normale / 0,65;
## - ppy/osu, .../Skinning/Legacy/LegacyCirclePiece.cs: lo sprite del cerchio è pensato per 128
##   unità, ritagliato al centro a massimo 160; la BASE è tinta col colore della nota, l'OVERLAY no;
##   la nota grande cerca prima "taikobig*" e poi "taikohit*"; l'overlay ha 2 fotogrammi che si
##   alternano a tempo (ogni battuta con combo >= 50, ogni mezza battuta con combo >= 150);
## - ppy/osu, .../Skinning/Legacy/LegacyHit.cs: Don (235,69,44), Kat (67,142,172);
## - ppy/osu, .../Skinning/Legacy/LegacyInputDrum.cs e osu-wiki Skinning/osu!taiko: taiko-drum-inner
##   è la metà SINISTRA del centro, taiko-drum-outer la metà DESTRA del bordo; l'altra metà è la
##   stessa immagine specchiata; posizioni diverse prima e dopo la Version 2.1;
## - ppy/osu, .../Skinning/Legacy/LegacyDrumRoll.cs: corpo stirato, coda "fit" in altezza attaccata
##   a destra del corpo, entrambi tinti; osu-wiki: testa del rullo tinta (252,83,6) e tinta che va
##   dal giallo al rosso;
## - ppy/osu, .../Skinning/Legacy/TaikoLegacyHitTarget.cs: bersaglio = approachcircle (scala 0,83,
##   alfa 0,47) + taikobigcircle (scala 0,8, alfa 0,22); LegacyKiaiGlow.cs: taiko-glow scala 0,8
##   tinta (255,228,0); LegacyBarLine.cs: stanghetta alta 0,88 della corsia;
## - ppy/osu, .../Skinning/Legacy/LegacySwell.cs: spinner-circle scala 0,8, approach 1,86 × 0,8.
class_name TaikoSkinSpec
extends RefCounted

## Altezza della barra (unità SD).
const BAR_HEIGHT := 200.0
## Larghezza del tamburo a sinistra.
const DRUM_WIDTH := 180.0
## Ascissa del centro del bersaglio dal bordo sinistro della corsia.
const HIT_TARGET_X := 256.0
## Diametro di una nota normale come frazione dell'altezza della corsia.
const NOTE_SIZE := 0.475
## Moltiplicatore della nota grande.
const STRONG_SCALE := 1.0 / 0.65
## Dimensione per cui è disegnato lo sprite del cerchio (unità SD) e massimo prima del ritaglio.
const CIRCLE_SPRITE := 128.0
const CIRCLE_MAX := 160.0
const HIT_TARGET_SCALE := 0.8
const APPROACH_SCALE := 0.83
const APPROACH_ALPHA := 0.47
const TARGET_CIRCLE_ALPHA := 0.22
const BARLINE_HEIGHT := 0.88
const SPINNER_CIRCLE_SCALE := 0.8
const SPINNER_APPROACH_SCALE := 1.86 * 0.8
## Ordine dei fotogrammi di pippidonclear (dalla wiki).
const PIPPIDON_CLEAR_ORDER: Array[int] = [0, 1, 2, 3, 4, 5, 6, 5, 6, 5, 4, 3, 2, 1, 0]

var colour_don: Color = Color8(235, 69, 44)
var colour_kat: Color = Color8(67, 142, 172)
## Testa del rullo e inizio/fine della sfumatura giallo → rosso del corpo.
var colour_roll_head: Color = Color8(252, 83, 6)
var colour_roll_start: Color = Color8(238, 170, 0)
var colour_roll_end: Color = Color8(252, 83, 6)
var colour_glow: Color = Color8(255, 228, 0)
## Versione della skin (decide le posizioni del tamburo).
var version: float = 2.7


static func from_version(v: float) -> TaikoSkinSpec:
	var t := TaikoSkinSpec.new()
	t.version = v
	return t


## Posizioni (angolo in alto a sinistra, unità SD dal bordo alto-sinistro della barra) delle
## quattro metà del tamburo. Chiavi: "inner_left", "inner_right", "outer_left", "outer_right".
## Le metà "_right" di inner e "_left" di outer sono l'immagine specchiata in orizzontale.
func drum_positions() -> Dictionary:
	if version >= 2.1:
		return {
			"inner_left": Vector2(0, 0), "inner_right": Vector2(90, 0),
			"outer_left": Vector2(0, 0), "outer_right": Vector2(90, 0),
		}
	# Version 1.0..2.0: coordinate della wiki (y 266/253 su uno schermo dove la barra parte da 216).
	return {
		"inner_left": Vector2(29, 50), "inner_right": Vector2(86, 50),
		"outer_left": Vector2(13, 37), "outer_right": Vector2(85, 37),
	}


## Colore del rullo lungo la sua durata/densità (t = 0 inizio giallo, 1 rosso).
func roll_tint(t: float) -> Color:
	return colour_roll_start.lerp(colour_roll_end, clampf(t, 0.0, 1.0))
