## Modello degli offset a 3 livelli (logica pura, testata in tests/unit/core/test_offset_config.gd).
##
## Il ritardo che il giocatore percepisce ha cause diverse, che cambiano in momenti diversi:
##  1. PROFILO DEL DISPOSITIVO AUDIO (ms REALI): quanto arriva tardi il suono dalle casse, dalle
##     cuffie con filo o (molto di più) dalle cuffie Bluetooth, più la latenza media del tocco.
##     Cambia quando cambi dispositivo: per questo ce n'è uno per profilo.
##  2. OFFSET VISIVO (ms REALI): quanto arriva tardi l'immagine (coda di presentazione, vsync).
##     Dipende dalla frequenza dello schermo: uno per frequenza (60, 90, 120, 144 Hz...).
##  3. OFFSET DELLA MAPPA (ms DI BRANO): errori di timing del file .osu. NON si moltiplica per il
##     rate: se la mappa è sfasata di 10 ms lo è a qualsiasi velocità. Si aggiunge mp3_offset_ms
##     (globale, default 0) per i file .mp3 tarati su decoder che non tolgono il ritardo
##     dell'encoder (Godot usa minimp3 in modalità gapless, quindi di solito serve 0).
##
## FORMULE (applicate da SongClock; "audio filtrato" = uscita del ClockSmoother, ms di brano):
##   tempo di giudizio = audio filtrato − offset_dispositivo × rate − offset_mappa − (mp3 ? mp3_offset : 0)
##   tempo visivo      = tempo di giudizio − offset_visivo × rate
## Convenzione (invariata dalla v0.2): POSITIVO = giudizi/note PIÙ TARDI. Esempio: tocchi
## sistematicamente 30 ms in ritardo (scarto medio +30) → aumenta l'offset di 30 e i tuoi tocchi
## tornano in orario. Gli offset in ms reali diventano ms di brano moltiplicati per il rate
## (a 1,5× un ritardo di 20 ms reali copre 30 ms di brano).
##
## Persistenza: to_dict()/from_dict() (le chiavi stanno nell'autoload Settings).
class_name OffsetConfig
extends RefCounted

const PROFILE_SPEAKERS := "speakers"
const PROFILE_WIRED := "wired"
const PROFILE_BLUETOOTH := "bluetooth"
const PROFILE_CUSTOM := "custom"
## Profili in ordine di presentazione.
const PROFILE_IDS: Array[String] = [PROFILE_SPEAKERS, PROFILE_WIRED, PROFILE_BLUETOOTH, PROFILE_CUSTOM]
const PROFILE_LABELS: Dictionary = {
	PROFILE_SPEAKERS: "Altoparlanti",
	PROFILE_WIRED: "Cuffie con filo",
	PROFILE_BLUETOOTH: "Bluetooth",
	PROFILE_CUSTOM: "Personalizzato",
}
const DEFAULT_PROFILE := PROFILE_SPEAKERS
## Frequenze tipiche degli schermi: una frequenza misurata (59,94) va alla più vicina (60).
const STANDARD_REFRESH_RATES: Array[int] = [30, 48, 50, 60, 72, 75, 90, 100, 120, 144, 165, 175, 180, 200, 240, 360]
## Versione del modello salvato (0 = vecchi audio_offset_ms/visual_offset_ms singoli).
const VERSION := 1

## Profilo audio in uso.
var active_profile: String = DEFAULT_PROFILE
## Offset audio per profilo: id profilo -> ms reali.
var profile_offsets: Dictionary = {}
## PC: nome del dispositivo d'uscita (AudioServer.output_device) -> id profilo.
var device_profiles: Dictionary = {}
## Offset visivo per frequenza: Hz (int) -> ms reali.
var visual_offsets: Dictionary = {}
## Offset aggiuntivo dei file .mp3 (ms di brano, non scalato col rate).
var mp3_offset_ms: float = 0.0


# ------------------------------------------------------------------ profilo audio

static func is_valid_profile(id: String) -> bool:
	return id in PROFILE_IDS


static func profile_label(id: String) -> String:
	return str(PROFILE_LABELS.get(id, id))


## Offset audio (ms reali) di un profilo; "" = profilo attivo.
func audio_offset_ms(profile: String = "") -> float:
	var id: String = profile if profile != "" else active_profile
	return float(profile_offsets.get(id, 0.0))


func set_audio_offset_ms(ms: float, profile: String = "") -> void:
	var id: String = profile if profile != "" else active_profile
	if is_valid_profile(id):
		profile_offsets[id] = ms


## Offset già salvato quando il ritardo dell'uscita comincia a essere tolto da solo: ne resta solo la
## parte che il ritardo misurato non copre, così il totale non cambia. Chi era a 0 resta a 0.
static func without_latency(saved_ms: float, latency_ms: float) -> float:
	return roundf(saved_ms - latency_ms) if saved_ms != 0.0 else 0.0


func set_active_profile(id: String) -> void:
	if is_valid_profile(id):
		active_profile = id


## Profilo associato a un dispositivo: quello memorizzato, altrimenti un'ipotesi dal nome.
func profile_for_device(device_name: String) -> String:
	var id: String = str(device_profiles.get(device_name, ""))
	return id if is_valid_profile(id) else guess_profile(device_name)


## Memorizza "questo dispositivo usa questo profilo" (PC).
func assign_device(device_name: String, profile: String) -> void:
	if device_name != "" and is_valid_profile(profile):
		device_profiles[device_name] = profile


## PC: attiva il profilo del dispositivo d'uscita e lo memorizza. Restituisce il profilo.
func select_for_device(device_name: String) -> String:
	var id: String = profile_for_device(device_name)
	active_profile = id
	assign_device(device_name, id)
	return id


## Ipotesi dal nome del dispositivo (Windows: "Cuffie (WH-1000XM4 Stereo)", "Speakers (Realtek...)").
## Solo un punto di partenza: l'utente può sempre cambiare l'associazione.
static func guess_profile(device_name: String) -> String:
	var n: String = device_name.to_lower()
	for k in ["bluetooth", "hands-free", "handsfree", "airpods", "buds", "a2dp", " bt ", "(bt", "wh-", "wf-"]:
		if k in n:
			return PROFILE_BLUETOOTH
	for k in ["headphone", "headset", "cuffie", "auricolar", "earphone"]:
		if k in n:
			return PROFILE_WIRED
	return PROFILE_SPEAKERS


# ------------------------------------------------------------------ offset visivo

## Frequenza standard più vicina (59,94 → 60). ≤ 0 (sconosciuta) → 60.
static func refresh_bucket(hz: float) -> int:
	if hz <= 0.0:
		return 60
	var best: int = STANDARD_REFRESH_RATES[0]
	for r in STANDARD_REFRESH_RATES:
		if absf(float(r) - hz) < absf(float(best) - hz):
			best = r
	# frequenze molto lontane da quelle note (es. 85 Hz) restano se stesse
	return best if absf(float(best) - hz) <= 2.0 else roundi(hz)


## Offset visivo (ms reali) per una frequenza: quello salvato per quella frequenza, altrimenti
## quello della frequenza salvata più vicina (meglio di 0 se hai calibrato solo a 60 Hz), altrimenti 0.
func visual_offset_ms(hz: float) -> float:
	var bucket: int = refresh_bucket(hz)
	if visual_offsets.has(bucket):
		return float(visual_offsets[bucket])
	var best_key: int = -1
	for k in visual_offsets:
		if best_key < 0 or absi(int(k) - bucket) < absi(best_key - bucket):
			best_key = int(k)
	return float(visual_offsets[best_key]) if best_key >= 0 else 0.0


func set_visual_offset_ms(ms: float, hz: float) -> void:
	visual_offsets[refresh_bucket(hz)] = ms


## true se per questa frequenza esiste un valore salvato (non preso dalla frequenza vicina).
func has_visual_offset_for(hz: float) -> bool:
	return visual_offsets.has(refresh_bucket(hz))


# ------------------------------------------------------------------ formule (vedi testa del file)

## Offset totale da sottrarre all'audio filtrato per avere il tempo di giudizio (ms di brano).
static func judge_offset_song_ms(device_ms: float, rate: float, map_ms: float, is_mp3: bool, mp3_ms: float) -> float:
	return device_ms * rate + map_ms + (mp3_ms if is_mp3 else 0.0)


static func judge_time_ms(filtered_audio_ms: float, device_ms: float, rate: float, map_ms: float,
		is_mp3: bool, mp3_ms: float) -> float:
	return filtered_audio_ms - judge_offset_song_ms(device_ms, rate, map_ms, is_mp3, mp3_ms)


static func visual_time_ms(judge_ms: float, visual_ms: float, rate: float) -> float:
	return judge_ms - visual_ms * rate


## Nuovo offset della mappa dopo "applica scarto medio" (Risultati). Lo scarto medio degli
## HitEvent è in ms REALI (già diviso per il rate), l'offset della mappa in ms di BRANO:
## a rate r uno scarto di m ms reali corrisponde a m × r ms di brano.
static func map_offset_after_mean(current_map_ms: float, mean_offset_real_ms: float, rate: float) -> float:
	return roundf(current_map_ms + mean_offset_real_ms * rate)


# ------------------------------------------------------------------ persistenza

func to_dict() -> Dictionary:
	return {
		"version": VERSION,
		"active_profile": active_profile,
		"profile_offsets": profile_offsets.duplicate(),
		"device_profiles": device_profiles.duplicate(),
		"visual_offsets": visual_offsets.duplicate(),
		"mp3_offset_ms": mp3_offset_ms,
	}


static func from_dict(d: Dictionary) -> OffsetConfig:
	var c := OffsetConfig.new()
	var p: String = str(d.get("active_profile", DEFAULT_PROFILE))
	c.active_profile = p if is_valid_profile(p) else DEFAULT_PROFILE
	var po: Variant = d.get("profile_offsets", {})
	if po is Dictionary:
		for k in po:
			if is_valid_profile(str(k)):
				c.profile_offsets[str(k)] = float(po[k])
	var dp: Variant = d.get("device_profiles", {})
	if dp is Dictionary:
		for k in dp:
			c.assign_device(str(k), str(dp[k]))
	var vo: Variant = d.get("visual_offsets", {})
	if vo is Dictionary:
		for k in vo:
			# le chiavi possono arrivare come int (ConfigFile) o come stringa (JSON)
			c.visual_offsets[int(str(k).to_int())] = float(vo[k])
	c.mp3_offset_ms = float(d.get("mp3_offset_ms", 0.0))
	return c


## Migrazione dalla v0.2: il vecchio offset audio unico va nel profilo attivo, il vecchio offset
## visivo unico nella frequenza dello schermo attuale.
static func migrated_from_legacy(audio_ms: float, visual_ms: float, hz: float, profile: String = DEFAULT_PROFILE) -> OffsetConfig:
	var c := OffsetConfig.new()
	c.set_active_profile(profile)
	if audio_ms != 0.0:
		c.set_audio_offset_ms(audio_ms)
	if visual_ms != 0.0:
		c.set_visual_offset_ms(visual_ms, hz)
	return c
