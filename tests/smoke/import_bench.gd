extends Node

var scans := 0

func _ready() -> void:
	if not OS.get_user_data_dir().replace("\\","/").contains("/astra-import/"):
		get_tree().quit(2)
		return
	Library.scan_now()
	Library.scan_started.connect(func() -> void: scans += 1)
	var screen := preload("res://src/ui/screens/import_screen.tscn").instantiate()
	add_child(screen)
	var data := FileAccess.get_file_as_bytes("res://songs/ritmo_stepmania_120/ritmo_stepmania_120.ssc")
	var paths := PackedStringArray()
	for pack in 3:
		var file := "user://set%d.zip" % pack
		var zip := ZIPPacker.new()
		zip.open(file)
		for i in 100:
			zip.start_file("Pack%d/Song%03d/map.ssc" % [pack,i])
			zip.write_file(data)
			zip.close_file()
		zip.close()
		paths.append(file)
	for run in 3:
		if run == 2:
			var extra := ZIPPacker.new()
			extra.open("user://increment.zip")
			for i in 12:
				extra.start_file("Increment/Song%03d/map.ssc" % i)
				extra.write_file(data)
				extra.close_file()
			extra.close()
			paths = PackedStringArray(["user://increment.zip"])
		scans = 0
		var start := Time.get_ticks_usec()
		var last := start
		var frames := PackedInt64Array()
		screen._import_files(paths)
		while screen._busy or Library.is_scanning():
			await get_tree().process_frame
			var now := Time.get_ticks_usec()
			frames.append(now - last)
			last = now
			if now - start > 60000000:
				get_tree().quit(1)
				return
		var ids := PackedStringArray()
		for info in Library.get_all():
			ids.append(info.osu_path)
		ids.sort()
		frames.sort()
		print("BENCH ", run," ",last-start," ",frames[ceili(0.95*frames.size())-1]," ",frames[-1]," ",scans," ",ids.size()," ","\n".join(ids).sha256_text())
		print("METRICS ", run, " p99_us=", frames[ceili(0.99*frames.size())-1], " peak_static=", OS.get_static_memory_peak_usage())
		var expected := 319 if run == 2 else 307
		if ids.size() != expected or screen._errors or Library.load_cache_file(Library.cache_path).size() != expected:
			get_tree().quit(1)
			return
	get_tree().quit()
