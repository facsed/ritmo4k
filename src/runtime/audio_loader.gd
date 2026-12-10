## Carica audio da res:// (importato) o da file esterni (user://, mappe importate).
## Proprietario: Agent B (versione base dell'Orchestrator).
class_name AudioLoader
extends RefCounted


static func load_audio(path: String) -> AudioStream:
	if path == "":
		return null
	if ResourceLoader.exists(path):
		return load(path) as AudioStream
	var real: String = _find_case_insensitive(path)
	if real == "":
		push_warning("[AudioLoader] audio non trovato: " + path)
		return null
	match real.get_extension().to_lower():
		"mp3":
			return AudioStreamMP3.load_from_file(real)
		"ogg":
			return AudioStreamOggVorbis.load_from_file(real)
		"wav":
			return AudioStreamWAV.load_from_file(real)
	push_warning("[AudioLoader] formato non supportato: " + real)
	return null


## Su Android/Linux i nomi dei file distinguono maiuscole/minuscole, i .osu no.
static func _find_case_insensitive(path: String) -> String:
	if FileAccess.file_exists(path):
		return path
	var dir: String = path.get_base_dir()
	var name: String = path.get_file().to_lower()
	if not DirAccess.dir_exists_absolute(dir):
		return ""
	for f in DirAccess.get_files_at(dir):
		if f.to_lower() == name:
			return dir.path_join(f)
	return ""
