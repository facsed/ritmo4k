extends SceneTree

func _init() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 1:
		quit(2)
		return
	var file := FileAccess.open(args[0], FileAccess.WRITE)
	if file == null:
		quit(1)
		return
	file.store_string(Engine.get_license_text())
	var licenses := Engine.get_license_info()
	for key: String in licenses:
		file.store_string("\n\n" + key + "\n" + String(licenses[key]))
	file.flush()
	quit(0 if file.get_error() == OK else 1)
