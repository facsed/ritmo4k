## Salute (HP). Interfaccia CONGELATA. Versione base dell'Orchestrator.
## 4K: niente drain passivo, solo i giudizi muovono la barra; lenta rigenerazione mentre
## si tengono note lunghe; 0 = fallito (salvo NO_FAIL).
## Tamburo (Norma): parte da 0, niente drain, si passa con >= 50% alla fine.
## Agent A rifinisce i valori (HPDrainRate) verificando su ppy/osu.
class_name HealthProcessor
extends RefCounted

signal failed_now

var beatmap: BeatmapData
var settings: PlaySettings
## 0..1
var hp: float = 1.0
var failed: bool = false
var _is_taiko: bool = false
var _last_time: float = 0.0


static func create(b: BeatmapData, s: PlaySettings, judgeable: int) -> HealthProcessor:
	var h := HealthProcessor.new()
	h.setup(b, s, judgeable)
	return h


func setup(b: BeatmapData, s: PlaySettings, _judgeable: int) -> void:
	beatmap = b
	settings = s if s != null else PlaySettings.new()
	_is_taiko = b.mode == BeatmapData.Mode.TAIKO
	hp = 0.0 if _is_taiko else 1.0
	failed = false


func apply(e: HitEvent) -> void:
	if failed:
		return
	var d: float = 0.0
	var hpd: float = beatmap.hp_drain
	if _is_taiko:
		match e.judgement:
			Judgement.Type.GREAT: d = 0.012
			Judgement.Type.OK: d = 0.006
			Judgement.Type.MISS: d = -0.02 - 0.003 * hpd
	else:
		match e.judgement:
			Judgement.Type.PERFECT, Judgement.Type.GREAT: d = 0.01
			Judgement.Type.GOOD: d = 0.005
			Judgement.Type.OK: d = 0.0
			Judgement.Type.MEH: d = -0.01
			Judgement.Type.MISS: d = -0.04 - 0.006 * hpd
	if settings.has_mod(ModId.Id.SUDDEN_DEATH) and e.judgement == Judgement.Type.MISS:
		d = -2.0
	if settings.has_mod(ModId.Id.PERFECT_ONLY) and Judgement.is_basic(e.judgement) \
			and e.judgement != Judgement.Type.PERFECT and not (_is_taiko and e.judgement == Judgement.Type.GREAT):
		d = -2.0
	hp = clampf(hp + d, 0.0, 1.0)
	if not _is_taiko and hp <= 0.0 and not settings.has_mod(ModId.Id.NO_FAIL):
		failed = true
		failed_now.emit()


## holding = quante note lunghe sono tenute in questo momento.
func update(time_ms: float, holding: int) -> void:
	var dt: float = maxf(0.0, time_ms - _last_time)
	_last_time = time_ms
	if not _is_taiko and holding > 0 and not failed:
		hp = minf(1.0, hp + 0.00002 * dt * holding)


## A fine partita: passato o no.
func passed() -> bool:
	if _is_taiko:
		return hp >= 0.5 or settings.has_mod(ModId.Id.NO_FAIL)
	return not failed
