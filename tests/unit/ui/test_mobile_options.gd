## Orientamento dei menu e contatore delle prestazioni: regole pure, poi Router e Impostazioni veri
## in un processo Godot separato (il runner dei test unitari non ha gli autoload).
extends TestCase


func test_orientamento() -> void:
	const L := DisplayServer.SCREEN_SENSOR_LANDSCAPE
	assert_eq(OrientationPolicy.target(false, "landscape", "landscape"), L)
	assert_eq(OrientationPolicy.target(false, "portrait", "landscape"), DisplayServer.SCREEN_SENSOR_PORTRAIT)
	assert_eq(OrientationPolicy.target(true, "portrait", "landscape"), L, "menu verticali, partita orizzontale")
	assert_eq(OrientationPolicy.target(true, "landscape", "portrait"), DisplayServer.SCREEN_PORTRAIT)
	assert_eq(OrientationPolicy.target(false, "boh", ""), L, "valore sconosciuto")


func test_modalita_del_contatore() -> void:
	var none: PackedStringArray = []
	assert_eq(PerfOverlay.requested_mode("off", none), PerfOverlay.OFF)
	assert_eq(PerfOverlay.requested_mode("fps", none), PerfOverlay.FPS)
	assert_eq(PerfOverlay.requested_mode("boh", none), PerfOverlay.OFF)
	assert_eq(PerfOverlay.requested_mode("off", PackedStringArray(["--perf"])), PerfOverlay.FULL)


func test_con_autoload() -> void:
	var out: Array = []
	var args: PackedStringArray = ["--headless", "--path", ProjectSettings.globalize_path("res://"),
			"res://tests/unit/ui/mobile_options_probe.tscn"]
	var code: int = OS.execute(OS.get_executable_path(), args, out, true)
	var text: String = "\n".join(PackedStringArray(out))
	assert_true(text.contains("PROVA OPZIONI MOBILE:"), "prova non arrivata in fondo:\n" + text.right(1500))
	for line in text.split("\n"):
		if line.begins_with("PROBLEMA") or line.contains("SCRIPT ERROR"):
			_fail(line.strip_edges())
	assert_eq(code, 0, "codice d'uscita della prova")
