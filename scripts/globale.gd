## Dati condivisi tra le scene. È un "autoload": Godot lo crea all'avvio
## e lo si usa da ovunque scrivendo Globale.qualcosa.
extends Node

const FILE_IMPOSTAZIONI := "user://impostazioni.cfg"
## Cartella dove mettere le proprie mappe (ognuna nella sua sottocartella).
const CARTELLA_MAPPE_UTENTE := "user://maps"

## Mappa scelta nel menu.
var percorso_mappa: String = ""
## Velocità di scorrimento in pixel per millisecondo.
var velocita: float = 1.2
## Offset in ms (vedi Conductor.offset_utente_ms).
var offset_ms: float = 0.0


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(CARTELLA_MAPPE_UTENTE)
	carica_impostazioni()


func carica_impostazioni() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(FILE_IMPOSTAZIONI) == OK:
		velocita = cfg.get_value("gioco", "velocita", velocita)
		offset_ms = cfg.get_value("gioco", "offset_ms", offset_ms)


func salva_impostazioni() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("gioco", "velocita", velocita)
	cfg.set_value("gioco", "offset_ms", offset_ms)
	cfg.save(FILE_IMPOSTAZIONI)


## Carica un file audio sia dal progetto (res://, già importato da Godot)
## sia da una cartella qualsiasi (user://, mappe aggiunte dall'utente).
static func carica_audio(percorso: String) -> AudioStream:
	if ResourceLoader.exists(percorso):
		return load(percorso) as AudioStream
	if not FileAccess.file_exists(percorso):
		printerr("Audio non trovato: ", percorso)
		return null
	match percorso.get_extension().to_lower():
		"mp3":
			return AudioStreamMP3.load_from_file(percorso)
		"ogg":
			return AudioStreamOggVorbis.load_from_file(percorso)
		"wav":
			return AudioStreamWAV.load_from_file(percorso)
	printerr("Formato audio non supportato: ", percorso)
	return null
