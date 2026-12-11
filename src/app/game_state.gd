## Stato condiviso tra le schermate (autoload "Game"). Proprietario: Orchestrator.
## Song Select imposta selected_* e play_settings, il gameplay produce last_result,
## la schermata Risultati lo legge.
extends Node

## Mappa scelta (voce della libreria) e mappa completa caricata per giocare.
var selected_info: BeatmapInfo = null
var selected_beatmap: BeatmapData = null
var play_settings: PlaySettings = PlaySettings.new()
var last_result: PlayResult = null
## Skin attiva (caricata da SkinLoader all'avvio o quando cambia l'impostazione).
var skin: SkinConfig = null

const SCORES_PATH := "user://scores.json"


## Seleziona una mappa e prepara le impostazioni di partita (mod e rate restano quelli scelti).
func select(info: BeatmapInfo) -> void:
	selected_info = info
	selected_beatmap = null
	Settings.last_played_osu = info.osu_path if info != null else ""
	Settings.save_settings()


## Carica la mappa completa della selezione (null se fallisce).
func load_selected_beatmap() -> BeatmapData:
	if selected_info == null:
		return null
	if selected_beatmap == null or selected_beatmap.osu_path != selected_info.osu_path:
		# Passa dalla libreria: riusa la cache delle ultime mappe aperte (es. dall'anteprima).
		selected_beatmap = Library.load_full(selected_info)
	return selected_beatmap


## Salva un risultato nello storico (non per pratica e autoplay).
func save_result(r: PlayResult) -> void:
	last_result = r
	if r.practice or r.autoplay:
		return
	var all: Array = load_scores_raw()
	all.append(r.to_dict())
	var f := FileAccess.open(SCORES_PATH, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(all))


func load_scores_raw() -> Array:
	if not FileAccess.file_exists(SCORES_PATH):
		return []
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(SCORES_PATH))
	return parsed if parsed is Array else []


## Migliori risultati per una mappa (ordinati per punteggio).
func best_scores(osu_path: String, limit: int = 10) -> Array[PlayResult]:
	var out: Array[PlayResult] = []
	for d in load_scores_raw():
		if d is Dictionary and d.get("osu_path", "") == osu_path:
			out.append(PlayResult.from_dict(d))
	out.sort_custom(func(a: PlayResult, b: PlayResult) -> bool: return a.score > b.score)
	return out.slice(0, limit)
