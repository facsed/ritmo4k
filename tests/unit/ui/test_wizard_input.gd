## Regressione v0.4: il wizard dell'offset si apriva ma nessun pulsante rispondeva (solo Esc).
## Causa: TouchInputRouter in _input() con il mouse come dito consumava OGNI rilascio del tasto
## sinistro (il controllo dei rettangoli bloccati c'era solo sulla pressione): i Button scattano
## al rilascio e non lo ricevevano mai.
## Il wizard ha bisogno degli autoload e di frame veri, che il runner dei test unitari non ha:
## la prova gira in un processo Godot separato (wizard_input_probe.tscn) con eventi
## Input.parse_input_event, e qui se ne legge l'esito.
extends TestCase


func test_wizard_risponde_a_mouse_tocchi_e_tastiera() -> void:
	var out: Array = []
	var args: PackedStringArray = ["--headless", "--path", ProjectSettings.globalize_path("res://"),
			"res://tests/unit/ui/wizard_input_probe.tscn"]
	var code: int = OS.execute(OS.get_executable_path(), args, out, true)
	var text: String = "\n".join(PackedStringArray(out))
	var summary: bool = text.contains("PROVA WIZARD:")
	assert_true(summary, "la prova del wizard non è arrivata in fondo:\n" + text.right(1500))
	for line in text.split("\n"):
		if line.begins_with("PROBLEMA") or line.contains("SCRIPT ERROR"):
			_fail(line.strip_edges())
	assert_eq(code, 0, "codice d'uscita della prova")
