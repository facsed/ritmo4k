## v0.7: OD e HP scelti dal giocatore prima della partita (pannello "Precisione e vita").
## Logica pura: limiti, passi, valore BASE effettivo, tag "OD 8,5" dei punteggi.
##
## Regole (decise per la v0.7):
## - l'override SOSTITUISCE il valore base della mappa; FACILE/DURO agiscono sopra come sempre
##   (le finestre le calcolano ManiaHitWindows/TaikoHitWindows partendo dal nuovo valore base);
## - la BeatmapData della libreria non si tocca mai: gli override si scrivono sulla COPIA
##   creata da ModSystem.apply_to_beatmap (vedi apply_overrides);
## - -1 (qualsiasi valore negativo) = "usa il valore della mappa";
## - l'OD finisce nel punteggio (tag e filtro della classifica), l'HP no.
class_name DifficultyResolver
extends RefCounted

const OD_MIN := 0.0
## 4K: si può andare oltre 10 (finestre più strette di quelle di qualsiasi mappa). A OD 15 la
## finestra MAX moderna vale ancora ~8 ms, quindi tutte le finestre restano positive.
const OD_MAX_MANIA := 15.0
## Tamburo: le formule delle finestre sono definite solo fino a 10 (oltre, BUONO e MISS si
## avvicinerebbero troppo a OTTIMO), quindi il limite resta quello delle mappe.
const OD_MAX_TAIKO := 10.0
const HP_MIN := 0.0
const HP_MAX := 10.0
## Passo di un tocco su −/+ e passo fine (Maiusc o pressione prolungata).
const STEP := 0.5
const FINE_STEP := 0.1
## Sotto questa differenza due OD sono "lo stesso" (i valori sono salvati a 1 decimale).
const SAME_EPSILON := 0.05


## OD massimo per la modalità (BeatmapData.Mode).
static func od_max(mode: int) -> float:
	return OD_MAX_TAIKO if mode == BeatmapData.Mode.TAIKO else OD_MAX_MANIA


## OD limitato all'intervallo della modalità e arrotondato a un decimale.
static func clamp_od(v: float, mode: int) -> float:
	return snappedf(clampf(v, OD_MIN, od_max(mode)), FINE_STEP)


## HP limitato a 0..10 e arrotondato a un decimale.
static func clamp_hp(v: float) -> float:
	return snappedf(clampf(v, HP_MIN, HP_MAX), FINE_STEP)


## Un passo dello stepper: steps = +1 / -1 (anche di più), fine = passo 0,1 invece di 0,5.
static func step_od(current: float, steps: int, fine: bool, mode: int) -> float:
	return clamp_od(current + steps * (FINE_STEP if fine else STEP), mode)


static func step_hp(current: float, steps: int, fine: bool) -> float:
	return clamp_hp(current + steps * (FINE_STEP if fine else STEP))


## OD BASE con cui si gioca: l'override (limitato) se c'è, altrimenti quello della mappa.
## È il valore prima di FACILE/DURO, lo stesso che si salva nel punteggio come od_used.
static func effective_od(map_od: float, od_override: float, mode: int) -> float:
	if od_override >= 0.0:
		return clamp_od(od_override, mode)
	return map_od


static func effective_hp(map_hp: float, hp_override: float) -> float:
	if hp_override >= 0.0:
		return clamp_hp(hp_override)
	return map_hp


## True se il valore usato è diverso da quello della mappa (valori negativi = non salvato).
## Così un override uguale al valore della mappa non genera un tag inutile.
static func is_custom(map_value: float, used: float) -> bool:
	if used < 0.0:
		return false
	return not same_value(used, map_value)


## True se due valori di OD/HP sono "lo stesso" (differenza ≤ 0,05). Il piccolo margine in più
## evita che 7,3 contro 7,25 (mappa con due decimali, punteggio arrotondato) risulti diverso
## per un errore di virgola mobile.
static func same_value(a: float, b: float) -> bool:
	return absf(a - b) <= SAME_EPSILON + 1e-4


## Tag del punteggio: "OD 8,5" (virgola italiana, un decimale) se l'OD era personalizzato,
## altrimenti "" (i punteggi all'OD della mappa non portano tag, come il rate 1,00×).
static func format_od_badge(od_used: float, custom: bool) -> String:
	if not custom or od_used < 0.0:
		return ""
	# Arrotondamento fatto da noi (come UiFormat.decimal, che sta nella UI e qui non si usa):
	# "%.1f" arrotonda le metà esatte in modo diverso tra Windows e Linux/Android.
	var r: float = roundf(od_used * 10.0) / 10.0
	return "OD " + ("%.1f" % r).replace(".", ",")


## Scrive gli override sulla copia della mappa che si sta per giocare. Da chiamare SOLO su una
## copia (ModSystem.apply_to_beatmap lo fa subito dopo duplicate_beatmap()).
static func apply_overrides(copy: BeatmapData, s: PlaySettings) -> void:
	if copy == null or s == null:
		return
	copy.overall_difficulty = effective_od(copy.overall_difficulty, s.od_override, int(copy.mode))
	copy.hp_drain = effective_hp(copy.hp_drain, s.hp_override)


## True se le impostazioni contengono almeno un override.
static func has_overrides(s: PlaySettings) -> bool:
	return s != null and (s.od_override >= 0.0 or s.hp_override >= 0.0)


## Riempie i campi OD/HP del risultato. map_od / map_hp: valori ORIGINALI della mappa
## (per decidere se l'OD era personalizzato); played: la copia giocata (con gli override).
static func fill_result(r: PlayResult, map_od: float, played_od: float, played_hp: float) -> void:
	if r == null:
		return
	r.od_used = snappedf(played_od, FINE_STEP)
	r.od_custom = is_custom(map_od, r.od_used)
	r.hp_used = snappedf(played_hp, FINE_STEP)


## OD "di confronto" di un punteggio: i punteggi v0.6 (od_used < 0) valgono come giocati
## all'OD standard della mappa.
static func comparable_od(od_used: float, map_od: float) -> float:
	return od_used if od_used >= 0.0 else map_od
