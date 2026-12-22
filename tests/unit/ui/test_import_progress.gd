## Barra di avanzamento della schermata Importa (ImportProgress).
extends TestCase


func test_pesi_delle_fasi_sommano_a_uno() -> void:
	var s: float = 0.0
	for w in ImportProgress.SKIN_WEIGHTS:
		s += w
	assert_almost(s, 1.0, 0.0001)
	assert_eq(ImportProgress.SKIN_WEIGHTS.size(), ImportProgress.SKIN_PHASES.size())


func test_frazione_della_skin_cresce_con_le_fasi() -> void:
	assert_almost(ImportProgress.skin_fraction("estrazione", 0, 10), 0.0)
	assert_almost(ImportProgress.skin_fraction("estrazione", 5, 10), 0.15)
	assert_almost(ImportProgress.skin_fraction("indice", 0, 1), 0.30, 0.0001, "fase dopo = parte da dove finisce la prima")
	var last: float = -1.0
	for p in ImportProgress.SKIN_PHASES:
		var f: float = ImportProgress.skin_fraction(p, 1, 2)
		assert_true(f > last, "monotona: " + p)
		last = f
	assert_almost(ImportProgress.skin_fraction("cache", 3, 3), 1.0, 0.0001)
	assert_almost(ImportProgress.skin_fraction("sconosciuta", 3, 3), 0.0, 0.0001)
	assert_almost(ImportProgress.skin_fraction("decodifica", 4, 0), 0.35, 0.0001, "totale 0: inizio fase")


func test_avanzamento_della_coda() -> void:
	assert_almost(ImportProgress.overall(0, 4, 0.0), 0.0)
	assert_almost(ImportProgress.overall(1, 4, 0.5), 0.375)
	assert_almost(ImportProgress.overall(4, 4, 0.0), 1.0)
	assert_almost(ImportProgress.overall(0, 0, 0.0), 1.0, 0.0001, "coda vuota = completa")
	assert_almost(ImportProgress.overall(2, 4, 3.0), 0.75, 0.0001, "frazione limitata a 1")
	assert_eq(ImportProgress.phase_label("decodifica"), "decodifica delle immagini")


## Riga del registro per una fase: niente righe vuote (fasi senza nome) e iniziale maiuscola
## come le altre righe («Verifica archivio», «File 1 · …»).
func test_riga_di_registro_della_fase() -> void:
	assert_eq(ImportProgress.log_line(""), "")
	assert_eq(ImportProgress.log_line("estrazione"), "Estrazione dei file")
	assert_eq(ImportProgress.log_line("Verifica archivio"), "Verifica archivio")
