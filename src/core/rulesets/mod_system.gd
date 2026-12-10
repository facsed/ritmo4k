## Regole dei modificatori: definizioni per la UI, moltiplicatori, rate, trasformazioni della mappa.
## Interfaccia CONGELATA. Versione base dell'Orchestrator; Agent A completa INVERT, FADE_IN ecc.
## e verifica i moltiplicatori (docs/SPEC.md, grafico "I mod di difficoltà...").
class_name ModSystem
extends RefCounted

const RATE_MIN := 0.5
const RATE_MAX := 2.0


## Definizioni per la UI. Ogni voce: { id, acronym, name, description, multiplier_mania,
## multiplier_taiko, modes: Array[int] (BeatmapData.Mode), incompatible: Array[int] }.
## I nomi sono italiani e originali (niente nomi di altri giochi).
static func definitions() -> Array[Dictionary]:
	var M := BeatmapData.Mode.MANIA
	var T := BeatmapData.Mode.TAIKO
	return [
		{"id": ModId.Id.EASY, "acronym": "FA", "name": "Facile", "description": "Finestre di giudizio più larghe.", "multiplier_mania": 0.5, "multiplier_taiko": 0.5, "modes": [M, T], "incompatible": [ModId.Id.HARD]},
		{"id": ModId.Id.NO_FAIL, "acronym": "NF", "name": "Immortale", "description": "Non si fallisce mai.", "multiplier_mania": 0.5, "multiplier_taiko": 0.5, "modes": [M, T], "incompatible": [ModId.Id.SUDDEN_DEATH, ModId.Id.PERFECT_ONLY]},
		{"id": ModId.Id.HALF_TIME, "acronym": "LE", "name": "Lento", "description": "Canzone a 0,75×.", "multiplier_mania": 0.5, "multiplier_taiko": 0.3, "modes": [M, T], "incompatible": [ModId.Id.DOUBLE_TIME, ModId.Id.NIGHTCORE, ModId.Id.DAYCORE]},
		{"id": ModId.Id.DAYCORE, "acronym": "GR", "name": "Grave", "description": "0,75× con tono abbassato.", "multiplier_mania": 0.5, "multiplier_taiko": 0.3, "modes": [M, T], "incompatible": [ModId.Id.DOUBLE_TIME, ModId.Id.NIGHTCORE, ModId.Id.HALF_TIME]},
		{"id": ModId.Id.HARD, "acronym": "DU", "name": "Duro", "description": "Finestre di giudizio più strette.", "multiplier_mania": 1.0, "multiplier_taiko": 1.06, "modes": [M, T], "incompatible": [ModId.Id.EASY]},
		{"id": ModId.Id.SUDDEN_DEATH, "acronym": "MI", "name": "Morte improvvisa", "description": "Un errore e la partita finisce.", "multiplier_mania": 1.0, "multiplier_taiko": 1.0, "modes": [M, T], "incompatible": [ModId.Id.NO_FAIL, ModId.Id.PERFECT_ONLY]},
		{"id": ModId.Id.PERFECT_ONLY, "acronym": "PE", "name": "Perfezione", "description": "Solo giudizi massimi, altrimenti fallisci.", "multiplier_mania": 1.0, "multiplier_taiko": 1.0, "modes": [M, T], "incompatible": [ModId.Id.NO_FAIL, ModId.Id.SUDDEN_DEATH]},
		{"id": ModId.Id.DOUBLE_TIME, "acronym": "VE", "name": "Veloce", "description": "Canzone a 1,5×.", "multiplier_mania": 1.0, "multiplier_taiko": 1.12, "modes": [M, T], "incompatible": [ModId.Id.HALF_TIME, ModId.Id.DAYCORE, ModId.Id.NIGHTCORE]},
		{"id": ModId.Id.NIGHTCORE, "acronym": "AC", "name": "Acuto", "description": "1,5× con tono alzato.", "multiplier_mania": 1.0, "multiplier_taiko": 1.12, "modes": [M, T], "incompatible": [ModId.Id.HALF_TIME, ModId.Id.DAYCORE, ModId.Id.DOUBLE_TIME]},
		{"id": ModId.Id.HIDDEN, "acronym": "NA", "name": "Nascosto", "description": "Le note spariscono vicino alla linea.", "multiplier_mania": 1.0, "multiplier_taiko": 1.06, "modes": [M, T], "incompatible": [ModId.Id.FADE_IN, ModId.Id.FLASHLIGHT]},
		{"id": ModId.Id.FADE_IN, "acronym": "CO", "name": "Comparsa", "description": "Le note appaiono tardi (copertura dall'alto che cresce con la combo).", "multiplier_mania": 1.0, "multiplier_taiko": 1.0, "modes": [M], "incompatible": [ModId.Id.HIDDEN, ModId.Id.FLASHLIGHT]},
		{"id": ModId.Id.FLASHLIGHT, "acronym": "TO", "name": "Torcia", "description": "Si vede solo una parte del campo.", "multiplier_mania": 1.0, "multiplier_taiko": 1.12, "modes": [M, T], "incompatible": [ModId.Id.HIDDEN, ModId.Id.FADE_IN]},
		{"id": ModId.Id.MIRROR, "acronym": "SP", "name": "Specchio", "description": "Colonne invertite.", "multiplier_mania": 1.0, "multiplier_taiko": 1.0, "modes": [M], "incompatible": [ModId.Id.RANDOM]},
		{"id": ModId.Id.RANDOM, "acronym": "CA", "name": "Caso", "description": "Colonne mescolate a caso.", "multiplier_mania": 1.0, "multiplier_taiko": 1.0, "modes": [M], "incompatible": [ModId.Id.MIRROR]},
		{"id": ModId.Id.HOLD_OFF, "acronym": "SL", "name": "Senza lunghe", "description": "Le note lunghe diventano singole.", "multiplier_mania": 0.9, "multiplier_taiko": 1.0, "modes": [M], "incompatible": [ModId.Id.INVERT]},
		{"id": ModId.Id.INVERT, "acronym": "IN", "name": "Inverso", "description": "Gli spazi diventano note lunghe.", "multiplier_mania": 1.0, "multiplier_taiko": 1.0, "modes": [M], "incompatible": [ModId.Id.HOLD_OFF]},
		{"id": ModId.Id.CONSTANT_SPEED, "acronym": "CS", "name": "Velocità costante", "description": "Ignora i cambi di velocità della mappa.", "multiplier_mania": 1.0, "multiplier_taiko": 1.0, "modes": [M, T], "incompatible": []},
		{"id": ModId.Id.AUTOPLAY, "acronym": "AU", "name": "Automatico", "description": "Gioca da solo. Punteggio non salvato.", "multiplier_mania": 1.0, "multiplier_taiko": 1.0, "modes": [M, T], "incompatible": [ModId.Id.NO_FAIL, ModId.Id.SUDDEN_DEATH, ModId.Id.PERFECT_ONLY]},
	]


static func definition(id: int) -> Dictionary:
	for d in definitions():
		if d["id"] == id:
			return d
	return {}


## True se id si può aggiungere alle mod attive.
static func is_compatible(active: Array[int], id: int) -> bool:
	var d: Dictionary = definition(id)
	for m in active:
		if m in d.get("incompatible", []):
			return false
	return true


## Rate finale = rate delle mod (0,75 / 1,5) × custom_rate, limitato a 0,5..2,0.
static func effective_rate(s: PlaySettings) -> float:
	if s == null:
		return 1.0
	var r: float = s.custom_rate
	if s.has_mod(ModId.Id.DOUBLE_TIME) or s.has_mod(ModId.Id.NIGHTCORE):
		r *= 1.5
	elif s.has_mod(ModId.Id.HALF_TIME) or s.has_mod(ModId.Id.DAYCORE):
		r *= 0.75
	return clampf(r, RATE_MIN, RATE_MAX)


## True se l'audio deve cambiare intonazione insieme alla velocità.
static func changes_pitch(s: PlaySettings) -> bool:
	if s.has_mod(ModId.Id.NIGHTCORE) or s.has_mod(ModId.Id.DAYCORE):
		return true
	return not s.keep_pitch


static func score_multiplier(mode: BeatmapData.Mode, s: PlaySettings) -> float:
	if s == null:
		return 1.0
	var key: String = "multiplier_taiko" if mode == BeatmapData.Mode.TAIKO else "multiplier_mania"
	var m: float = 1.0
	for id in s.mods:
		m *= float(definition(id).get(key, 1.0))
	return m


## Applica le mod che cambiano gli oggetti (MIRROR, RANDOM, HOLD_OFF, INVERT).
## Restituisce sempre una COPIA: l'originale resta intatto.
static func apply_to_beatmap(b: BeatmapData, s: PlaySettings) -> BeatmapData:
	var out: BeatmapData = b.duplicate_beatmap()
	if s == null or b.mode != BeatmapData.Mode.MANIA:
		return out
	var keys: int = b.key_count()
	if s.has_mod(ModId.Id.MIRROR):
		for o in out.hit_objects:
			o.column = keys - 1 - o.column
	if s.has_mod(ModId.Id.RANDOM):
		var rng := RandomNumberGenerator.new()
		rng.seed = s.random_seed
		var perm: Array[int] = []
		for c in keys:
			perm.append(c)
		for i in range(keys - 1, 0, -1):
			var j: int = rng.randi_range(0, i)
			var tmp: int = perm[i]
			perm[i] = perm[j]
			perm[j] = tmp
		for o in out.hit_objects:
			o.column = perm[o.column]
	if s.has_mod(ModId.Id.HOLD_OFF):
		for o in out.hit_objects:
			if o.kind == HitObjectData.Kind.HOLD:
				o.kind = HitObjectData.Kind.NOTE
				o.end_time_ms = -1
	# TODO Agent A: INVERT (soglia minima di durata LN 1/8 di beat).
	out.sort_and_reindex()
	return out
