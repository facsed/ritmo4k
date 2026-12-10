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
var textures: Dictionary = {}

## Valori grezzi di skin.ini: sezione -> { chiave -> valore stringa } (per [Mania] la sezione è "Mania4").
var raw: Dictionary = {}


func texture(key: String) -> Texture2D:
	return textures.get(key) as Texture2D


func has_texture(key: String) -> bool:
	return textures.has(key) and textures[key] != null


func is_builtin() -> bool:
	return folder_path == ""
