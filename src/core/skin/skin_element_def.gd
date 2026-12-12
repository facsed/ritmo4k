## Descrizione di un elemento grafico che una skin PUÒ fornire: con quali nomi file cercarlo,
## se è animabile, a che velocità gira e che trattamento serve all'importazione.
## La crea SkinSpec.element_defs(); la usa la pipeline di importazione per risolvere i file.
class_name SkinElementDef
extends RefCounted

## Come si comportano i fotogrammi di un elemento.
enum FrameMode {
	STATIC,     ## un'immagine sola (si usa solo il fotogramma 0)
	LOOP,       ## animazione continua
	ONCE,       ## animazione che parte a ogni evento e si ferma sull'ultimo fotogramma
	HOLD_LOOP,  ## gira solo mentre la nota lunga è tenuta, altrimenti fotogramma 0
	BEAT,       ## fotogrammi scelti a tempo di musica (overlay del Tamburo, mascotte)
	VARIANTS,   ## immagini alternative: se ne sceglie una a ogni evento (taiko-flower-group)
}

## Chiave interna (es. "note0", "taiko_hitcircle"): è la chiave di SkinConfig.textures.
var key: String = ""
## "mania" o "taiko": decide in quale gruppo di pagine atlas finisce.
var group: String = "mania"
## Nomi file da provare in ordine (senza estensione e senza @2x): prima l'eventuale nome scelto
## in skin.ini, poi il nome predefinito. Se nessuno esiste si ripiega su fallback_keys e infine
## sul disegno procedurale del gioco.
var names: PackedStringArray = PackedStringArray()
## Se true si cercano prima i fotogrammi nome-0, nome-1, ... (separatore configurabile).
var animatable: bool = false
var separator: String = "-"
var mode: int = FrameMode.STATIC
## Durata di un fotogramma in ms (0 = elemento non animato o comandato dal ritmo).
var frame_ms: float = 0.0
## Se > 0 la durata del fotogramma diventa max(frame_ms, frame_total_ms / numero fotogrammi).
var frame_total_ms: float = 0.0
## Se true e [General] AnimationFramerate > 0, quella frequenza sostituisce frame_ms.
var use_config_framerate: bool = false
## Elemento da "nota lunga": immagini più alte del limite vengono tagliate (Percy) e non rifilate.
var percy: bool = false
## Rifila i bordi trasparenti per risparmiare spazio nell'atlas (l'offset viene conservato).
var trim: bool = true
## Se > 0, lato massimo in unità logiche: oltre si ritaglia al centro (cerchi del Tamburo).
var max_logical: float = 0.0
## Chiavi da usare (in ordine) se questo elemento manca, prima del disegno procedurale.
var fallback_keys: PackedStringArray = PackedStringArray()
## Ordine personalizzato dei fotogrammi (vuoto = 0, 1, 2, ...).
var sequence: PackedInt32Array = PackedInt32Array()
## v0.6: true se names[0] viene da una chiave esplicita di skin.ini per un elemento opzionale
## (StageLight, StageHint, LightingN, LightingL, Hit300g): se quel file manca NON si prova il
## nome predefinito (vedi ManiaSkinSpec.SkinAssetState.SUPPRESSED).
var explicit_only: bool = false
## Numero massimo di fotogrammi considerati.
var max_frames: int = 128


static func make(p_key: String, p_group: String, p_names: Array, p_mode: int = FrameMode.STATIC) -> SkinElementDef:
	var d := SkinElementDef.new()
	d.key = p_key
	d.group = p_group
	for n in p_names:
		var s: String = str(n).strip_edges()
		if s != "" and not d.names.has(s):
			d.names.append(s)
	d.mode = p_mode
	d.animatable = p_mode != FrameMode.STATIC
	return d


## Durata effettiva di un fotogramma dato il numero di fotogrammi trovati e AnimationFramerate.
func resolve_frame_ms(frame_count: int, animation_framerate: int) -> float:
	if frame_count <= 1:
		return 0.0
	if use_config_framerate and animation_framerate > 0:
		return 1000.0 / float(animation_framerate)
	if frame_total_ms > 0.0:
		return maxf(frame_ms, frame_total_ms / float(frame_count))
	return frame_ms
