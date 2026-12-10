## Runner dei test unitari headless (niente autoload: solo src/core e codice puro).
##   godot --headless --path . --script res://tests/run_tests.gd [-- filtro]
## Esce con codice 0 se tutto passa, 1 altrimenti.
extends SceneTree


func _init() -> void:
	var filter: String = ""
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if args.size() > 0:
		filter = args[0]
	var files: PackedStringArray = []
	_collect("res://tests/unit", files)
	files.sort()
	var passed: int = 0
	var failed: int = 0
	print("\n=== Test unitari (%d file) ===" % files.size())
	for path in files:
		if filter != "" and not filter in path:
			continue
		var script: GDScript = load(path)
		if script == null or not script.can_instantiate():
			print("  ERRORE  impossibile caricare ", path)
			failed += 1
			continue
		var t: Object = script.new()
		if not t is TestCase:
			continue
		print("- ", path.get_file())
		for line in (t as TestCase).run_all():
			if line.begins_with("OK|"):
				passed += 1
			else:
				failed += 1
				print("    FALLITO ", line.substr(5))
	print("=== %d passati, %d falliti ===" % [passed, failed])
	quit(0 if failed == 0 else 1)


func _collect(dir: String, out: PackedStringArray) -> void:
	if not DirAccess.dir_exists_absolute(dir):
		return
	for f in DirAccess.get_files_at(dir):
		if f.begins_with("test_") and f.ends_with(".gd"):
			out.append(dir.path_join(f))
	for d in DirAccess.get_directories_at(dir):
		_collect(dir.path_join(d), out)
