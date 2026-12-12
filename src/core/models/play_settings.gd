## Tutto ciò che serve per avviare una partita: mod, rate, velocità, offset, pratica.
## Lo crea la UI (Song Select) e lo legge il gameplay. CONTRATTO CONGELATO.
class_name PlaySettings
extends RefCounted

enum ScoringMode {
	CLASSIC,  ## stile ScoreV1 (nota lunga = un solo giudizio combinato)
	MODERN,   ## stile ScoreV2/lazer (testa e coda giudicate separatamente)
}

## Mod attive (valori di ModId.Id).
var mods: Array[int] = []
## Rate personalizzato 0.50..2.00 (moltiplicato per quello delle mod HT/DT, vedi ModSystem.effective_rate()).
var custom_rate: float = 1.0
## Mantieni l'intonazione quando il rate != 1 (AudioEffectPitchShift).
var keep_pitch: bool = false
## Velocità di scorrimento 4K, scala 1..40 (vedi ManiaPlayfield per la formula del tempo a schermo).
var scroll_speed: float = 20.0
## Moltiplicatore di scorrimento del Tamburo.
var taiko_scroll_multiplier: float = 1.0
var scoring_mode: ScoringMode = ScoringMode.MODERN
## Seed per la mod RANDOM (deterministico nei test).
var random_seed: int = 0

## Offset (modello a 3 livelli, formule in SongClock e OffsetConfig). Positivi = le note vengono
## giudicate/mostrate più tardi.
## Profilo del dispositivo audio attivo, ms REALI (moltiplicato per il rate).
var audio_offset_ms: float = 0.0
## Offset visivo della frequenza dello schermo, ms REALI (moltiplicato per il rate).
var visual_offset_ms: float = 0.0
## Offset della mappa, ms di BRANO (NON moltiplicato per il rate).
var map_offset_ms: float = 0.0
## Offset aggiuntivo per i file .mp3, ms di brano (non scalato; usato solo se l'audio è mp3).
var mp3_offset_ms: float = 0.0

## Modalità pratica: sezione A-B in loop (ms), -1 = disattivata. Il punteggio non si salva.
var practice: bool = false
var loop_start_ms: int = -1
var loop_end_ms: int = -1

## v0.7: OD e HP scelti dal giocatore nel Song Select (pannello "Precisione e vita").
## -1 = usa il valore della mappa. Sostituiscono il valore BASE della mappa (BeatmapData resta
## intatto: si applicano alla copia di ModSystem.apply_to_beatmap); FACILE/DURO agiscono sopra.
## Si azzerano al cambio di mappa. L'OD finisce nel punteggio (tag "OD 8,5"), l'HP no.
var od_override: float = -1.0
var hp_override: float = -1.0


func has_mod(id: int) -> bool:
	return id in mods


func toggle_mod(id: int) -> void:
	if id in mods:
		mods.erase(id)
	else:
		mods.append(id)


func duplicate_settings() -> PlaySettings:
	var s := PlaySettings.new()
	for p in get_property_list():
		if p["usage"] & PROPERTY_USAGE_SCRIPT_VARIABLE:
			var v: Variant = get(p["name"])
			s.set(p["name"], v.duplicate() if v is Array else v)
	return s
