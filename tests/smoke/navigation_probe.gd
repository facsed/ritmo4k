## Prova Windows con APPDATA isolato in res-g7. Intervalli del main loop,
## non tempi di presentazione né latenza fisica. Libreria inclusa nel progetto.
extends Node


func _ready() -> void:
	if not OS.get_user_data_dir().replace("\\", "/").contains("/res-g7/"):
		get_tree().quit(2)
		return
	var screen = preload("res://src/ui/screens/song_select.tscn").instantiate()
	add_child(screen)
	await get_tree().create_timer(30.0).timeout
	if screen._view == null or screen._view.charts.size() < 2:
		push_error("Libreria non disponibile")
		get_tree().quit(1)
		return
	var frames := PackedFloat64Array()
	var calls := PackedFloat64Array()
	var start := Time.get_ticks_usec()
	var last := start
	var changes := 0
	var attempts := 0
	var count: int = screen._view.charts.size()
	print("DISPLAY ", DisplayServer.screen_get_refresh_rate(), " ", get_viewport().size, " charts ", count)
	while last - start < 30000000:
		if last - start >= attempts * 60000 and attempts < 500:
			var before = screen._current
			screen._choose_chart(attempts % count)
			if before != screen._current:
				changes += 1
			attempts += 1
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		frames.append((now - last) / 1000.0)
		last = now
		calls.append(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))
	print("CHANGES ", changes, "/", attempts, " FRAMES ", frames.size())
	for samples in [frames, calls]:
		samples.sort()
		for p in [0.50, 0.95, 0.99, 1.0]:
			print(p, " ", samples[ceili(p * samples.size()) - 1])
	print("TEXTURES ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED))
	screen.queue_free()
	await get_tree().process_frame
	get_tree().quit()
