## Regole dei modificatori: definizioni per la UI, moltiplicatori, rate, trasformazioni della mappa.
## Interfaccia CONGELATA (definitions, definition, is_compatible, effective_rate, changes_pitch,
## score_multiplier, apply_to_beatmap). Proprietario: Agent A.
##
## Moltiplicatori di punteggio (verificati su ppy/osu ManiaLegacyScoreSimulator.cs, osu-wiki ScoreV1/osu!mania):
##   solo le mod che facilitano riducono il punteggio: FACILE, IMMORTALE, LENTO, GRAVE ×0,5
##       (IMMORTALE ×1,0 in MODERN, come con ScoreV2). Le mod che rendono più difficile valgono ×1,0.
## VELOCITÀ COSTANTE è solo visiva: non tocca la mappa (la applica il playfield).
class_name ModSystem
extends RefCounted

const RATE_MIN := 0.5
const RATE_MAX := 2.0
const RATE_DOUBLE := 1.5
const RATE_HALF := 0.75

## COMPARSA: copertura dall'alto che cresce con la combo (20% -> 70% a 500 di combo, docs/SPEC.md).
const FADE_IN_MIN_COVERAGE := 0.2
const FADE_IN_MAX_COVERAGE := 0.7
const FADE_IN_FULL_COMBO := 500

## INVERSO: le note lunghe create si accorciano di 1/4 di beat (al massimo metà dello spazio,
## come ppy/osu ManiaModInvert) e sotto 1/8 di beat diventano note singole (soglia della specifica).
const INVERT_GAP_BEATS := 0.25
const INVERT_MIN_LN_BEATS := 0.125


## Definizioni per la UI. Ogni voce: { id, acronym, name, description, multiplier, incompatible: Array[int] }.
## I nomi sono italiani e originali (niente nomi di altri giochi).
static func definitions() -> Array[Dictionary]:
	return [
		{"id": ModId.Id.EASY, "acronym": "FA", "name": "Facile", "description": "Finestre di giudizio più larghe.", "multiplier": 0.5, "incompatible": [ModId.Id.HARD]},
		{"id": ModId.Id.NO_FAIL, "acronym": "IM", "name": "Immortale", "description": "Non si fallisce mai.", "multiplier": 0.5, "incompatible": [ModId.Id.SUDDEN_DEATH, ModId.Id.PERFECT_ONLY, ModId.Id.AUTOPLAY]},
		{"id": ModId.Id.HALF_TIME, "acronym": "LE", "name": "Lento", "description": "Canzone a 0,75×.", "multiplier": 0.5, "incompatible": [ModId.Id.DOUBLE_TIME, ModId.Id.NIGHTCORE, ModId.Id.DAYCORE]},
		{"id": ModId.Id.DAYCORE, "acronym": "GR", "name": "Grave", "description": "0,75× con tono abbassato.", "multiplier": 0.5, "incompatible": [ModId.Id.DOUBLE_TIME, ModId.Id.NIGHTCORE, ModId.Id.HALF_TIME]},
		{"id": ModId.Id.HARD, "acronym": "DU", "name": "Duro", "description": "Finestre di giudizio più strette.", "multiplier": 1.0, "incompatible": [ModId.Id.EASY]},
		{"id": ModId.Id.SUDDEN_DEATH, "acronym": "MI", "name": "Morte improvvisa", "description": "Un errore e la partita finisce.", "multiplier": 1.0, "incompatible": [ModId.Id.NO_FAIL, ModId.Id.PERFECT_ONLY, ModId.Id.AUTOPLAY]},
		{"id": ModId.Id.PERFECT_ONLY, "acronym": "PE", "name": "Perfezione", "description": "Solo giudizi massimi, altrimenti fallisci.", "multiplier": 1.0, "incompatible": [ModId.Id.NO_FAIL, ModId.Id.SUDDEN_DEATH, ModId.Id.AUTOPLAY]},
		{"id": ModId.Id.DOUBLE_TIME, "acronym": "VE", "name": "Veloce", "description": "Canzone a 1,5×.", "multiplier": 1.0, "incompatible": [ModId.Id.HALF_TIME, ModId.Id.DAYCORE, ModId.Id.NIGHTCORE]},
		{"id": ModId.Id.NIGHTCORE, "acronym": "AC", "name": "Acuto", "description": "1,5× con tono alzato.", "multiplier": 1.0, "incompatible": [ModId.Id.HALF_TIME, ModId.Id.DAYCORE, ModId.Id.DOUBLE_TIME]},
		{"id": ModId.Id.HIDDEN, "acronym": "NA", "name": "Nascosto", "description": "Le note spariscono vicino alla linea.", "multiplier": 1.0, "incompatible": [ModId.Id.FADE_IN, ModId.Id.FLASHLIGHT]},
		{"id": ModId.Id.FADE_IN, "acronym": "CO", "name": "Comparsa", "description": "Le note appaiono tardi (copertura dall'alto che cresce con la combo).", "multiplier": 1.0, "incompatible": [ModId.Id.HIDDEN, ModId.Id.FLASHLIGHT]},
		{"id": ModId.Id.FLASHLIGHT, "acronym": "TO", "name": "Torcia", "description": "Si vede solo una parte del campo.", "multiplier": 1.0, "incompatible": [ModId.Id.HIDDEN, ModId.Id.FADE_IN]},
		{"id": ModId.Id.MIRROR, "acronym": "SP", "name": "Specchio", "description": "Colonne invertite.", "multiplier": 1.0, "incompatible": [ModId.Id.RANDOM]},
		{"id": ModId.Id.RANDOM, "acronym": "CA", "name": "Caso", "description": "Colonne mescolate a caso.", "multiplier": 1.0, "incompatible": [ModId.Id.MIRROR]},
		{"id": ModId.Id.HOLD_OFF, "acronym": "SL", "name": "Senza lunghe", "description": "Le note lunghe diventano singole.", "multiplier": 1.0, "incompatible": [ModId.Id.INVERT]},
		{"id": ModId.Id.INVERT, "acronym": "IN", "name": "Inverso", "description": "Gli spazi diventano note lunghe.", "multiplier": 1.0, "incompatible": [ModId.Id.HOLD_OFF]},
		{"id": ModId.Id.CONSTANT_SPEED, "acronym": "VC", "name": "Velocità costante", "description": "Ignora i cambi di velocità della mappa.", "multiplier": 1.0, "incompatible": []},
		{"id": ModId.Id.AUTOPLAY, "acronym": "AU", "name": "Automatico", "description": "Gioca da solo. Punteggio non salvato.", "multiplier": 1.0, "incompatible": [ModId.Id.NO_FAIL, ModId.Id.SUDDEN_DEATH, ModId.Id.PERFECT_ONLY]},
	]


## Indice per id costruito una volta sola: definition() è chiamata dal punteggio a ogni giudizio
## e ricreare l'elenco sarebbe un'allocazione per nota. Voci in sola lettura perché condivise.
static var _by_id: Dictionary = _build_index()
const _EMPTY: Dictionary = {}


static func _build_index() -> Dictionary:
	var index: Dictionary = {}
	for d in definitions():
		d.make_read_only()
		index[d["id"]] = d
	index.make_read_only()
	return index


static func definition(id: int) -> Dictionary:
	return _by_id.get(id, _EMPTY)


## True se id si può aggiungere alle mod attive (controlla l'incompatibilità in entrambi i versi).
static func is_compatible(active: Array[int], id: int) -> bool:
	var d: Dictionary = definition(id)
	for m in active:
		if m == id:
			continue
		if m in d.get("incompatible", []):
			return false
		if id in definition(m).get("incompatible", []):
			return false
	return true


## Rate finale = rate delle mod (0,75 / 1,5) × custom_rate, limitato a 0,5..2,0.
static func effective_rate(s: PlaySettings) -> float:
	if s == null:
		return 1.0
	var r: float = s.custom_rate
	if s.has_mod(ModId.Id.DOUBLE_TIME) or s.has_mod(ModId.Id.NIGHTCORE):
		r *= RATE_DOUBLE
	elif s.has_mod(ModId.Id.HALF_TIME) or s.has_mod(ModId.Id.DAYCORE):
		r *= RATE_HALF
	return clampf(r, RATE_MIN, RATE_MAX)


## True se l'audio deve cambiare intonazione insieme alla velocità.
static func changes_pitch(s: PlaySettings) -> bool:
	if s.has_mod(ModId.Id.NIGHTCORE) or s.has_mod(ModId.Id.DAYCORE):
		return true
	return not s.keep_pitch


static func score_multiplier(s: PlaySettings) -> float:
	if s == null:
		return 1.0
	var m: float = 1.0

	for id in s.mods:
		m *= mod_multiplier(id, s.scoring_mode)
	return m


## Moltiplicatore di una singola mod: è quello mostrato nel pannello e usato nel punteggio.
static func mod_multiplier(id: int, scoring: PlaySettings.ScoringMode) -> float:
	# MODERN: IMMORTALE non dimezza (come ScoreV2, ManiaLegacyScoreSimulator)
	if id == ModId.Id.NO_FAIL and scoring == PlaySettings.ScoringMode.MODERN:
		return 1.0
	return float(definition(id).get("multiplier", 1.0))


## COMPARSA: frazione dell'altezza della colonna coperta dall'alto per una certa combo (0..1).
static func fade_in_coverage(combo: int) -> float:
	var t: float = clampf(float(combo) / FADE_IN_FULL_COMBO, 0.0, 1.0)
	return lerpf(FADE_IN_MIN_COVERAGE, FADE_IN_MAX_COVERAGE, t)


## True se la mod cambia solo la grafica (il playfield la applica, la mappa resta uguale).
static func is_visual_only(id: int) -> bool:
	return id in [ModId.Id.HIDDEN, ModId.Id.FADE_IN, ModId.Id.FLASHLIGHT, ModId.Id.CONSTANT_SPEED]


## Applica le mod che cambiano gli oggetti (SPECCHIO, CASO, SENZA LUNGHE, INVERSO).
## Restituisce sempre una COPIA.
static func apply_to_beatmap(b: BeatmapData, s: PlaySettings) -> BeatmapData:
	var out: BeatmapData = b.duplicate_beatmap()
	if s == null:
		return out
	if s.od_override >= 0.0:
		out.overall_difficulty = clampf(s.od_override, 0.0, 10.0)
	if s.hp_override >= 0.0:
		out.hp_drain = clampf(s.hp_override, 0.0, 10.0)
	var keys: int = b.key_count()
	if s.has_mod(ModId.Id.MIRROR):
		for o in out.hit_objects:
			o.column = keys - 1 - o.column
	if s.has_mod(ModId.Id.RANDOM):
		var perm: Array[int] = random_permutation(keys, s.random_seed)
		for o in out.hit_objects:
			o.column = perm[o.column]
	if s.has_mod(ModId.Id.HOLD_OFF):
		for o in out.hit_objects:
			if o.kind == HitObjectData.Kind.HOLD:
				o.kind = HitObjectData.Kind.NOTE
				o.end_time_ms = -1
	elif s.has_mod(ModId.Id.INVERT):
		_apply_invert(out)
	out.sort_and_reindex()
	return out


## Permutazione delle colonne per CASO (Fisher-Yates con seed fisso: deterministica).
static func random_permutation(keys: int, seed_value: int) -> Array[int]:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var perm: Array[int] = []
	for c in keys:
		perm.append(c)
	for i in range(keys - 1, 0, -1):
		var j: int = rng.randi_range(0, i)
		var tmp: int = perm[i]
		perm[i] = perm[j]
		perm[j] = tmp
	return perm


## INVERSO: in ogni colonna ogni nota diventa una nota lunga che arriva fino alla nota successiva,
## meno 1/4 di beat (al massimo metà dello spazio). Se la nota lunga verrebbe più corta di 1/8 di beat
## (al BPM del punto in cui finisce) resta una nota singola. L'ultima nota di ogni colonna resta singola.
## Le pause spariscono (come in ppy/osu).
static func _apply_invert(b: BeatmapData) -> void:
	var by_col: Dictionary = {}
	for o in b.hit_objects:
		if not by_col.has(o.column):
			by_col[o.column] = []
		by_col[o.column].append(o.time_ms)
	var result: Array[HitObjectData] = []
	for c in by_col:
		var times: Array = by_col[c]
		times.sort()
		for i in times.size():
			var o := HitObjectData.new()
			o.column = c
			o.time_ms = times[i]
			o.kind = HitObjectData.Kind.NOTE
			if i + 1 < times.size():
				var next_t: int = times[i + 1]
				var gap: float = next_t - times[i]
				var beat: float = 60000.0 / b.bpm_at(next_t)
				var dur: float = maxf(gap / 2.0, gap - beat * INVERT_GAP_BEATS)
				if dur >= beat * INVERT_MIN_LN_BEATS:
					o.kind = HitObjectData.Kind.HOLD
					o.end_time_ms = times[i] + roundi(dur)
			result.append(o)
	b.hit_objects = result
	b.breaks.clear()
