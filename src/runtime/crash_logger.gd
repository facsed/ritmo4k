## Logger diagnostico (v0.6): registra errori e avvisi con lo stack GDScript in
## user://logs/crash_trace.log, scrivendo SUBITO su disco (flush a ogni riga).
##
## Perché: quando il gioco si chiude di colpo (es. crash nel wizard dell'offset) il godot.log
## normale può restare troncato, e su Android il file di log è spento di default.
## Questo file invece contiene sempre l'ultimo errore con il suo backtrace. Su Windows:
## %APPDATA%\Godot\app_userdata\Ritmo4K\logs\crash_trace.log (accanto ai godot*.log datati).
## Su Android: adb logcat -s godot:* AndroidRuntime:E libc:F per i crash nativi.
## Il logger gira anche su thread diversi dal principale: per questo usa un Mutex.
class_name CrashLogger
extends Logger

const PATH := "user://logs/crash_trace.log"
## Oltre questa dimensione il file ricomincia da capo (non cresce all'infinito).
const MAX_BYTES := 512 * 1024

var _file: FileAccess
var _mutex := Mutex.new()


func _init() -> void:
	DirAccess.make_dir_recursive_absolute(PATH.get_base_dir())
	var append: bool = FileAccess.file_exists(PATH) and _size_of(PATH) < MAX_BYTES
	_file = FileAccess.open(PATH, FileAccess.READ_WRITE if append else FileAccess.WRITE)
	if _file != null:
		_file.seek_end()
		_write("=== avvio %s · %s ===" % [Time.get_datetime_string_from_system(), Engine.get_version_info().get("string", "")])


static func _size_of(path: String) -> int:
	var f: FileAccess = FileAccess.open(path, FileAccess.READ)
	return f.get_length() if f != null else 0


func _log_error(function: String, file: String, line: int, code: String, rationale: String,
		_editor_notify: bool, error_type: int, script_backtraces: Array[ScriptBacktrace]) -> void:
	var kind: String = "AVVISO" if error_type == ERROR_TYPE_WARNING else "ERRORE"
	var text: String = "%s %s: %s (%s:%d in %s)" % [kind, Time.get_time_string_from_system(),
			rationale if rationale != "" else code, file, line, function]
	for bt in script_backtraces:
		if bt != null and not bt.is_empty():
			text += "\n" + bt.format(4)
	_write(text)


func _log_message(_message: String, _error: bool) -> void:
	pass  # i print normali restano solo nel godot.log


func _write(text: String) -> void:
	_mutex.lock()
	if _file != null:
		_file.store_line(text)
		_file.flush()
	_mutex.unlock()
