## Impostazioni persistenti dell'utente (autoload "Settings"), salvate in user://settings.cfg.
## Proprietario: Orchestrator. Chi ha bisogno di un'impostazione nuova la chiede all'Orchestrator
## (o la aggiunge qui con default sensato e lo segnala nel proprio rapporto).
extends Node

signal changed(key: String)

const PATH := "user://settings.cfg"

# --- Gioco ---
var scroll_speed: float = 20.0            ## 4K, scala 1..40
var scoring_mode: int = PlaySettings.ScoringMode.MODERN
var keep_pitch: bool = false
var background_dim: float = 0.75           ## 0.65..0.85 consigliato
var show_hit_error_bar: bool = true
var hud_visible: bool = true
var hitsounds_enabled: bool = true
var ui_sounds_enabled: bool = true        ## suoni dell'interfaccia (tocchi, indietro); il metronomo suona sempre
var hitsound_volume: float = 0.6
var debug_mouse_touch: bool = false        ## PC: il mouse si comporta come un dito (per provare i layout touch)
var music_volume: float = 0.8

# --- Offset (ms) --- modello a 3 livelli, vedi src/core/audio/offset_config.gd e le formule in SongClock.
## Offset audio del PROFILO ATTIVO (ms reali). Copia di comodo per chi legge il valore unico della
## v0.2: la fonte vera è audio_profile_offsets. Scriverlo con set_value() aggiorna il profilo attivo.
var audio_offset_ms: float = 0.0
## Offset visivo della FREQUENZA ATTUALE dello schermo (ms reali). Copia di comodo come sopra:
## la fonte vera è visual_offsets_by_hz; set_value("visual_offset_ms", v) aggiorna quella frequenza.
var visual_offset_ms: float = 0.0
## Offset per singola mappa: osu_path -> ms di BRANO (non scalati col rate).
var map_offsets: Dictionary = {}
## Profilo audio attivo: "speakers" | "wired" | "bluetooth" | "custom" (OffsetConfig.PROFILE_*).
## Su PC lo sceglie il dispositivo d'uscita; su Android lo sceglie l'utente.
var audio_profile: String = OffsetConfig.DEFAULT_PROFILE
## Offset audio per profilo: id -> ms reali.
var audio_profile_offsets: Dictionary = {}
## PC: nome del dispositivo d'uscita -> id del profilo.
var audio_device_profiles: Dictionary = {}
## Offset visivo per frequenza dello schermo: Hz (int) -> ms reali.
var visual_offsets_by_hz: Dictionary = {}
## Offset aggiuntivo dei file .mp3 (ms di brano, default 0: Godot decodifica gli mp3 senza ritardo).
var mp3_offset_ms: float = 0.0
## Profili il cui offset non contiene più il ritardo dell'uscita, tolto da DeviceLatency (Android).
var latency_free_profiles: Array = []
## Versione del modello degli offset salvato (0 = v0.2, da migrare).
var offset_model_version: int = 0

# --- Audio di sistema ---
var output_latency_ms: int = 15            ## buffer richiesto (ProjectSettings audio/driver/output_latency)
## PC: dispositivo d'uscita scelto ("Default" = quello di sistema). Vedi AudioServer.output_device.
var audio_output_device: String = "Default"
## Debug: riquadro di diagnostica dell'orologio in partita (come l'argomento --diag-clock).
var debug_clock_overlay: bool = false
# --- Grafica (usate dal rendering) ---
var perf_overlay: String = "off"           ## in menu e partita: "off" | "fps" | "full" (vedi PerfOverlay)
var fullscreen: bool = false               ## PC: schermo intero (F11); ignorato su Android
var vsync_mode: String = "on"              ## PC: "mailbox" | "on" | "off" (su Android il vsync è sempre attivo)
var max_fps: int = 0                       ## 0 = nessun limite (consigliato su Android: niente blocco a 60)
# --- v0.4 ---
var leaderboard_mode: String = "live"      ## classifica in partita: "live" (al tempo t) | "final" | "hidden"
var leaderboard_scope: String = "all"      ## "all" = tutti i record locali | "same" = stesse mod e velocità
var practice_panel_collapsed: bool = false ## pannello pratica ridotto a linguetta
var music_in_menus: bool = true            ## musica di sottofondo nell'hub (player "Continua")
var pause_music_on_unfocus: bool = true    ## PC: pausa la musica dei menu quando la finestra perde il focus
var mines_enabled: bool = false            ## mine dei chart .sm/.ssc (spente di default)
var sm_offset_compensation_ms: float = 0.0 ## correzione globale per i chart .sm/.ssc (es. 9 ms per pack con quel bias)
var pack_offsets_ms: Dictionary = {}       ## correzione per pack: nome pack -> ms

# --- Touch 4K ---
var menu_orientation: String = "landscape" ## schermate fuori dalla partita, su telefono: "landscape" | "portrait"
var mania_layout: String = "landscape"     ## "landscape" | "portrait" (su telefono ruota lo schermo in partita)
## Zone di tocco: lo schermo tagliato in quattro. Confini in frazione della larghezza (TouchLayout).
var touch_split_1: float = 0.25
var touch_split_2: float = 0.5
var touch_split_3: float = 0.75
var touch_mirrored: bool = true            ## editor: i confini esterni si muovono a specchio
var touch_zone_top: float = 0.0            ## fascia in alto che non reagisce (frazione dell'altezza)
var touch_zone_opacity: float = 0.5        ## visibilità delle zone in partita (0 = invisibili)

# --- Tastiera ---
## Ritardo dei tasti rispetto al tocco (ms reali): una tastiera USB sul telefono arriva più tardi.
var keyboard_delay_ms: float = 0.0
var keys_mania: PackedStringArray = PackedStringArray(["D", "F", "J", "K"])

# --- Skin ---
var skin_name: String = ""                 ## "" = skin integrata
var ln_visual_cut_ms: float = 0.0

# --- Interfaccia ---
var hub_motion: bool = true                ## tavola, braci e spettro animati nei menu
var language: String = "it"
var last_played_osu: String = ""
var song_sort: String = "title"            ## "title" | "bpm" | "duration" | "nps"

## Modalità della finestra prima dello schermo intero. Sta nei metadati del nodo
## perché _keys() salva ogni variabile e questa vale solo per la sessione.
const META_WINDOW_BEFORE := &"window_before_fullscreen"


func _ready() -> void:
	load_settings()


func _keys() -> Array[String]:
	var out: Array[String] = []
	for p in get_property_list():
		if p["usage"] & PROPERTY_USAGE_SCRIPT_VARIABLE:
			out.append(p["name"])
	return out


const TOUCH_LIMITS := {
	"touch_split_1": Vector3(0.1, 0.7, 0.25),
	"touch_split_2": Vector3(0.2, 0.8, 0.5),
	"touch_split_3": Vector3(0.3, 0.9, 0.75),
	"touch_zone_top": Vector3(0, 0.6, 0),
	"touch_zone_opacity": Vector3(0, 1, 0.5),
}


func load_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(PATH) == OK:
		for k in _keys():
			if cfg.has_section_key("settings", k):
				var saved: Variant = cfg.get_value("settings", k)
				if TOUCH_LIMITS.has(k) and typeof(saved) not in [TYPE_FLOAT, TYPE_INT]:
					continue
				set(k, saved)
		# Fino alla 0.9.0 era un interruttore, solo in partita.
		if not cfg.has_section_key("settings", "perf_overlay") and cfg.get_value("settings", "debug_perf_overlay", false) == true:
			perf_overlay = "full"
	# Recupera i singoli valori fuori dominio senza azzerare il profilo.
	for key: String in TOUCH_LIMITS:
		var limits: Vector3 = TOUCH_LIMITS[key]
		var value: float = get(key)
		set(key, clampf(value, limits.x, limits.y) if is_finite(value) else limits.z)
	put_touch_splits(TouchLayout.clean_splits(touch_splits()))
	_apply_audio_output_device()
	_apply_fullscreen()
	_migrate_offsets()
	refresh_audio_profile(false)


func touch_splits() -> Array[float]:
	return [touch_split_1, touch_split_2, touch_split_3]


## Scrive i confini in memoria senza salvare (trascinamento nell'editor).
func put_touch_splits(splits: Array[float]) -> void:
	touch_split_1 = splits[0]
	touch_split_2 = splits[1]
	touch_split_3 = splits[2]


func set_touch_splits(splits: Array[float]) -> void:
	put_touch_splits(splits)
	save_settings()
	changed.emit("touch_splits")


func save_settings() -> void:
	var cfg := ConfigFile.new()
	for k in _keys():
		cfg.set_value("settings", k, get(k))
	cfg.save(PATH)


## Cambia un valore, salva e avvisa chi ascolta.
## audio_offset_ms / visual_offset_ms (valori unici della v0.2) finiscono nel profilo attivo e
## nella frequenza attuale: così il vecchio wizard e i vecchi slider restano coerenti col modello.
func set_value(key: String, value: Variant) -> void:
	match key:
		"audio_offset_ms":
			set_device_audio_offset(float(value))
			return
		"visual_offset_ms":
			set_visual_offset(float(value))
			return
		"audio_output_device":
			audio_output_device = str(value)
			_apply_audio_output_device()
			refresh_audio_profile(false)
	set(key, value)
	if key == "fullscreen":
		_apply_fullscreen()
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
	s.scoring_mode = scoring_mode as PlaySettings.ScoringMode
	s.keep_pitch = keep_pitch
	s.audio_offset_ms = device_audio_offset_ms()
	s.visual_offset_ms = visual_offset_now_ms()
	s.map_offset_ms = map_offset(osu_path)
	s.mp3_offset_ms = mp3_offset_ms
	s.random_seed = randi()
	return s


# ------------------------------------------------------------------ offset a 3 livelli e audio

## Modello degli offset costruito dalle chiavi salvate (copia: modificarla non salva nulla).
func offset_config() -> OffsetConfig:
	return OffsetConfig.from_dict({
		"active_profile": audio_profile,
		"profile_offsets": audio_profile_offsets,
		"device_profiles": audio_device_profiles,
		"visual_offsets": visual_offsets_by_hz,
		"mp3_offset_ms": mp3_offset_ms,
	})


## Salva un OffsetConfig nelle chiavi (e aggiorna le copie di comodo), poi avvisa con key.
func store_offset_config(c: OffsetConfig, key: String = "offsets", save: bool = true) -> void:
	audio_profile = c.active_profile
	audio_profile_offsets = c.profile_offsets.duplicate()
	audio_device_profiles = c.device_profiles.duplicate()
	visual_offsets_by_hz = c.visual_offsets.duplicate()
	mp3_offset_ms = c.mp3_offset_ms
	offset_model_version = OffsetConfig.VERSION
	audio_offset_ms = c.audio_offset_ms()
	visual_offset_ms = c.visual_offset_ms(current_refresh_hz())
	if save:
		save_settings()
	changed.emit(key)


## Offset audio del profilo attivo (ms reali).
func device_audio_offset_ms() -> float:
	return float(audio_profile_offsets.get(audio_profile, 0.0))


## Offset visivo per la frequenza attuale dello schermo (ms reali).
func visual_offset_now_ms() -> float:
	return offset_config().visual_offset_ms(current_refresh_hz())


## Imposta l'offset audio di un profilo ("" = attivo).
func set_device_audio_offset(ms: float, profile: String = "") -> void:
	var c: OffsetConfig = offset_config()
	c.set_audio_offset_ms(ms, profile)
	store_offset_config(c, "audio_offset_ms")


## Prima misura del ritardo su Android: l'offset trovato a mano lo comprendeva, quindi va tolto una volta.
func adopt_measured_latency(ms: float) -> void:
	if audio_profile in latency_free_profiles:
		return
	latency_free_profiles.append(audio_profile)
	set_device_audio_offset(OffsetConfig.without_latency(device_audio_offset_ms(), ms))


## Sposta l'offset audio dello scarto medio di una partita (ms reali). Restituisce quello nuovo.
func shift_device_audio_offset(mean_ms: float) -> float:
	set_device_audio_offset(clampf(roundf(device_audio_offset_ms() + mean_ms), -CalibrationFlow.AUDIO_RANGE_MS, CalibrationFlow.AUDIO_RANGE_MS))
	return device_audio_offset_ms()


## Imposta l'offset visivo per una frequenza (≤ 0 = frequenza attuale).
func set_visual_offset(ms: float, hz: float = 0.0) -> void:
	var c: OffsetConfig = offset_config()
	c.set_visual_offset_ms(ms, hz if hz > 0.0 else current_refresh_hz())
	store_offset_config(c, "visual_offset_ms")


## Sceglie a mano il profilo attivo. Su PC ricorda anche "questo dispositivo usa questo profilo".
func set_active_audio_profile(id: String) -> void:
	var c: OffsetConfig = offset_config()
	c.set_active_profile(id)
	if not OS.has_feature("mobile"):
		c.assign_device(AudioServer.output_device, c.active_profile)
	store_offset_config(c, "audio_profile")


## PC: attiva il profilo associato al dispositivo d'uscita attuale (o ipotizzato dal nome).
## Su Android non fa nulla: il profilo lo sceglie l'utente (rilevamento automatico: in futuro).
## Restituisce il profilo attivo.
func refresh_audio_profile(emit_change: bool = true) -> String:
	if OS.has_feature("mobile") or DisplayServer.get_name() == "headless":
		return audio_profile
	var c: OffsetConfig = offset_config()
	var before: String = c.active_profile
	c.select_for_device(AudioServer.output_device)
	if c.active_profile != before or not audio_device_profiles.has(AudioServer.output_device):
		store_offset_config(c, "audio_profile")
	elif emit_change:
		changed.emit("audio_profile")
	return audio_profile


## Frequenza dello schermo attuale (Hz); 60 se sconosciuta.
func current_refresh_hz() -> float:
	if DisplayServer.get_name() == "headless":
		return 60.0
	var hz: float = DisplayServer.screen_get_refresh_rate()
	return hz if hz > 0.0 else 60.0


## Copia nel SongClock tutti gli offset per la mappa indicata ("" = nessun offset di mappa).
func apply_offsets_to(clock: SongClock, osu_path: String) -> void:
	clock.configure_offsets(device_audio_offset_ms(), visual_offset_now_ms(),
			map_offset(osu_path) if osu_path != "" else 0.0, mp3_offset_ms)


## Migrazione v0.2 → modello a 3 livelli (una volta sola): il vecchio offset audio va nel
## profilo attivo, il vecchio offset visivo nella frequenza attuale.
func _migrate_offsets() -> void:
	if offset_model_version >= OffsetConfig.VERSION:
		audio_offset_ms = device_audio_offset_ms()
		visual_offset_ms = visual_offset_now_ms()
		return
	var c: OffsetConfig = OffsetConfig.migrated_from_legacy(audio_offset_ms, visual_offset_ms,
			current_refresh_hz(), audio_profile)
	c.mp3_offset_ms = mp3_offset_ms
	# senza file salvato (primo avvio) non serve scrivere nulla
	store_offset_config(c, "offsets", FileAccess.file_exists(PATH))


func _apply_fullscreen() -> void:
	if not FullscreenPolicy.can_apply(OS.has_feature("mobile"), DisplayServer.get_name(), OS.get_cmdline_user_args()):
		return
	var current: DisplayServer.WindowMode = DisplayServer.window_get_mode()
	if not FullscreenPolicy.is_fullscreen(current):
		set_meta(META_WINDOW_BEFORE, current)
	var before: DisplayServer.WindowMode = get_meta(META_WINDOW_BEFORE, DisplayServer.WINDOW_MODE_WINDOWED)
	var target: DisplayServer.WindowMode = FullscreenPolicy.target_mode(fullscreen, current, before)
	if target != current:
		DisplayServer.window_set_mode(target)


func _apply_audio_output_device() -> void:
	if audio_output_device == "" or DisplayServer.get_name() == "headless":
		return
	if audio_output_device in AudioServer.get_output_device_list():
		AudioServer.output_device = audio_output_device
