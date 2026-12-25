## Risoluzione a cui si calcola il fondale dei menu.
extends TestCase


func test_risoluzione_del_fondale() -> void:
	assert_almost(HomeComposition.view_scale(1.5, 1600.0, false), 1.5, 0.001, "PC: quella dello schermo")
	assert_almost(HomeComposition.view_scale(1.5, 1600.0, true), 0.84, 0.001, "telefono: quella della tavola")
	assert_almost(HomeComposition.view_scale(0.5, 1600.0, true), 0.5, 0.001, "mai più dello schermo")
	assert_almost(HomeComposition.view_scale(1.5, 0.0, true), 1.5, 0.001, "cielo: quella dello schermo")
