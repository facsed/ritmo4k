## Impostazioni persistenti dell'utente (autoload "Settings"), salvate in user://settings.cfg.
## Proprietario: Orchestrator. Chi ha bisogno di un'impostazione nuova la chiede all'Orchestrator
## (o la aggiunge qui con default sensato e lo segnala nel proprio rapporto).
extends Node

signal changed(key: String)

const PATH := "user://settings.cfg"

# --- Gioco ---
var scroll_speed: float = 20.0            ## 4K, scala 1..40
var taiko_scroll_multiplier: float = 1.0
var scoring_mode: int = PlaySettings.ScoringMode.MODERN
var keep_pitch: bool = false
var background_dim: float = 0.75           ## 0.65..0.85 consigliato
var show_hit_error_bar: bool = true
var hud_visible: bool = true
var hitsounds_enabled: bool = true
var ui_sounds_enabled: bool = true        ## suoni dell'interfaccia (tocchi, indietro); il metronomo suona sempre
var hitsound_volume: float = 0.6
var taiko_snap_hit_effects: bool = true    ## Tamburo: gli effetti di colpo scattano al centro del recettore
var debug_mouse_touch: bool = false        ## PC: il mouse si comporta come un dito (per provare i layout touch)
var music_volume: float = 0.8

# --- Offset (ms) ---
var audio_offset_ms: float = 0.0
var visual_offset_ms: float = 0.0
## Offset per singola mappa: osu_path -> ms
var map_offsets: Dictionary = {}

# --- Audio di sistema ---
var output_latency_ms: int = 15            ## buffer richiesto (ProjectSettings audio/driver/output_latency)

# --- Touch 4K ---
var mania_layout: String = "landscape"     ## "landscape" | "portrait" (su telefono ruota lo schermo in partita)
var mania_hitbox_height: float = 0.8       ## frazione della corsia sensibile al tocco (0.6..1.0)
var mania_column_width: float = 1.0        ## moltiplicatore larghezza colonne
var mania_bottom_margin: float = 0.0       ## margine inferiore in frazione dell'altezza
var mania_stage_offset_x: float = 0.0      ## spostamento orizzontale dello stage (-0.5..0.5)

# --- Touch Tamburo ---
var taiko_layout: String = "KDDK"          ## "KDDK" | "DDKK" | "KKDD" | "DRUM"
var taiko_zone_height: float = 0.5         ## frazione dello schermo occupata dalle 4 fasce
var taiko_drum_inner_radius: float = 0.35
var taiko_drum_outer_radius: float = 0.7
var taiko_rim_whole_screen: bool = false
var taiko_aspect_lock: String = "16:9"     ## "4:3" | "16:9" | "full"

# --- Tastiera (PC) ---
var keys_mania: PackedStringArray = PackedStringArray(["D", "F", "J", "K"])
var keys_taiko: PackedStringArray = PackedStringArray(["D", "F", "J", "K"])  ## bordo sx, centro sx, centro dx, bordo dx

# --- Skin ---
var skin_name: String = ""                 ## "" = skin integrata
var ln_visual_cut_ms: float = 0.0

# --- Interfaccia ---
var language: String = "it"
var last_played_osu: String = ""
var song_sort: String = "title"            ## "title" | "bpm" | "duration" | "nps"
var song_filter_mode: int = -1             ## -1 = tutte, altrimenti BeatmapData.Mode


func _ready() -> void:
	load_settings()


func _keys() -> Array[String]:
	var out: Array[String] = []
	for p in get_property_list():
		if p["usage"] & PROPERTY_USAGE_SCRIPT_VARIABLE:
			out.append(p["name"])
	return out


func load_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(PATH) != OK:
		return
	for k in _keys():
		if cfg.has_section_key("settings", k):
			set(k, cfg.get_value("settings", k))


func save_settings() -> void:
	var cfg := ConfigFile.new()
	for k in _keys():
		cfg.set_value("settings", k, get(k))
	cfg.save(PATH)


## Cambia un valore, salva e avvisa chi ascolta.
func set_value(key: String, value: Variant) -> void:
	set(key, value)
	save_settings()
	changed.emit(key)


func map_offset(osu_path: String) -> float:
	return float(map_offsets.get(osu_path, 0.0))


func set_map_offset(osu_path: String, ms: float) -> void:
	map_offsets[osu_path] = ms
	save_settings()
	changed.emit("map_offsets")


## PlaySettings pronto per una partita sulla mappa indicata (la UI aggiunge mod e rate).
func make_play_settings(osu_path: String = "") -> PlaySettings:
	var s := PlaySettings.new()
	s.scroll_speed = scroll_speed
	s.taiko_scroll_multiplier = taiko_scroll_multiplier
	s.scoring_mode = scoring_mode as PlaySettings.ScoringMode
	s.keep_pitch = keep_pitch
	s.audio_offset_ms = audio_offset_ms
	s.visual_offset_ms = visual_offset_ms
	s.map_offset_ms = map_offset(osu_path)
	s.random_seed = randi()
	return s
