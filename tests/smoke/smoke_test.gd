## Smoke test con autoload attivi: istanzia ogni schermata del Router, la lascia girare
## qualche frame e la libera. Fallisce se una scena manca o non si istanzia.
##   godot --headless --path . res://tests/smoke/smoke_test.tscn
extends Node

const SCREENS: Array[String] = [
	"res://src/ui/screens/main_hub.tscn",
	"res://src/ui/screens/song_select.tscn",
	"res://src/gameplay/gameplay_screen.tscn",
	"res://src/ui/screens/results_screen.tscn",
	"res://src/ui/screens/settings_screen.tscn",
	"res://src/ui/screens/calibration_wizard.tscn",
	"res://src/ui/screens/import_screen.tscn",
]


func _ready() -> void:
	var failures: int = 0
	print("\n=== Smoke test ===")
	Library.scan_now()  # sincrona: scan_async vedrebbe solo la cache
	print("  libreria: %d mappe" % Library.get_all().size())
	# Prepara una selezione e un risultato finti così gameplay e risultati hanno dati.
	if not Library.get_all().is_empty():
		Game.select(Library.get_all()[0])
		Game.play_settings = Settings.make_play_settings(Game.selected_info.osu_path)
		Game.play_settings.mods.append(ModId.Id.AUTOPLAY)
		var b: BeatmapData = Game.load_selected_beatmap()
		if b != null:
			var r: Ruleset = Ruleset.create(b, Game.play_settings)
			var sp: ScoreProcessor = ScoreProcessor.create(b, Game.play_settings, r.judgeable_count())
			Game.last_result = sp.build_result(null)
	for path in SCREENS:
		if not ResourceLoader.exists(path):
			print("  MANCA   ", path)
			failures += 1
			continue
		var packed: PackedScene = load(path)
		var inst: Node = packed.instantiate() if packed != null else null
		if inst == null:
			print("  ERRORE  ", path)
			failures += 1
			continue
		add_child(inst)
		for i in 30:
			await get_tree().process_frame
		inst.queue_free()
		await get_tree().process_frame
		print("  OK      ", path)
	print("=== smoke: %d problemi ===" % failures)
	get_tree().quit(0 if failures == 0 else 1)
