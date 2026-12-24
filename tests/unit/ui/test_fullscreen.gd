## Schermo intero su PC: regole pure, poi F11, salvataggio e interruttore con gli autoload veri
## (processo Godot separato: il runner dei test unitari non li ha).
extends TestCase


func _key(code: Key, pressed: bool = true, echo: bool = false) -> InputEventKey:
	var k := InputEventKey.new()
	k.keycode = code
	k.physical_keycode = code
	k.pressed = pressed
	k.echo = echo
	return k


func test_dove_si_applica() -> void:
	var none: PackedStringArray = []
	assert_true(FullscreenPolicy.can_apply(false, "Windows", none), "PC")
	assert_false(FullscreenPolicy.can_apply(true, "Android", none), "mobile")
	assert_false(FullscreenPolicy.can_apply(false, "headless", none), "headless")
	assert_false(FullscreenPolicy.can_apply(false, "Windows", PackedStringArray(["--foto=a.png"])), "foto")


func test_modalita() -> void:
	const W := DisplayServer.WINDOW_MODE_WINDOWED
	const M := DisplayServer.WINDOW_MODE_MAXIMIZED
	const F := DisplayServer.WINDOW_MODE_FULLSCREEN
	assert_eq(FullscreenPolicy.target_mode(true, W, W), F)
	assert_eq(FullscreenPolicy.target_mode(true, M, M), F)
	assert_eq(FullscreenPolicy.target_mode(false, F, W), W)
	assert_eq(FullscreenPolicy.target_mode(false, F, M), M, "torna ingrandita")
	assert_eq(FullscreenPolicy.target_mode(false, M, W), M, "già in finestra: non cambia")


func test_tasto() -> void:
	var keys := PackedStringArray(["D", "F", "J", "K"])
	assert_true(FullscreenPolicy.is_toggle(_key(KEY_F11), keys))
	assert_false(FullscreenPolicy.is_toggle(_key(KEY_F11, false), keys), "rilascio")
	assert_false(FullscreenPolicy.is_toggle(_key(KEY_F11, true, true), keys), "ripetizione")
	assert_false(FullscreenPolicy.is_toggle(_key(KEY_F), keys))
	assert_false(FullscreenPolicy.is_toggle(_key(KEY_F11), PackedStringArray(["D", "F11", "J", "K"])), "tasto di gioco")


func test_con_autoload() -> void:
	var out: Array = []
	var args: PackedStringArray = ["--headless", "--path", ProjectSettings.globalize_path("res://"),
			"res://tests/unit/ui/fullscreen_probe.tscn"]
	var code: int = OS.execute(OS.get_executable_path(), args, out, true)
	var text: String = "\n".join(PackedStringArray(out))
	assert_true(text.contains("PROVA SCHERMO INTERO:"), "prova non arrivata in fondo:\n" + text.right(1500))
	for line in text.split("\n"):
		if line.begins_with("PROBLEMA") or line.contains("SCRIPT ERROR"):
			_fail(line.strip_edges())
	assert_eq(code, 0, "codice d'uscita della prova")
