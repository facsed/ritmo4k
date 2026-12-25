## Risoluzione a cui si calcola il fondale dei menu.
extends TestCase


func test_risoluzione_del_fondale() -> void:
	assert_almost(HomeComposition.view_scale(1.5, 1600.0, false), 1.5, 0.001, "PC: quella dello schermo")
	assert_almost(HomeComposition.view_scale(1.5, 1600.0, true), 0.84, 0.001, "telefono: quella della tavola")
	assert_almost(HomeComposition.view_scale(0.5, 1600.0, true), 0.5, 0.001, "mai più dello schermo")
	assert_almost(HomeComposition.view_scale(1.5, 0.0, true), 1.5, 0.001, "cielo: quella dello schermo")


func test_dettaglio_della_tavola() -> void:
	assert_almost(HomeComposition.board_lod(Vector2(1344, 756), false), 0.5, 0.001, "PC: mezzo livello in meno")
	assert_almost(HomeComposition.board_lod(Vector2(1344, 756), true), 1.0, 0.001, "telefono: livello intero")
	assert_almost(HomeComposition.board_lod(Vector2(2688, 1512), true), 0.0, 0.001, "mai sotto zero")
