## Il numero nel contatore deve dire davvero quale pacchetto è installato.
extends TestCase


func test_uguale_al_pacchetto_android() -> void:
	var cfg := ConfigFile.new()
	assert_eq(cfg.load("res://export_presets.cfg"), OK, "export_presets.cfg leggibile")
	var codes: Array[int] = []
	for section: String in cfg.get_sections():
		if cfg.has_section_key(section, "version/code"):
			codes.append(int(cfg.get_value(section, "version/code")))
	assert_eq(codes, [PerfOverlay.BUILD] as Array[int], "version/code e PerfOverlay.BUILD")
