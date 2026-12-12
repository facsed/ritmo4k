## Genera le skin sintetiche di prova del rendering e stampa le cartelle (per --skin=).
##   godot --headless --path . --script res://tests/unit/render/make_render_skins.gd
extends SceneTree

const Fixtures := preload("res://tests/unit/render/render_skin_fixtures.gd")


func _init() -> void:
	for dir in [Fixtures.render_complete(), Fixtures.render_upside_down()]:
		print("[skin] ", ProjectSettings.globalize_path(dir))
	quit(0)
