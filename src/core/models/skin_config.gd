## Configurazione di una skin: valori di skin.ini (v2.7) + texture risolte.
## La riempie SkinLoader (src/runtime). Se una texture manca, il playfield disegna
## la grafica procedurale di default. CONTRATTO CONGELATO.
class_name SkinConfig
extends Resource

var skin_name: String = "Predefinita"
var author: String = ""
var version: String = "2.7"
## Cartella della skin ("" = skin procedurale integrata).
var folder_path: String = ""

# --- [Mania] per Keys: 4 (valori nello spazio di riferimento alto 480 px) ---
var column_start: float = 136.0
## Larghezza di ogni colonna.
var column_width: PackedFloat32Array = PackedFloat32Array([30, 30, 30, 30])
## Spazio tra le colonne (key_count - 1 valori).
var column_spacing: PackedFloat32Array = PackedFloat32Array([0, 0, 0])
var column_line_width: PackedFloat32Array = PackedFloat32Array([2, 2, 2, 2, 2])
## Posizione della linea di giudizio, 0..480 (default 402).
var hit_position: float = 402.0
var score_position: float = 325.0
var combo_position: float = 111.0
var upside_down: bool = false
var keys_under_notes: bool = false
var judgement_line: bool = true
## 0 = stretch, 1 = tile coda→testa, 2 = tile testa→coda.
var note_body_style: int = 1
## Taglio visivo delle code LN (ms), impostabile dall'utente per qualsiasi skin.
var ln_visual_cut_ms: float = 0.0
var colour_column_line: Color = Color(1, 1, 1, 0.3)
## Colori per colonna usati dalla skin procedurale (schema simmetrico 1-2-2-1).
var column_colours: Array[Color] = [Color("#00D4FF"), Color("#F1F5F9"), Color("#F1F5F9"), Color("#00D4FF")]

## Texture risolte. Chiavi 4K: "note0".."note3", "noteH0".., "noteL0".., "noteT0"..,
## "key0".., "keyD0".., "stage_left", "stage_right", "stage_hint", "lighting_n", "lighting_l",
## "hit0", "hit50", "hit100", "hit200", "hit300", "hit300g".
## Chiavi Tamburo: "taiko_bar_left", "taiko_bar_right", "taiko_bar_right_glow",
## "taiko_drum_inner", "taiko_drum_outer", "taiko_barline", "taiko_hitcircle",
## "taiko_hitcircle_overlay", "taiko_bigcircle", "taiko_bigcircle_overlay",
## "taiko_roll_middle", "taiko_roll_end", "slider_score_point".
## Aggiunte Wave 1: "stage_bottom", "stage_light", "taiko_glow", "taiko_hit0", "taiko_hit100",
## "taiko_hit300", "taiko_hit100k", "taiko_hit300k", "taiko_hit300g", "taiko_flower_group",
## "taiko_slider", "taiko_slider_fail", "spinner_warning", "spinner_circle",
## "spinner_approachcircle", "approachcircle", "pippidon_idle", "pippidon_kiai",
## "pippidon_fail", "pippidon_clear" (elenco completo: SkinSpec.element_defs()).
var textures: Dictionary = {}

## Valori grezzi di skin.ini: sezione -> { chiave -> valore stringa } (per [Mania] la sezione è "Mania4").
var raw: Dictionary = {}

# --- Aggiunte Wave 1 (skin compilate in atlas). Vedi docs/CONTRATTI.md, "Wave 1 – Skin". ---

## Specifica completa di skin.ini (tutte le chiavi, default per versione). null = skin integrata.
var spec: SkinSpec = null
## Indice della skin compilata: elementi, fotogrammi, regioni nelle pagine, metadati Percy.
var manifest: SkinManifest = null
## Pagine atlas caricate sulla GPU (indice = SkinFrame.page).
var pages: Array[Texture2D] = []
## Tutti i fotogrammi come AtlasTexture: chiave -> Array[Texture2D] (textures[key] = fotogramma 0).
var frames: Dictionary = {}


## Elemento compilato (fotogrammi, durata, modalità) o null se la skin non lo fornisce.
func element(key: String) -> SkinElement:
	return manifest.element(key) if manifest != null else null


## Prima chiave disponibile fra quelle date (es. ["noteT0", "noteH0", "note0"]), "" se nessuna.
func resolve_key(keys: Array) -> String:
	for k in keys:
		if has_texture(str(k)):
			return str(k)
	return ""


func frame_count(key: String) -> int:
	return (frames.get(key, []) as Array).size()


## Fotogramma i (AtlasTexture) di un elemento, null se non c'è.
func frame_texture(key: String, i: int) -> Texture2D:
	var list: Array = frames.get(key, [])
	if list.is_empty():
		return null
	return list[clampi(i, 0, list.size() - 1)] as Texture2D


## Fotogramma da mostrare dopo elapsed_ms dall'inizio dell'animazione (regole in SkinElement).
func animated_texture(key: String, elapsed_ms: float) -> Texture2D:
	var e: SkinElement = element(key)
	if e == null:
		return texture(key)
	return frame_texture(key, e.frame_index_at(elapsed_ms))


## Pagina atlas e regione sorgente di un fotogramma, per draw_texture_rect_region senza
## AtlasTexture: { "texture": Texture2D, "region": Rect2, "frame": SkinFrame } oppure {}.
func frame_region(key: String, i: int = 0) -> Dictionary:
	var e: SkinElement = element(key)
	if e == null or e.frames.is_empty():
		return {}
	var f: SkinFrame = e.frames[clampi(i, 0, e.frames.size() - 1)]
	if f.page < 0 or f.page >= pages.size():
		return {}
	return {"texture": pages[f.page], "region": Rect2(f.region), "frame": f}


func texture(key: String) -> Texture2D:
	return textures.get(key) as Texture2D


func has_texture(key: String) -> bool:
	return textures.has(key) and textures[key] != null


func is_builtin() -> bool:
	return folder_path == ""
