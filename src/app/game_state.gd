## Stato condiviso tra le schermate (autoload "Game"). Proprietario: Orchestrator.
## Song Select imposta selected_* e play_settings, il gameplay produce last_result,
## la schermata Risultati lo legge.
extends Node

## Mappa scelta (voce della libreria) e mappa completa caricata per giocare.
var selected_info: BeatmapInfo = null
var selected_beatmap: BeatmapData = null
var play_settings: PlaySettings = PlaySettings.new()
var last_result: PlayResult = null
## Ritorno temporaneo da Skin, separato dalla partita e dai dati persistenti.
# Solo sessione. Ogni difficoltà SSC ha un percorso distinto con suffisso #n.
var chart_overrides: Dictionary = {}
var library_return: Dictionary = {}
var library_request := ""
## Skin attiva (caricata da SkinLoader all'avvio o quando cambia l'impostazione).
var skin: SkinConfig = null

## Archivio dei punteggi: indice leggero + un replay compresso per partita (src/runtime/score_storage.gd).
## Il vecchio user://scores.json viene migrato automaticamente e conservato come scores.json.bak.
var scores: ScoreStorage = ScoreStorage.new("user://")
## Task del WorkerThreadPool che carica l'indice (e fa l'eventuale migrazione) all'avvio, -1 se finito.
var _scores_task: int = -1


var guest := GuestProfile.new()


func save_guest() -> Error:
	var cfg := ConfigFile.new()
	for key in ["active", "nickname", "manual", "base", "anchor"]:
		cfg.set_value("guest", key, guest.get(key))
	return cfg.save("user://guest.cfg")


func _ready() -> void:
	var cfg := ConfigFile.new()
	if cfg.load("user://guest.cfg") == OK:
		for key in ["active", "nickname", "manual", "base", "anchor"]:
			var v: Variant = cfg.get_value("guest", key, guest.get(key))
			if typeof(v) == typeof(guest.get(key)):
				guest.set(key, v)
		if not GuestProfile.valid_name(guest.nickname):
			guest = GuestProfile.new()
	# A fine partita i file del punteggio si scrivono in background (niente scatti al cambio schermata).
	scores.async_writes = true
	# L'indice si carica in background: Song Select lo trova già pronto e una migrazione lunga
	# dal vecchio scores.json non blocca l'avvio. Chi usa l'archivio prima aspetta il task.
	_scores_task = WorkerThreadPool.add_task(scores.ensure_loaded, false, "Caricamento punteggi")


## Aspetta che il caricamento in background dei punteggi sia finito (subito, di solito).
func _wait_scores() -> void:
	if _scores_task >= 0:
		WorkerThreadPool.wait_for_task_completion(_scores_task)
		_scores_task = -1


func _exit_tree() -> void:
	# non chiudere il gioco con un salvataggio a metà
	_wait_scores()
	scores.wait_writes()


## Seleziona una mappa e prepara le impostazioni di partita (mod e rate restano quelli scelti).
func select(info: BeatmapInfo) -> void:
	library_return = {}
	library_request = ""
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
## Scrive un replay compresso con gli eventi e una riga nell'indice (pochi ms, vedi i benchmark).
func save_result(r: PlayResult) -> void:
	guest.stamp(r, int(Time.get_unix_time_from_system()))
	last_result = r
	if r.practice or r.autoplay:
		return
	_wait_scores()
	scores.save(r)


## Voci leggere dell'indice (Dictionary come PlayResult.to_dict() ma SENZA "hit_events").
func load_scores_raw() -> Array:
	_wait_scores()
	return scores.entries()


## Migliori risultati per una mappa (ordinati per punteggio). Leggono solo l'indice:
## hit_events è vuoto, per gli eventi usa load_events(r).
## mode >= 0: solo i risultati di quella modalità (BeatmapData.Mode).
func best_scores(osu_path: String, limit: int = 10, mode: int = -1) -> Array[PlayResult]:
	_wait_scores()
	return scores.best_scores(osu_path, limit, mode)


## Eventi di un risultato: quelli in memoria (partita appena finita) o, per un punteggio
## letto dall'indice, quelli del suo replay su disco (caricati solo adesso).
func load_events(r: PlayResult) -> Array[HitEvent]:
	_wait_scores()
	return scores.events_for(r)
